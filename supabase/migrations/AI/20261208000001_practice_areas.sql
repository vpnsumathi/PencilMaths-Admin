-- AI plan Part 3 (revision packs), step 1: "Possible areas to practise" for one student (Help/AI/07-practice-areas.md).
-- No AI here: plain rules on homework marks a teacher entered. The revision pack (next step) starts from this.
--
-- practice_areas(student, weeks = 6, below = 70)
--   One row per Lesson library lesson that the student had homework for in the last `weeks` weeks.
--   - Only marked homework counts: status 'marked' with a mark and a max mark. Not handed in, late, excused or not yet
--     marked is never a weakness; it is counted separately (not_counted).
--   - Minimum evidence: at least 2 marked homeworks on the lesson. Fewer -> 'not_enough_evidence'.
--   - suggestion 'practise' when the marked homeworks add up to below `below` percent, otherwise 'ok'.
--   - evidence: every homework behind the row (code, title, set date, status, mark), so the teacher sees why.
--   - skills: the main skills of the lesson's approved worksheet questions (what a pack would practise), and
--     bank_questions: how many approved questions in the bank (same subject and year) have one of those skills.
--   Homework not set from the Lesson library (no lesson_homework_id) has no lesson, so it is left out.
--
-- Runs with the caller's rights: a teacher only sees students in their own batches (the homework tables' rules),
-- and only staff and teachers get rows at all. Changes nothing.
-- Kept in supabase/migrations/AI/. Run after AI/20261204000001_question_bank_skills.sql. Staging only. Safe to run twice.

-- Run-order guard (audit, 8 Dec 2026): a newer AI script (20261210000001_extra_practice.sql) replaces functions made here. Running this
-- older script after it would quietly put the old versions back, so it stops instead (nothing is changed).
do $$
begin
  if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'worksheet_versions' and column_name = 'kind') then
    raise exception 'Stop: the newer AI script 20261210000001_extra_practice.sql has already run on this database. Running this older script again would undo it.';
  end if;
end $$;

create or replace function practice_areas(p_student uuid, p_weeks integer default 6, p_below numeric default 70)
returns table (
  lesson_id uuid, lesson_code text, lesson_name text, module text, subject_id text, year_group smallint,
  marked integer, got numeric, out_of numeric, percent integer, not_counted integer,
  suggestion text, evidence jsonb, skills text[], bank_questions integer
)
language sql stable security invoker set search_path = public as $$
  with r as (
    select lh.lesson_id, lh.code as hw_code, h.title, h.set_on, h.due_on, h.max_mark, res.status, res.mark,
           (res.status = 'marked' and res.mark is not null and coalesce(h.max_mark, 0) > 0) as counted
    from homework_results res
    join homework_sheets h on h.id = res.sheet_id
    join lesson_homework lh on lh.id = h.lesson_homework_id
    where res.student_id = p_student
      and h.set_on >= current_date - 7 * least(greatest(coalesce(p_weeks, 6), 1), 52)
      and (is_staff() or current_teacher_id() is not null)
  ),
  per_lesson as (
    select r.lesson_id,
           count(*) filter (where counted)::integer as marked,
           coalesce(sum(r.mark) filter (where counted), 0) as got,
           coalesce(sum(r.max_mark) filter (where counted), 0) as out_of,
           count(*) filter (where not counted)::integer as not_counted,
           jsonb_agg(jsonb_build_object('code', r.hw_code, 'title', r.title, 'set_on', r.set_on, 'status', r.status,
                                        'mark', r.mark, 'max_mark', r.max_mark, 'counted', r.counted)
                     order by r.set_on, r.hw_code) as evidence
    from r group by r.lesson_id
  ),
  lesson_skills as (
    select p.lesson_id, coalesce(array_agg(distinct qv.skill) filter (where qv.skill is not null), '{}') as skills
    from per_lesson p
    left join lesson_homework lh on lh.lesson_id = p.lesson_id
    left join worksheet_versions v on v.lesson_homework_id = lh.id and v.status = 'approved'
    left join worksheet_version_questions x on x.worksheet_version_id = v.id
    left join question_versions qv on qv.id = x.question_version_id
    group by p.lesson_id
  )
  select l.id, l.code, l.name, l.module, l.subject_id, l.year_group,
         p.marked, p.got, p.out_of,
         case when p.out_of > 0 then round(100 * p.got / p.out_of)::integer end,
         p.not_counted,
         case when p.marked < 2 then 'not_enough_evidence'
              when 100 * p.got / p.out_of < coalesce(p_below, 70) then 'practise'
              else 'ok' end,
         p.evidence, s.skills,
         (select count(distinct x.question_version_id)::integer
          from worksheet_versions v
          join lesson_homework lh on lh.id = v.lesson_homework_id
          join lessons ls on ls.id = lh.lesson_id
          join worksheet_version_questions x on x.worksheet_version_id = v.id
          join question_versions qv on qv.id = x.question_version_id
          where v.status = 'approved' and v.drive_file_id is not distinct from lh.drive_file_id
            and ls.subject_id = l.subject_id and ls.year_group = l.year_group
            and (qv.skill = any(s.skills) or qv.extra_skills && s.skills))
  from per_lesson p
  join lessons l on l.id = p.lesson_id
  join lesson_skills s on s.lesson_id = p.lesson_id
  order by case when p.marked < 2 then 2 when 100 * p.got / p.out_of < coalesce(p_below, 70) then 0 else 1 end,
           case when p.out_of > 0 then p.got / p.out_of end nulls last, l.term, l.position
$$;

revoke execute on function practice_areas(uuid, integer, numeric) from public, anon;
grant execute on function practice_areas(uuid, integer, numeric) to authenticated;
