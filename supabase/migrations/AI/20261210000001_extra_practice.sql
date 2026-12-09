-- AI plan: Build with AI, extra practice questions for a worksheet (Help/AI/09-build-with-ai.md).
--
-- A worksheet (lesson_homework) can now have two question sets, each with its own versions, draft and approval:
--   kind 'worksheet'  the questions printed on the PDF (as before; Read with AI, typed by hand);
--   kind 'extra'      "Extra practice (AI)": new questions like the worksheet's, made by Build with AI and checked by a
--                     person in the same editor. They are NOT on the PDF, so:
--                     - a student sent the worksheet has not seen them (revision packs can use them);
--                     - they stay in the bank when the worksheet PDF is replaced (they don't depend on it);
--                     - the AI accuracy report and "PDF changed" warnings only look at the worksheet set.
-- Everything already saved is kind 'worksheet', so nothing changes for existing questions.
--
-- Also fixed here (found while building this):
--   - practice_areas took a lesson's skills from any approved version, but counted bank questions only for the current
--     PDF; both now use the current worksheet questions, and the count includes approved extra practice.
--   - worksheet_ai_reads now says whether a line was a read or a build (purpose), so "Last AI read" and the accuracy
--     report never pick up a build.
--
-- Replaces: new_worksheet_version (new p_kind argument), save_worksheet_draft, approve_worksheet_version,
-- record_worksheet_ai_read, worksheet_status (new columns at the end), search_questions_keyword, practice_areas,
-- revision_bank (new column at the end), choose_revision_questions, save_revision_pack.
-- Run after AI/20261209000001_revision_packs.sql. Staging only. Safe to run twice. Do NOT run an older AI script again
-- after this one: it would put back the old versions of these functions.

-- Run-order guard (9 Dec 2026): a newer AI script (20261213000001_question_reports.sql) replaces choose_revision_questions made
-- here. Running this older script after it would quietly put the old version back, so it stops instead (nothing is changed).
do $$
begin
  if to_regclass('public.question_reports') is not null then
    raise exception 'Stop: the newer AI script 20261213000001_question_reports.sql has already run on this database. Running this older script again would undo it.';
  end if;
end $$;

-- 1. Which set a version or question belongs to ------------------------------------------------------------
alter table worksheet_versions add column if not exists kind text not null default 'worksheet';
alter table questions add column if not exists kind text not null default 'worksheet';
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'worksheet_versions_kind_check') then
    alter table worksheet_versions add constraint worksheet_versions_kind_check check (kind in ('worksheet', 'extra'));
  end if;
  if not exists (select 1 from pg_constraint where conname = 'questions_kind_check') then
    alter table questions add constraint questions_kind_check check (kind in ('worksheet', 'extra'));
  end if;
  -- Version numbers, and "one approved / one draft", are now per worksheet AND set.
  if exists (select 1 from pg_constraint where conname = 'worksheet_versions_lesson_homework_id_version_no_key') then
    alter table worksheet_versions drop constraint worksheet_versions_lesson_homework_id_version_no_key;
  end if;
  if not exists (select 1 from pg_constraint where conname = 'worksheet_versions_set_version_key') then
    alter table worksheet_versions add constraint worksheet_versions_set_version_key unique (lesson_homework_id, kind, version_no);
  end if;
end $$;
drop index if exists worksheet_versions_one_approved;
drop index if exists worksheet_versions_one_draft;
create unique index if not exists worksheet_versions_one_approved_per_set on worksheet_versions(lesson_homework_id, kind) where status = 'approved';
create unique index if not exists worksheet_versions_one_draft_per_set on worksheet_versions(lesson_homework_id, kind) where status = 'draft';

alter table worksheet_ai_reads add column if not exists purpose text not null default 'read';
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'worksheet_ai_reads_purpose_check') then
    alter table worksheet_ai_reads add constraint worksheet_ai_reads_purpose_check check (purpose in ('read', 'build'));
  end if;
end $$;

-- 2. Versions -------------------------------------------------------------------------------------------------
drop function if exists new_worksheet_version(uuid, text);
create or replace function new_worksheet_version(p_lesson_homework uuid, p_note text default null, p_kind text default 'worksheet')
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  hw lesson_homework;
  k text := coalesce(p_kind, 'worksheet');
  vid uuid;
  prev uuid;
  n integer;
begin
  if k not in ('worksheet', 'extra') then raise exception 'Unknown question set.'; end if;
  if not can_review_worksheet(p_lesson_homework) then raise exception 'Not allowed'; end if;
  select * into hw from lesson_homework where id = p_lesson_homework for update;
  if not found then raise exception 'Worksheet not found.'; end if;

  select id into vid from worksheet_versions where lesson_homework_id = hw.id and kind = k and status = 'draft';
  if vid is not null then return vid; end if;

  -- A new version starts as a copy of the newest one of the same set.
  select id, version_no into prev, n from worksheet_versions where lesson_homework_id = hw.id and kind = k
  order by version_no desc limit 1;
  insert into worksheet_versions (lesson_homework_id, kind, version_no, homework_code, change_note)
  values (hw.id, k, coalesce(n, 0) + 1, hw.code, nullif(trim(p_note), ''))
  returning id into vid;

  insert into worksheet_version_questions (worksheet_version_id, question_version_id, position, label)
  select vid, question_version_id, position, label from worksheet_version_questions where worksheet_version_id = prev;

  insert into worksheet_events (lesson_homework_id, worksheet_version_id, version_no, action, details)
  values (hw.id, vid, coalesce(n, 0) + 1, 'created', jsonb_build_object('copied_from_version', n, 'set', k));
  return vid;
end $$;

-- Same as in AI/20261204000001_question_bank_skills.sql, plus: a question belongs to one set (a worksheet question
-- can't be moved into extra practice or back), and new questions get the draft's set.
create or replace function save_worksheet_draft(p_version uuid, p_questions jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v worksheet_versions;
  item jsonb;
  pos integer := 0;
  qid uuid;
  cur question_versions;
  qvid uuid;
  skill_text text;
  extras text[];
  links jsonb := '[]';
begin
  select * into v from worksheet_versions where id = p_version for update;
  if not found then raise exception 'Worksheet version not found.'; end if;
  if not can_review_worksheet(v.lesson_homework_id) then raise exception 'Not allowed'; end if;
  if v.status <> 'draft' then raise exception 'Only a draft can be changed. Start a new version.'; end if;
  if jsonb_typeof(coalesce(p_questions, 'null')) <> 'array' then raise exception 'The question list is missing.'; end if;
  select x->>'label' into skill_text from jsonb_array_elements(p_questions) with ordinality e(x, i)
  group by x->>'label' having count(*) > 1 limit 1;
  if skill_text is not null then raise exception 'Two questions have the same label (%).', skill_text; end if;
  if exists (select 1 from jsonb_array_elements(p_questions) x where nullif(x->>'question_id', '') is not null
             group by x->>'question_id' having count(*) > 1) then
    raise exception 'The same question is in the list twice.';
  end if;

  for item in select value from jsonb_array_elements(p_questions) loop
    pos := pos + 1;
    qid := nullif(item->>'question_id', '')::uuid;
    skill_text := nullif(lower(regexp_replace(trim(coalesce(item->>'skill', '')), '\s+', ' ', 'g')), '');
    select coalesce(array_agg(x order by i), '{}') into extras from (
      select x, min(i) as i from (
        select lower(regexp_replace(trim(e), '\s+', ' ', 'g')) as x, i
        from jsonb_array_elements_text(case when jsonb_typeof(item->'extra_skills') = 'array' then item->'extra_skills' else '[]' end)
             with ordinality t(e, i)) y
      where x <> '' and x is distinct from skill_text group by x) z;
    if cardinality(extras) > 0 and skill_text is null then
      raise exception 'Question %: choose the main skill before adding extra skills.', pos;
    end if;
    if cardinality(extras) > 3 then raise exception 'Question %: at most 3 extra skills.', pos; end if;

    if qid is null then
      insert into questions (lesson_homework_id, kind) values (v.lesson_homework_id, v.kind) returning id into qid;
      cur := null;
    else
      if not exists (select 1 from questions where id = qid and lesson_homework_id = v.lesson_homework_id and kind = v.kind) then
        raise exception 'Question % belongs to a different worksheet or question set.', pos;
      end if;
      select qv.* into cur from question_versions qv
      left join worksheet_version_questions l on l.question_version_id = qv.id and l.worksheet_version_id = v.id
      where qv.question_id = qid order by (l.worksheet_version_id is not null) desc, qv.version_no desc limit 1;
    end if;

    if cur.id is not null
       and cur.text = trim(item->>'text')
       and cur.answer_type = item->>'answer_type'
       and cur.answer = coalesce(item->'answer', '{}')
       and cur.accepted_forms = coalesce((select array_agg(trim(f)) from jsonb_array_elements_text(item->'accepted_forms') f where trim(f) <> ''), '{}')
       and cur.marks = coalesce((item->>'marks')::smallint, 1)
       and cur.marking_notes is not distinct from nullif(trim(item->>'marking_notes'), '')
       and cur.skill is not distinct from skill_text
       and cur.extra_skills = extras
       and cur.difficulty is not distinct from (item->>'difficulty')::smallint then
      qvid := cur.id;
    elsif cur.id is not null and not exists (
            select 1 from worksheet_version_questions l join worksheet_versions w on w.id = l.worksheet_version_id
            where l.question_version_id = cur.id and w.id <> v.id) then
      update question_versions
      set text = trim(item->>'text'), answer_type = item->>'answer_type', answer = coalesce(item->'answer', '{}'),
          accepted_forms = coalesce((select array_agg(trim(f)) from jsonb_array_elements_text(item->'accepted_forms') f where trim(f) <> ''), '{}'),
          marks = coalesce((item->>'marks')::smallint, 1), marking_notes = nullif(trim(item->>'marking_notes'), ''),
          skill = skill_text, extra_skills = extras, difficulty = (item->>'difficulty')::smallint
      where id = cur.id;
      qvid := cur.id;
    else
      insert into question_versions (question_id, version_no, text, answer_type, answer, accepted_forms, marks,
                                     marking_notes, skill, extra_skills, difficulty)
      values (qid, coalesce((select max(version_no) from question_versions where question_id = qid), 0) + 1,
              trim(item->>'text'), item->>'answer_type', coalesce(item->'answer', '{}'),
              coalesce((select array_agg(trim(f)) from jsonb_array_elements_text(item->'accepted_forms') f where trim(f) <> ''), '{}'),
              coalesce((item->>'marks')::smallint, 1), nullif(trim(item->>'marking_notes'), ''),
              skill_text, extras, (item->>'difficulty')::smallint)
      returning id into qvid;
    end if;

    links := links || jsonb_build_object('qv', qvid, 'position', pos, 'label', trim(coalesce(item->>'label', pos::text)));
  end loop;

  delete from worksheet_version_questions where worksheet_version_id = v.id;
  insert into worksheet_version_questions (worksheet_version_id, question_version_id, position, label)
  select v.id, (x->>'qv')::uuid, (x->>'position')::smallint, x->>'label' from jsonb_array_elements(links) x;

  delete from question_versions qv using questions q
  where q.id = qv.question_id and q.lesson_homework_id = v.lesson_homework_id
    and not exists (select 1 from worksheet_version_questions l where l.question_version_id = qv.id);
  delete from questions q where q.lesson_homework_id = v.lesson_homework_id
    and not exists (select 1 from question_versions qv where qv.question_id = q.id);

  insert into worksheet_events (lesson_homework_id, worksheet_version_id, version_no, action, details)
  values (v.lesson_homework_id, v.id, v.version_no, 'saved', jsonb_build_object('questions', pos, 'set', v.kind));

  return jsonb_build_object('questions', pos, 'total_marks',
    (select coalesce(sum(qv.marks), 0) from worksheet_version_questions l join question_versions qv on qv.id = l.question_version_id
     where l.worksheet_version_id = v.id));
end $$;

-- Same as before, but approving retires only the old approved version of the same set. Extra practice also needs the
-- PDF it was made from to be the current one when it is approved (it was modelled on that worksheet).
create or replace function approve_worksheet_version(p_version uuid, p_drive_file_id text, p_note text default null) returns void
language plpgsql security definer set search_path = public as $$
declare
  v worksheet_versions;
  hw lesson_homework;
  old_id uuid;
  old_no integer;
begin
  select * into v from worksheet_versions where id = p_version for update;
  if not found then raise exception 'Worksheet version not found.'; end if;
  if not can_review_worksheet(v.lesson_homework_id) then raise exception 'Not allowed'; end if;
  if v.status <> 'draft' then raise exception 'This version is already approved or retired.'; end if;
  select * into hw from lesson_homework where id = v.lesson_homework_id for update;
  if hw.drive_file_id is null then raise exception 'Upload the worksheet PDF before approving its questions.'; end if;
  if p_drive_file_id is distinct from hw.drive_file_id then
    raise exception 'The worksheet PDF has changed since you opened it. Reload the page and check the questions against the new PDF.';
  end if;
  if not exists (select 1 from worksheet_version_questions where worksheet_version_id = v.id) then
    raise exception 'Add at least one question before approving.';
  end if;

  update worksheet_versions set status = 'retired', retired_at = now()
  where lesson_homework_id = v.lesson_homework_id and kind = v.kind and status = 'approved'
  returning id, version_no into old_id, old_no;
  if old_id is not null then
    insert into worksheet_events (lesson_homework_id, worksheet_version_id, version_no, action, details)
    values (v.lesson_homework_id, old_id, old_no, 'retired', jsonb_build_object('replaced_by_version', v.version_no, 'set', v.kind));
  end if;

  update worksheet_versions
  set status = 'approved', approved_by = auth.uid(), approved_at = now(), drive_file_id = hw.drive_file_id,
      homework_code = hw.code, change_note = coalesce(nullif(trim(p_note), ''), change_note)
  where id = v.id;
  insert into worksheet_events (lesson_homework_id, worksheet_version_id, version_no, action, details)
  values (v.lesson_homework_id, v.id, v.version_no, 'approved',
          jsonb_build_object('drive_file_id', hw.drive_file_id, 'homework_code', hw.code, 'note', nullif(trim(p_note), ''), 'set', v.kind));
end $$;

-- p as before, plus purpose: 'read' (default) or 'build'.
create or replace function record_worksheet_ai_read(p jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare hw uuid := (p->>'lesson_homework_id')::uuid; rid uuid;
begin
  if not can_review_worksheet(hw) then raise exception 'Not allowed'; end if;
  insert into worksheet_ai_reads (lesson_homework_id, worksheet_version_id, drive_file_id, model, prompt_version, status,
                                  questions, input_tokens, output_tokens, seconds, raw, error, purpose)
  values (hw, nullif(p->>'worksheet_version_id', '')::uuid, p->>'drive_file_id', p->>'model', p->>'prompt_version',
          p->>'status', coalesce((p->>'questions')::integer, 0), (p->>'input_tokens')::integer,
          (p->>'output_tokens')::integer, (p->>'seconds')::numeric, p->'raw', left(p->>'error', 2000),
          coalesce(nullif(p->>'purpose', ''), 'read'))
  returning id into rid;
  return rid;
end $$;

-- 3. Worksheet status: the worksheet set as before (same columns, same meaning), then the extra practice set. ----
create or replace view worksheet_status with (security_invoker = true) as
select h.id as lesson_homework_id, h.code as homework_code, h.slot, h.drive_file_id, h.file_name,
       l.id as lesson_id, l.code as lesson_code, l.name as lesson_name, l.subject_id, l.year_group, l.term, l.position,
       a.id as approved_version_id, a.version_no as approved_version_no, a.approved_at, a.approved_by,
       (a.id is not null and (a.drive_file_id is distinct from h.drive_file_id or a.homework_code <> h.code)) as pdf_changed,
       (select count(*) from worksheet_version_questions x where x.worksheet_version_id = a.id) as approved_questions,
       (select coalesce(sum(qv.marks), 0) from worksheet_version_questions x join question_versions qv on qv.id = x.question_version_id
         where x.worksheet_version_id = a.id) as approved_total_marks,
       d.id as draft_version_id, d.version_no as draft_version_no,
       (select count(*) from worksheet_version_questions x where x.worksheet_version_id = d.id) as draft_questions,
       ea.id as extra_approved_version_id, ea.version_no as extra_approved_version_no, ea.approved_at as extra_approved_at,
       (select count(*) from worksheet_version_questions x where x.worksheet_version_id = ea.id) as extra_approved_questions,
       ed.id as extra_draft_version_id, ed.version_no as extra_draft_version_no,
       (select count(*) from worksheet_version_questions x where x.worksheet_version_id = ed.id) as extra_draft_questions
from lesson_homework h
join lessons l on l.id = h.lesson_id
left join worksheet_versions a on a.lesson_homework_id = h.id and a.kind = 'worksheet' and a.status = 'approved'
left join worksheet_versions d on d.lesson_homework_id = h.id and d.kind = 'worksheet' and d.status = 'draft'
left join worksheet_versions ea on ea.lesson_homework_id = h.id and ea.kind = 'extra' and ea.status = 'approved'
left join worksheet_versions ed on ed.lesson_homework_id = h.id and ed.kind = 'extra' and ed.status = 'draft';
revoke all on worksheet_status from public, anon;
grant select on worksheet_status to authenticated;

-- 4. The bank as everything else uses it: worksheet questions for the current PDF, plus approved extra practice. ---
create or replace function search_questions_keyword(
  p_query text, p_subject text default null, p_year smallint default null, p_skill text default null,
  p_difficulty smallint default null, p_limit integer default 5)
returns table (question_id uuid, question_version_id uuid, label text, text text, skill text, difficulty smallint,
               marks smallint, answer_type text, homework_code text, lesson_code text, lesson_name text, rank real)
language sql stable security invoker set search_path = public as $$
  with q as (select case when length(trim(coalesce(p_query, ''))) > 0 then websearch_to_tsquery('english', p_query) end as tsq)
  select qv.question_id, qv.id, case when v.kind = 'extra' then 'Extra ' || l.label else l.label end, qv.text, qv.skill,
         qv.difficulty, qv.marks, qv.answer_type, h.code, ls.code, ls.name,
         case when q.tsq is null then 0
              else ts_rank_cd(qv.search, q.tsq) + 0.5 * ts_rank_cd(to_tsvector('english', ls.module || ' ' || ls.name), q.tsq) end::real
  from q, worksheet_versions v
  join lesson_homework h on h.id = v.lesson_homework_id
  join lessons ls on ls.id = h.lesson_id
  join worksheet_version_questions l on l.worksheet_version_id = v.id
  join question_versions qv on qv.id = l.question_version_id
  where v.status = 'approved'
    and (v.kind = 'extra' or (v.drive_file_id is not distinct from h.drive_file_id and v.homework_code = h.code))
    and (p_subject is null or ls.subject_id = p_subject)
    and (p_year is null or ls.year_group = p_year)
    and (p_skill is null or qv.skill = lower(trim(p_skill)) or lower(trim(p_skill)) = any(qv.extra_skills))
    and (p_difficulty is null or qv.difficulty = p_difficulty)
    and (q.tsq is null or qv.search @@ q.tsq or to_tsvector('english', ls.module || ' ' || ls.name) @@ q.tsq)
  order by 12 desc, ls.year_group, ls.term, ls.position, h.slot, v.kind desc, l.position
  limit least(greatest(coalesce(p_limit, 5), 1), 50)
$$;

create or replace view revision_bank with (security_invoker = true) as
select qv.id as question_version_id, qv.question_id, qv.text, qv.answer_type, qv.answer, qv.accepted_forms, qv.marks,
       qv.marking_notes, qv.skill, qv.extra_skills, qv.difficulty, x.position as sheet_position, x.label,
       lh.id as lesson_homework_id, lh.code as homework_code, lh.slot, l.id as lesson_id, l.subject_id, l.year_group,
       l.term, l.position as lesson_position, v.kind
from worksheet_versions v
join lesson_homework lh on lh.id = v.lesson_homework_id
join lessons l on l.id = lh.lesson_id
join worksheet_version_questions x on x.worksheet_version_id = v.id
join question_versions qv on qv.id = x.question_version_id
where v.status = 'approved' and (v.kind = 'extra' or v.drive_file_id is not distinct from lh.drive_file_id);
revoke all on revision_bank from public, anon, authenticated;

-- A lesson's skills = the main skills of its worksheets' current questions (not extra practice: the AI may add others).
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
  bank as (
    select lh.lesson_id, l.subject_id, l.year_group, v.kind, qv.question_id, qv.skill, qv.extra_skills
    from worksheet_versions v
    join lesson_homework lh on lh.id = v.lesson_homework_id
    join lessons l on l.id = lh.lesson_id
    join worksheet_version_questions x on x.worksheet_version_id = v.id
    join question_versions qv on qv.id = x.question_version_id
    where v.status = 'approved' and (v.kind = 'extra' or v.drive_file_id is not distinct from lh.drive_file_id)
  ),
  lesson_skills as (
    select p.lesson_id,
           coalesce(array_agg(distinct b.skill) filter (where b.skill is not null and b.kind = 'worksheet'), '{}') as skills
    from per_lesson p left join bank b on b.lesson_id = p.lesson_id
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
         (select count(distinct b.question_id)::integer from bank b
          where b.subject_id = l.subject_id and b.year_group = l.year_group
            and (b.skill = any(s.skills) or b.extra_skills && s.skills))
  from per_lesson p
  join lessons l on l.id = p.lesson_id
  join lesson_skills s on s.lesson_id = p.lesson_id
  order by case when p.marked < 2 then 2 when 100 * p.got / p.out_of < coalesce(p_below, 70) then 0 else 1 end,
           case when p.out_of > 0 then p.got / p.out_of end nulls last, l.term, l.position
$$;

-- Same as in AI/20261209000001_revision_packs.sql, except: an area's skills come from its worksheets only; "seen"
-- means questions printed on a worksheet sent to the student (extra practice is never printed, so never seen that
-- way); extra practice shows as "TY5-A038 Extra 3".
create or replace function choose_revision_questions(p_student uuid, p_lessons uuid[], p_per_area integer default 5)
returns table (
  area_no integer, lesson_id uuid, lesson_code text, lesson_name text, available integer,
  question_id uuid, question_version_id uuid, source text, text text, answer_type text, answer jsonb,
  accepted_forms text[], marks smallint, marking_notes text, skill text, difficulty smallint
)
language plpgsql stable security definer set search_path = public as $$
declare
  a record;
  n integer := least(greatest(coalesce(p_per_area, 5), 1), 20);
  seen uuid[];
  sk text[];
  picked uuid[];
  total integer;
begin
  if not can_make_revision_pack(p_student) then raise exception 'Not allowed'; end if;
  if coalesce(cardinality(p_lessons), 0) = 0 then return; end if;
  if cardinality(p_lessons) > 10 then raise exception 'Tick at most 10 areas.'; end if;

  select coalesce(array_agg(distinct s.qid), '{}') into seen from (
    select q.id as qid from homework_results r
    join homework_sheets h on h.id = r.sheet_id
    join questions q on q.lesson_homework_id = h.lesson_homework_id and q.kind = 'worksheet'
    where r.student_id = p_student
    union
    select pq.question_id from revision_pack_questions pq join revision_packs p on p.id = pq.pack_id
    where p.student_id = p_student and pq.question_id is not null) s;

  for a in
    select l.id, l.code, l.name, l.subject_id, l.year_group, min(o.n)::integer as no
    from unnest(p_lessons) with ordinality o(id, n) join lessons l on l.id = o.id
    group by l.id order by min(o.n)
  loop
    select coalesce(array_agg(distinct b.skill), '{}') into sk
    from revision_bank b where b.lesson_id = a.id and b.kind = 'worksheet' and b.skill is not null;

    select coalesce(array_agg(c.question_version_id order by c.rank_order), '{}'), count(*)::integer into picked, total
    from (
      select b.question_version_id,
             row_number() over (order by coalesce(b.difficulty, 2), b.marks, (b.skill = any(sk)) desc, b.term,
                                b.lesson_position, b.slot, b.kind desc, b.sheet_position, b.question_version_id) as rank_order
      from revision_bank b
      where b.subject_id = a.subject_id and b.year_group = a.year_group
        and (b.skill = any(sk) or b.extra_skills && sk)
        and not (b.question_id = any(seen))
    ) c;
    picked := picked[1:n];
    seen := seen || coalesce((select array_agg(b.question_id) from revision_bank b where b.question_version_id = any(picked)), '{}');

    return query
      select a.no, a.id, a.code, a.name, total, b.question_id, b.question_version_id,
             b.homework_code || case when b.kind = 'extra' then ' Extra ' else ' Q' end || b.label,
             b.text, b.answer_type, b.answer, b.accepted_forms, b.marks, b.marking_notes, b.skill, b.difficulty
      from revision_bank b where b.question_version_id = any(picked)
      order by array_position(picked, b.question_version_id);
    if total = 0 then
      return query select a.no, a.id, a.code, a.name, 0, null::uuid, null::uuid, null::text, null::text, null::text,
                          null::jsonb, null::text[], null::smallint, null::text, null::text, null::smallint;
    end if;
  end loop;
end $$;

create or replace function save_revision_pack(p_student uuid, p_title text, p_items jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  pack uuid;
  lessons_in uuid[];
  subj text;
  yr smallint;
begin
  if not can_make_revision_pack(p_student) then raise exception 'Not allowed'; end if;
  if jsonb_typeof(coalesce(p_items, 'null')) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'Choose at least one question.';
  end if;
  if jsonb_array_length(p_items) > 100 then raise exception 'A pack can have at most 100 questions.'; end if;
  if exists (select 1 from jsonb_array_elements(p_items) e group by e->>'question_version_id' having count(*) > 1) then
    raise exception 'The same question is in the pack twice.';
  end if;

  create temp table if not exists pack_items (n integer, lesson_id uuid, qv uuid) on commit drop;
  truncate pack_items;
  insert into pack_items
  select i::integer, (e->>'lesson_id')::uuid, (e->>'question_version_id')::uuid
  from jsonb_array_elements(p_items) with ordinality t(e, i);

  if exists (select 1 from pack_items p left join lessons l on l.id = p.lesson_id where l.id is null) then
    raise exception 'An area in the pack is no longer in the Lesson library.';
  end if;
  select min(l.subject_id), min(l.year_group) into subj, yr from pack_items p join lessons l on l.id = p.lesson_id;
  if exists (select 1 from pack_items p join lessons l on l.id = p.lesson_id where l.subject_id <> subj or l.year_group <> yr) then
    raise exception 'A pack is for one subject and year group.';
  end if;
  if exists (select 1 from pack_items p left join revision_bank b on b.question_version_id = p.qv
             where b.question_version_id is null or b.subject_id <> subj or b.year_group <> yr) then
    raise exception 'A question is no longer approved in the question bank. Go back and choose again.';
  end if;

  select array_agg(lesson_id order by first_n) into lessons_in
  from (select lesson_id, min(n) as first_n from pack_items group by lesson_id) s;

  insert into revision_packs (student_id, subject_id, year_group, title, lesson_ids)
  values (p_student, subj, yr, coalesce(nullif(trim(p_title), ''), 'Revision pack'), lessons_in)
  returning id into pack;

  insert into revision_pack_questions (pack_id, position, area_no, area_name, lesson_id, question_id, question_version_id,
    source, text, answer_type, answer, accepted_forms, marks, marking_notes, skill, difficulty)
  select pack, row_number() over (order by array_position(lessons_in, p.lesson_id), p.n),
         array_position(lessons_in, p.lesson_id), l.name, l.id, b.question_id, b.question_version_id,
         b.homework_code || case when b.kind = 'extra' then ' Extra ' else ' Q' end || b.label,
         b.text, b.answer_type, b.answer, b.accepted_forms, b.marks, b.marking_notes, b.skill, b.difficulty
  from pack_items p join lessons l on l.id = p.lesson_id join revision_bank b on b.question_version_id = p.qv;
  return pack;
end $$;

revoke execute on function new_worksheet_version(uuid, text, text) from public, anon;
grant execute on function new_worksheet_version(uuid, text, text) to authenticated;
