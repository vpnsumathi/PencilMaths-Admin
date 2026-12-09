-- AI plan Part 3 (revision packs), step 2: Make revision pack (Help/AI/08-revision-packs.md).
-- No AI here either. The questions are PICKED from the approved question bank, never written by a computer.
--
-- choose_revision_questions(student, lessons, per_area = 5)
--   For each ticked lesson (an "area", in the order given):
--   1. its skills = the main skills of the approved questions on that lesson's own worksheets (current PDF only);
--   2. candidates = approved, current-PDF questions in the same subject and year whose main or extra skills
--      include one of those skills;
--   3. drops questions the student has seen: any question on a worksheet sent to them as homework (any status),
--      any question in an earlier revision pack for them, and any question already picked for an earlier area;
--   4. easiest first: difficulty (1 Recall, 2 Apply, 3 Reason; none counts as 2), then marks, then questions on the
--      area's main skill before "also tests" ones, then Lesson library order;
--   5. takes the first per_area. `available` says how many unseen questions the area had in total.
-- save_revision_pack(student, title, items)  records the pack and a copy of each question as it was (so a pack can
--   always be printed again, even after the worksheet changes or is deleted). Returns the pack id.
-- set_revision_pack_file(pack, drive id, link)  records the PDF saved in the student's Drive folder.
--
-- Who: staff, and teachers for students in their own open batches (my_student_ids). Nobody else, not students or
-- families. The tables are read-only to the app; all writes go through the functions above.
-- Kept in supabase/migrations/AI/. Run after AI/20261208000001_practice_areas.sql. Staging only. Safe to run twice.

-- Run-order guard (audit, 8 Dec 2026): a newer AI script (20261210000001_extra_practice.sql) replaces functions made here. Running this
-- older script after it would quietly put the old versions back, so it stops instead (nothing is changed).
do $$
begin
  if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'worksheet_versions' and column_name = 'kind') then
    raise exception 'Stop: the newer AI script 20261210000001_extra_practice.sql has already run on this database. Running this older script again would undo it.';
  end if;
end $$;

create table if not exists revision_packs (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references students(id) on delete cascade,
  subject_id text not null,
  year_group smallint not null,
  title text not null check (length(trim(title)) between 1 and 120),
  lesson_ids uuid[] not null,                 -- the areas ticked, in order
  drive_file_id text,                         -- the PDF in the student's Drive folder, once saved
  drive_url text,
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create index if not exists revision_packs_student_idx on revision_packs (student_id, created_at desc);

create table if not exists revision_pack_questions (
  pack_id uuid not null references revision_packs(id) on delete cascade,
  position smallint not null check (position >= 1),
  area_no smallint not null check (area_no >= 1),
  area_name text not null,                    -- the lesson name, kept if the lesson is later removed
  lesson_id uuid references lessons(id) on delete set null,
  question_id uuid references questions(id) on delete set null,                   -- for "seen before"
  question_version_id uuid references question_versions(id) on delete set null,
  source text not null,                       -- where it came from, e.g. TY5-A003 Q2
  text text not null,
  answer_type text not null,
  answer jsonb not null default '{}',
  accepted_forms text[] not null default '{}',
  marks smallint not null,
  marking_notes text,
  skill text,
  difficulty smallint,
  primary key (pack_id, position)
);
create index if not exists revision_pack_questions_question_idx on revision_pack_questions (question_id);

alter table revision_packs enable row level security;
alter table revision_pack_questions enable row level security;
drop policy if exists staff_read on revision_packs;
drop policy if exists teacher_read on revision_packs;
create policy staff_read on revision_packs for select to authenticated using ((select is_staff()));
create policy teacher_read on revision_packs for select to authenticated using (student_id in (select my_student_ids()));
drop policy if exists pack_read on revision_pack_questions;
create policy pack_read on revision_pack_questions for select to authenticated using (pack_id in (select id from revision_packs));
revoke all on revision_packs, revision_pack_questions from public, anon, authenticated;
grant select on revision_packs, revision_pack_questions to authenticated;

-- May the signed-in person make packs for this student?
create or replace function can_make_revision_pack(p_student uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select is_staff() or p_student in (select my_student_ids())
$$;

-- The question bank as packs use it: approved versions made for the worksheet's current PDF.
create or replace view revision_bank with (security_invoker = true) as
select qv.id as question_version_id, qv.question_id, qv.text, qv.answer_type, qv.answer, qv.accepted_forms, qv.marks,
       qv.marking_notes, qv.skill, qv.extra_skills, qv.difficulty, x.position as sheet_position, x.label,
       lh.id as lesson_homework_id, lh.code as homework_code, lh.slot, l.id as lesson_id, l.subject_id, l.year_group,
       l.term, l.position as lesson_position
from worksheet_versions v
join lesson_homework lh on lh.id = v.lesson_homework_id
join lessons l on l.id = lh.lesson_id
join worksheet_version_questions x on x.worksheet_version_id = v.id
join question_versions qv on qv.id = x.question_version_id
where v.status = 'approved' and v.drive_file_id is not distinct from lh.drive_file_id;
revoke all on revision_bank from public, anon, authenticated;

drop function if exists choose_revision_questions(uuid, uuid[], integer);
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
    join questions q on q.lesson_homework_id = h.lesson_homework_id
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
    from revision_bank b where b.lesson_id = a.id and b.skill is not null;

    select coalesce(array_agg(c.question_version_id order by c.rank_order), '{}'), count(*)::integer into picked, total
    from (
      select b.question_version_id,
             row_number() over (order by coalesce(b.difficulty, 2), b.marks, (b.skill = any(sk)) desc, b.term,
                                b.lesson_position, b.slot, b.sheet_position, b.question_version_id) as rank_order
      from revision_bank b   -- a question is on one worksheet, which has one approved version: one row per question
      where b.subject_id = a.subject_id and b.year_group = a.year_group
        and (b.skill = any(sk) or b.extra_skills && sk)
        and not (b.question_id = any(seen))
    ) c;
    picked := picked[1:n];
    seen := seen || coalesce((select array_agg(b.question_id) from revision_bank b where b.question_version_id = any(picked)), '{}');

    return query
      select a.no, a.id, a.code, a.name, total, b.question_id, b.question_version_id, b.homework_code || ' Q' || b.label,
             b.text, b.answer_type, b.answer, b.accepted_forms, b.marks, b.marking_notes, b.skill, b.difficulty
      from revision_bank b where b.question_version_id = any(picked)
      order by array_position(picked, b.question_version_id);
    if total = 0 then   -- still say the area was looked at, with no questions
      return query select a.no, a.id, a.code, a.name, 0, null::uuid, null::uuid, null::text, null::text, null::text,
                          null::jsonb, null::text[], null::smallint, null::text, null::text, null::smallint;
    end if;
  end loop;
end $$;

-- p_items: [{"lesson_id": "...", "question_version_id": "..."}, ...] in the order they print.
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
         b.homework_code || ' Q' || b.label, b.text, b.answer_type, b.answer, b.accepted_forms, b.marks,
         b.marking_notes, b.skill, b.difficulty
  from pack_items p join lessons l on l.id = p.lesson_id join revision_bank b on b.question_version_id = p.qv;
  return pack;
end $$;

create or replace function set_revision_pack_file(p_pack uuid, p_file_id text, p_url text) returns void
language plpgsql security definer set search_path = public as $$
declare
  st uuid;
begin
  select student_id into st from revision_packs where id = p_pack for update;
  if st is null or not can_make_revision_pack(st) then raise exception 'Not allowed'; end if;
  if nullif(trim(p_file_id), '') is null then raise exception 'The Drive file is missing.'; end if;
  update revision_packs set drive_file_id = trim(p_file_id), drive_url = nullif(trim(p_url), '') where id = p_pack;
end $$;

revoke execute on function can_make_revision_pack(uuid), choose_revision_questions(uuid, uuid[], integer),
  save_revision_pack(uuid, text, jsonb), set_revision_pack_file(uuid, text, text) from public, anon;
grant execute on function can_make_revision_pack(uuid), choose_revision_questions(uuid, uuid[], integer),
  save_revision_pack(uuid, text, jsonb), set_revision_pack_file(uuid, text, text) to authenticated;
