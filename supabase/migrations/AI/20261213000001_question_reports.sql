-- Report a problem with a question (Help/AI/11-report-a-problem.md).
--
-- The question bank is checked by a person before use, but mistakes still get through (a wrong answer, a typo, a
-- question that only works with its picture). Anyone who uses a question can now say so:
--   - staff and teachers: on the Worksheet review page (approved questions) and on a revision pack's page;
--   - students, or a family login for the child picked: on their own revision pack, by question number.
-- Each report has a reason:
--   wrong_answer    the answer (or the mark scheme) looks wrong
--   unclear         the question is unclear or has a mistake in it
--   needs_picture   it needs a picture or diagram (revision packs are text only)
--   other           something else (the note must say what)
--
-- While a question has an open report it is LEFT OUT OF NEW REVISION PACKS. A reviewer (admin, or a teacher of that
-- subject and year) then does one of three things:
--   - fixes it: starts a new version of the worksheet (or of its Extra practice), changes or removes the question and
--     approves. Approving closes the question's open reports as "fixed" by itself, but only if that approval really
--     changed or removed the question (a trigger on worksheet_versions; approve_worksheet_version is not replaced);
--   - "Not a problem": the reports are closed and the question can go into packs again;
--   - "Keep out of packs" (for example it needs its picture): it stays out of packs until someone presses
--     "Put back in packs".
-- Packs already made are not changed. Their page shows the report, so staff can tell the student.
--
-- Who can read reports: the same people who can read the question (staff, and teachers of that subject and year).
-- Students never read the table: my_question_reports() gives back only their own reports. All writes go through the
-- functions below. No AI here.
--
-- Replaces choose_revision_questions (only change: reported questions are left out). Because of that, the older
-- AI/20261210000001_extra_practice.sql now stops if it is run after this script.
-- Run after AI/20261212000001_revision_pack_tips.sql. Staging only. Safe to run twice.

-- 0. Needs the extra practice script (questions.kind), which made the version of choose_revision_questions replaced here.
do $$
begin
  if not exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'questions' and column_name = 'kind') then
    raise exception 'Stop: run AI/20261210000001_extra_practice.sql (and the AI scripts before it) first.';
  end if;
end $$;

-- 1. The reports ---------------------------------------------------------------------------------------------------
create table if not exists question_reports (
  id uuid primary key default gen_random_uuid(),
  question_id uuid not null references questions(id) on delete cascade,
  question_version_id uuid references question_versions(id) on delete set null,  -- the wording that was seen
  pack_id uuid references revision_packs(id) on delete set null,                  -- reported from this pack, if any
  pack_position smallint,                                                          -- the question's number in that pack
  reason text not null check (reason in ('wrong_answer', 'unclear', 'needs_picture', 'other')),
  note text check (note is null or length(note) <= 300),
  reporter text not null check (reporter in ('staff', 'teacher', 'student')),
  student_id uuid references students(id) on delete set null,                      -- set when a student or family login reported it
  reported_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  status text not null default 'open' check (status in ('open', 'fixed', 'dismissed', 'kept_out')),
  resolved_by uuid,
  resolved_at timestamptz,
  resolve_note text,
  check ((status = 'open') = (resolved_at is null))
);
-- Packs leave out questions with an open or "kept out" report; the review pages list them.
create index if not exists question_reports_active_idx on question_reports (question_id) where status in ('open', 'kept_out');
-- One open report per question per person (reporting again updates it); a family login may report for each child.
create unique index if not exists question_reports_one_open on question_reports
  (question_id, coalesce(reported_by, '00000000-0000-0000-0000-000000000000'), coalesce(student_id, '00000000-0000-0000-0000-000000000000'))
  where status = 'open';
create index if not exists question_reports_student_idx on question_reports (student_id, created_at desc) where student_id is not null;

alter table question_reports enable row level security;
drop policy if exists question_read on question_reports;
-- The questions table's own rules decide (staff_read, teacher_read): a report is visible to whoever can see its question.
create policy question_read on question_reports for select to authenticated using (question_id in (select id from questions));
revoke all on question_reports from public, anon, authenticated;
grant select on question_reports to authenticated;

-- For the Question bank and Worksheet review pages: each report with its question and worksheet.
-- label: as on the worksheet version the reported wording belongs to (newest), e.g. 3 or 2a.
create or replace view question_report_list with (security_invoker = true) as
select r.id, r.question_id, r.question_version_id, r.reason, r.note, r.reporter, r.status, r.created_at,
       r.resolved_at, r.resolve_note, r.pack_id, r.pack_position, p.student_id as pack_student_id,
       q.kind, q.lesson_homework_id, h.code as homework_code, l.code as lesson_code, l.name as lesson_name,
       l.subject_id, l.year_group, qv.text as question_text, qv.version_no as question_version_no,
       (select x.label from worksheet_version_questions x join worksheet_versions w on w.id = x.worksheet_version_id
        where x.question_version_id = r.question_version_id order by w.version_no desc limit 1) as label
from question_reports r
join questions q on q.id = r.question_id
join lesson_homework h on h.id = q.lesson_homework_id
join lessons l on l.id = h.lesson_id
left join question_versions qv on qv.id = r.question_version_id
left join revision_packs p on p.id = r.pack_id;
revoke all on question_report_list from public, anon;
grant select on question_report_list to authenticated;

-- 2. Reporting -------------------------------------------------------------------------------------------------------

-- Saves a report, or updates this person's open report on the same question (so pressing twice makes one report).
create or replace function save_question_report(p_question uuid, p_version uuid, p_pack uuid, p_position smallint,
                                                p_reason text, p_note text, p_reporter text, p_student uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  rid uuid;
  note_text text := nullif(left(regexp_replace(trim(coalesce(p_note, '')), '\s+', ' ', 'g'), 300), '');
begin
  if p_reason is null or p_reason not in ('wrong_answer', 'unclear', 'needs_picture', 'other') then
    raise exception 'Choose what is wrong with the question.';
  end if;
  if p_reason = 'other' and note_text is null then raise exception 'Say what is wrong with the question.'; end if;
  select id into rid from question_reports
  where question_id = p_question and status = 'open'
    and reported_by is not distinct from auth.uid() and student_id is not distinct from p_student
  for update;
  if rid is null then
    insert into question_reports (question_id, question_version_id, pack_id, pack_position, reason, note, reporter, student_id)
    values (p_question, p_version, p_pack, p_position, p_reason, note_text, p_reporter, p_student)
    returning id into rid;
  else
    update question_reports
    set question_version_id = p_version, pack_id = p_pack, pack_position = p_position, reason = p_reason,
        note = note_text, created_at = now()
    where id = rid;
  end if;
  return rid;
end $$;
-- Only the two functions below call it.
revoke execute on function save_question_report(uuid, uuid, uuid, smallint, text, text, text, uuid) from public, anon, authenticated;

-- Staff and teachers who can see the question. With p_pack: the question as printed in that pack. Without: the
-- question as it is in the question bank now (its approved worksheet or Extra practice version).
create or replace function report_question(p_question uuid, p_reason text, p_note text default null, p_pack uuid default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  q questions;
  ver uuid;
  pos smallint;
begin
  select * into q from questions where id = p_question;
  if not found then raise exception 'Question not found.'; end if;
  if not (is_staff() or can_review_worksheet(q.lesson_homework_id)) then raise exception 'Not allowed'; end if;
  if p_pack is not null then
    if not coalesce(can_make_revision_pack((select student_id from revision_packs where id = p_pack)), false) then
      raise exception 'Not allowed';
    end if;
    select question_version_id, position into ver, pos from revision_pack_questions
    where pack_id = p_pack and question_id = p_question order by position limit 1;
    if pos is null then raise exception 'That question is not in this pack.'; end if;
  else
    select x.question_version_id into ver
    from worksheet_versions w
    join worksheet_version_questions x on x.worksheet_version_id = w.id
    join question_versions qv on qv.id = x.question_version_id
    where w.lesson_homework_id = q.lesson_homework_id and w.kind = q.kind and w.status = 'approved' and qv.question_id = q.id;
    if ver is null then raise exception 'Only approved questions can be reported. Change a draft question directly.'; end if;
  end if;
  return save_question_report(q.id, ver, p_pack, pos, p_reason, p_note,
                              case when is_staff() then 'staff' else 'teacher' end, null);
end $$;

-- The signed-in student (or a family login, for the child picked): question number p_position of their own pack.
create or replace function report_my_pack_question(p_pack uuid, p_position integer, p_reason text, p_note text default null)
returns void
language plpgsql security definer set search_path = public as $$
declare
  st uuid := current_student_id();
  pq revision_pack_questions;
begin
  if st is null or not exists (select 1 from revision_packs where id = p_pack and student_id = st) then
    raise exception 'Not your revision pack.';
  end if;
  select * into pq from revision_pack_questions where pack_id = p_pack and position = p_position;
  if not found then raise exception 'This pack has no question %.', p_position; end if;
  if pq.question_id is null then raise exception 'Thank you. That question has already been taken out of the question bank.'; end if;
  perform save_question_report(pq.question_id, pq.question_version_id, p_pack, pq.position, p_reason, p_note, 'student', st);
end $$;

-- The signed-in student's own reports on their packs (newest 200), to show "you reported question 3" on the page.
create or replace function my_question_reports() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('pack_id', r.pack_id, 'position', r.pack_position, 'reason', r.reason,
                                               'status', r.status, 'created_at', r.created_at) order by r.created_at desc), '[]'::jsonb)
  from (select * from question_reports
        where student_id = current_student_id() and pack_id is not null
        order by created_at desc limit 200) r
$$;

-- 3. Dealing with reports ----------------------------------------------------------------------------------------------
-- Admins and teachers of that subject and year (the people who can change the question). Per question, not per report:
--   'dismissed'  "Not a problem": its open reports are closed. It can go into packs again (unless it is kept out).
--   'kept_out'   "Keep out of packs": its open reports stay on record and it is left out of new packs.
--   'put_back'   "Put back in packs": undoes Keep out of packs.
-- Returns how many reports changed.
create or replace function resolve_question_reports(p_question uuid, p_status text, p_note text default null) returns integer
language plpgsql security definer set search_path = public as $$
declare
  hw uuid;
  n integer;
begin
  select lesson_homework_id into hw from questions where id = p_question;
  if hw is null then raise exception 'Question not found.'; end if;
  if not can_review_worksheet(hw) then raise exception 'Not allowed'; end if;
  if p_status not in ('dismissed', 'kept_out', 'put_back') then
    raise exception 'Choose Not a problem, Keep out of packs or Put back in packs.';
  end if;
  update question_reports
  set status = case when p_status = 'kept_out' then 'kept_out' else 'dismissed' end,
      resolved_at = now(), resolved_by = auth.uid(),
      resolve_note = coalesce(nullif(left(trim(coalesce(p_note, '')), 300), ''), case when p_status = 'put_back' then 'Put back in packs' end)
  where question_id = p_question and status = case when p_status = 'put_back' then 'kept_out' else 'open' end;
  get diagnostics n = row_count;
  return n;
end $$;

-- Approving a version closes the open reports on each question that this approval changed or removed, compared with
-- the version it replaces. A report on a question that was not touched stays open.
create or replace function close_fixed_question_reports() returns trigger
language plpgsql set search_path = public as $$
declare
  prev uuid;
begin
  select id into prev from worksheet_versions
  where lesson_homework_id = new.lesson_homework_id and kind = new.kind and status = 'retired' and id <> new.id
  order by retired_at desc, version_no desc limit 1;

  update question_reports r
  set status = 'fixed', resolved_at = now(), resolved_by = auth.uid(),
      resolve_note = case when c.now_qv is null then 'Removed' else 'Changed' end || ' in version ' || new.version_no
  from (
    select r2.id,
           (select x.question_version_id from worksheet_version_questions x join question_versions qv on qv.id = x.question_version_id
            where x.worksheet_version_id = new.id and qv.question_id = r2.question_id limit 1) as now_qv,
           (select x.question_version_id from worksheet_version_questions x join question_versions qv on qv.id = x.question_version_id
            where x.worksheet_version_id = prev and qv.question_id = r2.question_id limit 1) as before_qv
    from question_reports r2
    join questions q on q.id = r2.question_id
    where q.lesson_homework_id = new.lesson_homework_id and q.kind = new.kind and r2.status = 'open'
  ) c
  where r.id = c.id and c.now_qv is distinct from c.before_qv;
  return null;
end $$;
drop trigger if exists close_fixed_reports on worksheet_versions;
create trigger close_fixed_reports after update of status on worksheet_versions
  for each row when (old.status = 'draft' and new.status = 'approved') execute function close_fixed_question_reports();

-- 4. Revision packs leave out reported questions ------------------------------------------------------------------------
-- Same as in AI/20261210000001_extra_practice.sql, plus: no question with an open or "kept out" report.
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
    where p.student_id = p_student and pq.question_id is not null
    union
    select qr.question_id from question_reports qr where qr.status in ('open', 'kept_out')) s;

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

revoke execute on function report_question(uuid, text, text, uuid), report_my_pack_question(uuid, integer, text, text),
  my_question_reports(), resolve_question_reports(uuid, text, text) from public, anon;
grant execute on function report_question(uuid, text, text, uuid), report_my_pack_question(uuid, integer, text, text),
  my_question_reports(), resolve_question_reports(uuid, text, text) to authenticated;
