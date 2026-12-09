-- AI plan, stage 1, step 1: the question bank (Help/AI/01-ai-plan.md, Part 1).
-- Each Lesson library worksheet (a lesson_homework row: Hw-1, Hw-2 or Hw-3 of a lesson) gets its questions and
-- answers, so that later steps can search them (revision packs) and mark hand-ins against them (AI marking).
-- No AI here yet. This is the data the AI will use, and the rules that keep it trustworthy.
--
--  1. worksheet_versions          One row per version of a worksheet. Status draft -> approved -> retired.
--                                 At most one draft and one approved version per worksheet at a time.
--  2. questions                   A question's stable id. It never changes, so results and marks can point at it.
--  3. question_versions           What a question says at one point in time: text, answer, marks, skill...
--                                 Never edited once an approved (or retired) worksheet version uses it.
--  4. worksheet_version_questions Which question versions make up a worksheet version, in order, with labels.
--  5. worksheet_events            Log: who created, saved, approved, retired or discarded which version, and when.
--  6. worksheet_status            View for the Worksheet review page: one row per worksheet.
--  7. Functions the app uses (each is one all-or-nothing save):
--       new_worksheet_version(worksheet, note)            Start a draft (copies the current questions).
--       save_worksheet_draft(version, questions)          Save the draft's whole question list.
--       approve_worksheet_version(version, pdf, note)     Approve it; the previous approved version is retired.
--       discard_worksheet_draft(version)                  Throw a draft away.
--       search_questions_keyword(query, filters...)       Keyword search over approved questions (the baseline).
--
-- The rules (as agreed in the plan):
--   - Any change (the PDF or any question) means a new worksheet version. Approved versions are frozen.
--   - Approval is per version, by an admin or by a teacher who teaches that subject and year group
--     (an open batch of theirs). Operations and head-teacher staff can read but not approve.
--   - An approved version is for one exact PDF. If the worksheet's PDF or code changes later, that version is
--     shown as "PDF changed" and is not used by search (or, later, marking) until a new version is approved.
--   - Students and families can't see any of this: these tables hold the answers.
--
-- Changes only happen through the functions in 7 (the tables are read-only for signed-in users), because
-- "frozen once approved" and "one approved version" can't be checked by row rules alone. The functions run
-- as the database owner but check who is signed in first, the same way as the app's other checks.
-- No embeddings yet: plain keyword search comes first and vectors are only added if they beat it (plan, stage 2).
-- Safe to run twice.
-- Kept in supabase/migrations/AI/ with the other AI scripts. Run after 20261108000001_gcse_year_groups.sql.
-- Run on Staging first; on Production at go-live.

-- 1-4. Tables -------------------------------------------------------------------------------------------------

-- Run-order guard (audit, 8 Dec 2026): a newer AI script (20261204000001_question_bank_skills.sql) replaces functions made here. Running this
-- older script after it would quietly put the old versions back, so it stops instead (nothing is changed).
do $$
begin
  if to_regclass('public.skills') is not null then
    raise exception 'Stop: the newer AI script 20261204000001_question_bank_skills.sql has already run on this database. Running this older script again would undo it.';
  end if;
end $$;

create table if not exists worksheet_versions (
  id uuid primary key default gen_random_uuid(),
  lesson_homework_id uuid not null references lesson_homework(id) on delete cascade,
  version_no integer not null check (version_no >= 1),
  status text not null default 'draft' check (status in ('draft', 'approved', 'retired')),
  homework_code text not null,       -- the worksheet code (e.g. TY5-A001) this version was made for
  drive_file_id text,                -- the exact PDF it was approved for (set on approval)
  change_note text,                  -- what changed, in the reviewer's words
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  approved_by uuid,
  approved_at timestamptz,
  retired_at timestamptz,
  unique (lesson_homework_id, version_no),
  check ((status = 'draft') = (approved_at is null)),
  check ((status = 'retired') = (retired_at is not null))
);
create unique index if not exists worksheet_versions_one_approved on worksheet_versions(lesson_homework_id) where status = 'approved';
create unique index if not exists worksheet_versions_one_draft on worksheet_versions(lesson_homework_id) where status = 'draft';

create table if not exists questions (
  id uuid primary key default gen_random_uuid(),
  lesson_homework_id uuid not null references lesson_homework(id) on delete cascade,
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create index if not exists questions_worksheet_idx on questions(lesson_homework_id);

-- answer_type:  number            a number, optionally with units and a tolerance: { value, units?, tolerance? }
--               fraction          { value: "3/4" }; accepted_forms can list "0.75", "75%"
--               expression        algebra, e.g. { value: "2x + 6" }; accepted_forms for equivalent forms
--               multiple_choice   { value: "B", choices?: ["A", "B", "C", "D"] }
--               short_text        a word or phrase, e.g. { value: "isosceles" }
--               working           a method / "show that" question: marking_notes holds the mark scheme
create table if not exists question_versions (
  id uuid primary key default gen_random_uuid(),
  question_id uuid not null references questions(id) on delete cascade,
  version_no integer not null check (version_no >= 1),
  text text not null check (length(trim(text)) > 0),
  answer_type text not null check (answer_type in ('number', 'fraction', 'expression', 'multiple_choice', 'short_text', 'working')),
  answer jsonb not null default '{}' check (jsonb_typeof(answer) = 'object'),
  accepted_forms text[] not null default '{}',
  marks smallint not null default 1 check (marks between 1 and 50),
  marking_notes text,
  skill text check (skill is null or (skill = lower(trim(skill)) and skill <> '')),
  difficulty smallint check (difficulty between 1 and 3),
  -- Keyword search: the skill counts most, then the question text, then the marking notes.
  search tsvector generated always as (
    setweight(to_tsvector('english', coalesce(skill, '')), 'A') ||
    setweight(to_tsvector('english', text), 'B') ||
    setweight(to_tsvector('english', coalesce(marking_notes, '')), 'D')) stored,
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  unique (question_id, version_no),
  check (answer_type = 'working' or length(trim(coalesce(answer->>'value', ''))) > 0),
  check (answer_type <> 'working' or length(trim(coalesce(marking_notes, ''))) > 0)
);
create index if not exists question_versions_search_idx on question_versions using gin (search);
create index if not exists question_versions_skill_idx on question_versions(skill);

create table if not exists worksheet_version_questions (
  worksheet_version_id uuid not null references worksheet_versions(id) on delete cascade,
  question_version_id uuid not null references question_versions(id),
  position smallint not null check (position >= 1),
  label text not null check (length(trim(label)) > 0),   -- as printed on the sheet: 1, 2a, 2b...
  primary key (worksheet_version_id, position),
  unique (worksheet_version_id, label),
  unique (worksheet_version_id, question_version_id)
);
create index if not exists worksheet_version_questions_qv_idx on worksheet_version_questions(question_version_id);

-- 5. Log --------------------------------------------------------------------------------------------------------
create table if not exists worksheet_events (
  id bigint generated always as identity primary key,
  lesson_homework_id uuid not null references lesson_homework(id) on delete cascade,
  worksheet_version_id uuid references worksheet_versions(id) on delete set null,  -- empty once a draft is discarded
  version_no integer not null,
  action text not null check (action in ('created', 'saved', 'approved', 'retired', 'discarded')),
  done_by uuid default auth.uid(),
  done_at timestamptz not null default now(),
  details jsonb not null default '{}'
);
create index if not exists worksheet_events_worksheet_idx on worksheet_events(lesson_homework_id, done_at desc);

-- Frozen means frozen, even for someone working directly in the SQL editor.
create or replace function worksheet_frozen_check() returns trigger
language plpgsql set search_path = public as $$
begin
  if tg_table_name = 'worksheet_version_questions' then
    if exists (select 1 from worksheet_versions where id = new.worksheet_version_id and status <> 'draft') then
      raise exception 'This worksheet version is approved or retired, so its questions can''t change. Start a new version.';
    end if;
  elsif tg_table_name = 'question_versions' then
    if exists (select 1 from worksheet_version_questions l join worksheet_versions v on v.id = l.worksheet_version_id
               where l.question_version_id = old.id and v.status <> 'draft') then
      raise exception 'This question is used by an approved or retired worksheet version, so it can''t change. Start a new version.';
    end if;
  elsif tg_table_name = 'worksheet_versions' then
    if old.status = 'retired'
       or (old.status = 'approved' and (new.status <> 'retired' or new.drive_file_id is distinct from old.drive_file_id
           or new.homework_code is distinct from old.homework_code or new.approved_by is distinct from old.approved_by
           or new.approved_at is distinct from old.approved_at)) then
      raise exception 'An approved worksheet version can only be retired, and a retired one can''t change.';
    end if;
  end if;
  return new;
end $$;

drop trigger if exists frozen_links on worksheet_version_questions;
create trigger frozen_links before insert or update on worksheet_version_questions
  for each row execute function worksheet_frozen_check();
drop trigger if exists frozen_questions on question_versions;
create trigger frozen_questions before update on question_versions
  for each row execute function worksheet_frozen_check();
drop trigger if exists frozen_versions on worksheet_versions;
create trigger frozen_versions before update on worksheet_versions
  for each row execute function worksheet_frozen_check();

-- Who may read: all active staff, and teachers for the subject and year groups they teach (my_lesson_ids()).
-- Nobody may write directly; the functions below do the writing.
do $$
declare t text;
begin
  foreach t in array array['worksheet_versions', 'questions', 'worksheet_events'] loop
    execute format('alter table %I enable row level security', t);
    execute format('drop policy if exists staff_read on %I', t);
    execute format('drop policy if exists teacher_read on %I', t);
    execute format('create policy staff_read on %I for select to authenticated using ((select is_staff()))', t);
    execute format('create policy teacher_read on %I for select to authenticated using (lesson_homework_id in '
                   '(select h.id from lesson_homework h where h.lesson_id in (select my_lesson_ids())))', t);
  end loop;
end $$;

alter table question_versions enable row level security;
drop policy if exists staff_read on question_versions;
drop policy if exists teacher_read on question_versions;
create policy staff_read on question_versions for select to authenticated using ((select is_staff()));
create policy teacher_read on question_versions for select to authenticated using (question_id in (
  select q.id from questions q join lesson_homework h on h.id = q.lesson_homework_id where h.lesson_id in (select my_lesson_ids())));

alter table worksheet_version_questions enable row level security;
drop policy if exists staff_read on worksheet_version_questions;
drop policy if exists teacher_read on worksheet_version_questions;
create policy staff_read on worksheet_version_questions for select to authenticated using ((select is_staff()));
create policy teacher_read on worksheet_version_questions for select to authenticated using (worksheet_version_id in (
  select v.id from worksheet_versions v join lesson_homework h on h.id = v.lesson_homework_id where h.lesson_id in (select my_lesson_ids())));

revoke all on worksheet_versions, questions, question_versions, worksheet_version_questions, worksheet_events from public, anon, authenticated;
grant select on worksheet_versions, questions, question_versions, worksheet_version_questions, worksheet_events to authenticated;

-- 6. Worksheet review page: one row per Lesson library worksheet ------------------------------------------------
-- pdf_changed: the approved version was approved for a different PDF or worksheet code than the one there now.
create or replace view worksheet_status with (security_invoker = true) as
select h.id as lesson_homework_id, h.code as homework_code, h.slot, h.drive_file_id, h.file_name,
       l.id as lesson_id, l.code as lesson_code, l.name as lesson_name, l.subject_id, l.year_group, l.term, l.position,
       a.id as approved_version_id, a.version_no as approved_version_no, a.approved_at, a.approved_by,
       (a.id is not null and (a.drive_file_id is distinct from h.drive_file_id or a.homework_code <> h.code)) as pdf_changed,
       (select count(*) from worksheet_version_questions x where x.worksheet_version_id = a.id) as approved_questions,
       (select coalesce(sum(qv.marks), 0) from worksheet_version_questions x join question_versions qv on qv.id = x.question_version_id
         where x.worksheet_version_id = a.id) as approved_total_marks,
       d.id as draft_version_id, d.version_no as draft_version_no,
       (select count(*) from worksheet_version_questions x where x.worksheet_version_id = d.id) as draft_questions
from lesson_homework h
join lessons l on l.id = h.lesson_id
left join worksheet_versions a on a.lesson_homework_id = h.id and a.status = 'approved'
left join worksheet_versions d on d.lesson_homework_id = h.id and d.status = 'draft';
revoke all on worksheet_status from public, anon;
grant select on worksheet_status to authenticated;

-- 7. Functions --------------------------------------------------------------------------------------------------

-- Admins, and teachers of that subject and year group. Everyone else: no.
create or replace function can_review_worksheet(p_lesson_homework uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select is_admin() or exists (select 1 from lesson_homework h
                               where h.id = p_lesson_homework and h.lesson_id in (select my_lesson_ids()))
$$;

-- Start a new draft version of a worksheet. It starts with the questions of the newest version (if any),
-- so the reviewer only changes what is different. If a draft is already open, that draft is returned instead.
create or replace function new_worksheet_version(p_lesson_homework uuid, p_note text default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  hw lesson_homework;
  vid uuid;
  prev uuid;
  n integer;
begin
  if not can_review_worksheet(p_lesson_homework) then raise exception 'Not allowed'; end if;
  select * into hw from lesson_homework where id = p_lesson_homework for update;
  if not found then raise exception 'Worksheet not found.'; end if;

  select id into vid from worksheet_versions where lesson_homework_id = hw.id and status = 'draft';
  if vid is not null then return vid; end if;

  select id, version_no into prev, n from worksheet_versions where lesson_homework_id = hw.id order by version_no desc limit 1;
  insert into worksheet_versions (lesson_homework_id, version_no, homework_code, change_note)
  values (hw.id, coalesce(n, 0) + 1, hw.code, nullif(trim(p_note), ''))
  returning id into vid;

  insert into worksheet_version_questions (worksheet_version_id, question_version_id, position, label)
  select vid, question_version_id, position, label from worksheet_version_questions where worksheet_version_id = prev;

  insert into worksheet_events (lesson_homework_id, worksheet_version_id, version_no, action, details)
  values (hw.id, vid, coalesce(n, 0) + 1, 'created', jsonb_build_object('copied_from_version', n));
  return vid;
end $$;

-- Save a draft's whole question list, in order. Anything not in the list is removed from the draft.
-- p_questions = [{ question_id?, label, text, answer_type, answer: { value, ... }, accepted_forms?: [..],
--                  marks?, marking_notes?, skill?, difficulty? }, ...]
-- question_id: leave it out for a new question; keep it for an existing one, so its history stays linked.
-- An unchanged question keeps its current version. A changed one gets a new version, unless the version
-- being changed is only used by this draft (then it is simply updated, so saving often doesn't pile up versions).
-- Returns { questions, total_marks }.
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
    skill_text := nullif(lower(trim(item->>'skill')), '');

    if qid is null then
      insert into questions (lesson_homework_id) values (v.lesson_homework_id) returning id into qid;
      cur := null;
    else
      if not exists (select 1 from questions where id = qid and lesson_homework_id = v.lesson_homework_id) then
        raise exception 'Question % belongs to a different worksheet.', pos;
      end if;
      -- The version of this question the draft has now, otherwise its newest version.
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
       and cur.difficulty is not distinct from (item->>'difficulty')::smallint then
      qvid := cur.id;                                    -- unchanged
    elsif cur.id is not null and not exists (
            select 1 from worksheet_version_questions l join worksheet_versions w on w.id = l.worksheet_version_id
            where l.question_version_id = cur.id and w.id <> v.id) then
      update question_versions                           -- only this draft uses it: change it in place
      set text = trim(item->>'text'), answer_type = item->>'answer_type', answer = coalesce(item->'answer', '{}'),
          accepted_forms = coalesce((select array_agg(trim(f)) from jsonb_array_elements_text(item->'accepted_forms') f where trim(f) <> ''), '{}'),
          marks = coalesce((item->>'marks')::smallint, 1), marking_notes = nullif(trim(item->>'marking_notes'), ''),
          skill = skill_text, difficulty = (item->>'difficulty')::smallint
      where id = cur.id;
      qvid := cur.id;
    else
      insert into question_versions (question_id, version_no, text, answer_type, answer, accepted_forms, marks,
                                     marking_notes, skill, difficulty)
      values (qid, coalesce((select max(version_no) from question_versions where question_id = qid), 0) + 1,
              trim(item->>'text'), item->>'answer_type', coalesce(item->'answer', '{}'),
              coalesce((select array_agg(trim(f)) from jsonb_array_elements_text(item->'accepted_forms') f where trim(f) <> ''), '{}'),
              coalesce((item->>'marks')::smallint, 1), nullif(trim(item->>'marking_notes'), ''),
              skill_text, (item->>'difficulty')::smallint)
      returning id into qvid;
    end if;

    links := links || jsonb_build_object('qv', qvid, 'position', pos, 'label', trim(coalesce(item->>'label', pos::text)));
  end loop;

  delete from worksheet_version_questions where worksheet_version_id = v.id;
  insert into worksheet_version_questions (worksheet_version_id, question_version_id, position, label)
  select v.id, (x->>'qv')::uuid, (x->>'position')::smallint, x->>'label' from jsonb_array_elements(links) x;

  -- Tidy up: question versions (and new questions) that were only in this draft and have just been removed.
  delete from question_versions qv using questions q
  where q.id = qv.question_id and q.lesson_homework_id = v.lesson_homework_id
    and not exists (select 1 from worksheet_version_questions l where l.question_version_id = qv.id);
  delete from questions q where q.lesson_homework_id = v.lesson_homework_id
    and not exists (select 1 from question_versions qv where qv.question_id = q.id);

  insert into worksheet_events (lesson_homework_id, worksheet_version_id, version_no, action, details)
  values (v.lesson_homework_id, v.id, v.version_no, 'saved', jsonb_build_object('questions', pos));

  return jsonb_build_object('questions', pos, 'total_marks',
    (select coalesce(sum(qv.marks), 0) from worksheet_version_questions l join question_versions qv on qv.id = l.question_version_id
     where l.worksheet_version_id = v.id));
end $$;

-- Approve a draft. p_drive_file_id is the PDF the reviewer was looking at: it must still be the worksheet's
-- PDF, so an approval always names one exact PDF. The previously approved version (if any) is retired.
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
  where lesson_homework_id = v.lesson_homework_id and status = 'approved'
  returning id, version_no into old_id, old_no;
  if old_id is not null then
    insert into worksheet_events (lesson_homework_id, worksheet_version_id, version_no, action, details)
    values (v.lesson_homework_id, old_id, old_no, 'retired', jsonb_build_object('replaced_by_version', v.version_no));
  end if;

  update worksheet_versions
  set status = 'approved', approved_by = auth.uid(), approved_at = now(), drive_file_id = hw.drive_file_id,
      homework_code = hw.code, change_note = coalesce(nullif(trim(p_note), ''), change_note)
  where id = v.id;
  insert into worksheet_events (lesson_homework_id, worksheet_version_id, version_no, action, details)
  values (v.lesson_homework_id, v.id, v.version_no, 'approved',
          jsonb_build_object('drive_file_id', hw.drive_file_id, 'homework_code', hw.code, 'note', nullif(trim(p_note), '')));
end $$;

-- Throw away a draft (approved and retired versions are kept for good).
create or replace function discard_worksheet_draft(p_version uuid) returns void
language plpgsql security definer set search_path = public as $$
declare v worksheet_versions;
begin
  select * into v from worksheet_versions where id = p_version for update;
  if not found then raise exception 'Worksheet version not found.'; end if;
  if not can_review_worksheet(v.lesson_homework_id) then raise exception 'Not allowed'; end if;
  if v.status <> 'draft' then raise exception 'Only a draft can be discarded.'; end if;

  insert into worksheet_events (lesson_homework_id, worksheet_version_id, version_no, action)
  values (v.lesson_homework_id, v.id, v.version_no, 'discarded');
  delete from worksheet_versions where id = v.id;
  delete from question_versions qv using questions q
  where q.id = qv.question_id and q.lesson_homework_id = v.lesson_homework_id
    and not exists (select 1 from worksheet_version_questions l where l.question_version_id = qv.id);
  delete from questions q where q.lesson_homework_id = v.lesson_homework_id
    and not exists (select 1 from question_versions qv where qv.question_id = q.id);
end $$;

-- Keyword search, the baseline every later search must beat (plan: 20 teacher queries, top 5, 18 of 20).
-- Only questions in a worksheet's current approved version whose PDF hasn't changed since approval.
-- Runs with the caller's rights, so a teacher only finds questions for the subjects and years they teach.
-- An empty query lists by lesson order, using only the filters. Answers are not returned here.
-- websearch_to_tsquery understands: fractions decimals   "place value"   fractions -percentages   area or perimeter
create or replace function search_questions_keyword(
  p_query text, p_subject text default null, p_year smallint default null, p_skill text default null,
  p_difficulty smallint default null, p_limit integer default 5)
returns table (question_id uuid, question_version_id uuid, label text, text text, skill text, difficulty smallint,
               marks smallint, answer_type text, homework_code text, lesson_code text, lesson_name text, rank real)
language sql stable security invoker set search_path = public as $$
  with q as (select case when length(trim(coalesce(p_query, ''))) > 0 then websearch_to_tsquery('english', p_query) end as tsq)
  select qv.question_id, qv.id, l.label, qv.text, qv.skill, qv.difficulty, qv.marks, qv.answer_type,
         h.code, ls.code, ls.name,
         case when q.tsq is null then 0
              else ts_rank_cd(qv.search, q.tsq) + 0.5 * ts_rank_cd(to_tsvector('english', ls.module || ' ' || ls.name), q.tsq) end::real
  from q, worksheet_versions v
  join lesson_homework h on h.id = v.lesson_homework_id
  join lessons ls on ls.id = h.lesson_id
  join worksheet_version_questions l on l.worksheet_version_id = v.id
  join question_versions qv on qv.id = l.question_version_id
  where v.status = 'approved' and v.drive_file_id is not distinct from h.drive_file_id and v.homework_code = h.code
    and (p_subject is null or ls.subject_id = p_subject)
    and (p_year is null or ls.year_group = p_year)
    and (p_skill is null or qv.skill = lower(trim(p_skill)))
    and (p_difficulty is null or qv.difficulty = p_difficulty)
    and (q.tsq is null or qv.search @@ q.tsq or to_tsvector('english', ls.module || ' ' || ls.name) @@ q.tsq)
  order by 12 desc, ls.year_group, ls.term, ls.position, h.slot, l.position
  limit least(greatest(coalesce(p_limit, 5), 1), 50)
$$;

-- The skills already in use, for the skill box's suggestions (keeps spellings consistent).
create or replace function question_skills(p_subject text default null) returns table (skill text, questions bigint)
language sql stable security invoker set search_path = public as $$
  select qv.skill, count(distinct qv.question_id) from question_versions qv
  join questions q on q.id = qv.question_id
  join lesson_homework h on h.id = q.lesson_homework_id
  join lessons ls on ls.id = h.lesson_id
  where qv.skill is not null and (p_subject is null or ls.subject_id = p_subject)
  group by qv.skill order by qv.skill
$$;

revoke execute on function can_review_worksheet(uuid), new_worksheet_version(uuid, text), save_worksheet_draft(uuid, jsonb),
  approve_worksheet_version(uuid, text, text), discard_worksheet_draft(uuid),
  search_questions_keyword(text, text, smallint, text, smallint, integer), question_skills(text), worksheet_frozen_check()
  from public, anon;
grant execute on function can_review_worksheet(uuid), new_worksheet_version(uuid, text), save_worksheet_draft(uuid, jsonb),
  approve_worksheet_version(uuid, text, text), discard_worksheet_draft(uuid),
  search_questions_keyword(text, text, smallint, text, smallint, integer), question_skills(text)
  to authenticated;
