-- Lesson Tracker: a planned date for every class of a batch's lesson plan, set once by an admin, so staff can
-- see whether the teacher finishes each lesson on its date (guide 14, section 12; plan: plans/lesson-tracker.md).
--
--   lessons.class_no         the "Class No." column of the lesson plan spreadsheet (empty = no class date)
--   lessons.active           false once a lesson is no longer in the spreadsheet (kept for its history)
--   batch_trackers           one row per batch with a tracker: start date, teaching days, scope
--   batch_class_dates        the snapshot: one row for EVERY class (term + Class No.) when the tracker was set,
--                            with its date, or why it has none, and the lessons it held then
--   set_lesson_tracker(...)  admin only; checks every rule again and replaces the tracker in one go
--   clear_lesson_tracker(..) admin only
--   my_lesson_plan()         the signed-in student's (or family's chosen child's) own classes, for /me/lesson-plan
--
-- Holidays: 21 December to 1 January, Maundy Thursday to Easter Sunday, and nothing on or after 21 July.
-- The app works the dates out (web/src/lib/lessons/tracker.ts); the database does not trust them and checks that
-- they are exactly the batch's teaching days in order. Nothing here runs when a page loads.
--
-- Run after 20261118000001_meet_linking.sql. Staging first; Production at go-live. Safe to run twice.

-- 1. The library: Class No. and whether the lesson is still in the spreadsheet.
alter table lessons add column if not exists class_no smallint;
alter table lessons drop constraint if exists lessons_class_no_check;
alter table lessons add constraint lessons_class_no_check check (class_no > 0);
alter table lessons add column if not exists active boolean not null default true;

-- 2. The tracker of a batch.
create table if not exists batch_trackers (
  batch_id  uuid primary key references batches(id) on delete cascade,
  start_on  date not null,
  weekdays  smallint[] not null,                      -- 1 = Monday … 7 = Sunday, as in batch_slots
  scope     text not null check (scope in ('whole_year', 'remaining')),
  set_by    uuid references staff(id) on delete set null,
  set_at    timestamptz not null default now()
);

-- One row per class of the plan when the tracker was set (term + Class No.), so lessons sharing a Class No.
-- can never get different dates, and a class that didn't fit is told apart from one added later.
create table if not exists batch_class_dates (
  batch_id   uuid not null references batch_trackers(batch_id) on delete cascade,
  term       smallint not null,
  class_no   smallint not null,
  state      text not null check (state in ('planned', 'unplaced', 'done_before')),
  planned_on date,
  lesson_ids uuid[] not null,
  primary key (batch_id, term, class_no),
  constraint batch_class_dates_date_check check ((state = 'planned') = (planned_on is not null))
);

-- 3. Reading: all staff, and a teacher for their own open batches. Writing only through the functions below.
alter table batch_trackers enable row level security;
alter table batch_class_dates enable row level security;
drop policy if exists staff_read on batch_trackers;
drop policy if exists teacher_read on batch_trackers;
drop policy if exists staff_read on batch_class_dates;
drop policy if exists teacher_read on batch_class_dates;
create policy staff_read on batch_trackers for select to authenticated using ((select is_staff()));
create policy teacher_read on batch_trackers for select to authenticated using (batch_id in (select my_batch_ids()));
create policy staff_read on batch_class_dates for select to authenticated using ((select is_staff()));
create policy teacher_read on batch_class_dates for select to authenticated using (batch_id in (select my_batch_ids()));
revoke all on batch_trackers, batch_class_dates from anon;
revoke insert, update, delete, truncate on batch_trackers, batch_class_dates from authenticated;
grant select on batch_trackers, batch_class_dates to authenticated;

-- 4. The calendar rules (the same as tracker.ts).
-- Easter Sunday in the Gregorian calendar ("Anonymous" / Meeus algorithm).
create or replace function easter_sunday(p_year int) returns date
language plpgsql immutable as $$
declare a int; b int; c int; d int; e int; f int; g int; h int; i int; k int; l int; m int;
begin
  a := p_year % 19; b := p_year / 100; c := p_year % 100; d := b / 4; e := b % 4;
  f := (b + 8) / 25; g := (b - f + 1) / 3; h := (19 * a + b - d - g + 15) % 30;
  i := c / 4; k := c % 4; l := (32 + 2 * e + 2 * i - h - k) % 7; m := (a + 11 * h + 22 * l) / 451;
  return make_date(p_year, (h + l - 7 * m + 114) / 31, (h + l - 7 * m + 114) % 31 + 1);
end $$;

-- No class on or after 21 July: the first 21 July after the start date.
create or replace function lesson_tracker_cutoff(p_start date) returns date
language sql immutable as $$
  select make_date(extract(year from p_start)::int
                   + case when p_start < make_date(extract(year from p_start)::int, 7, 21) then 0 else 1 end, 7, 21)
$$;

-- Every teaching day from the start date to the cut-off, numbered 1, 2, 3 …: a selected weekday, not
-- 21 Dec–1 Jan, not Maundy Thursday–Easter Sunday.
create or replace function lesson_tracker_days(p_start date, p_weekdays smallint[]) returns table (n int, day date)
language sql immutable as $$
  select (row_number() over (order by d))::int, d
  from (select g::date as d from generate_series(p_start::timestamp, (lesson_tracker_cutoff(p_start) - 1)::timestamp, interval '1 day') g) s
  where extract(isodow from d)::smallint = any(p_weekdays)
    and not ((extract(month from d) = 12 and extract(day from d) >= 21) or (extract(month from d) = 1 and extract(day from d) = 1))
    and not (d between easter_sunday(extract(year from d)::int) - 3 and easter_sunday(extract(year from d)::int))
$$;

-- The classes of a batch's plan now: active lessons with a Class No., grouped by term and Class No.,
-- and whether the class has completed all of them. Used only inside set_lesson_tracker.
create or replace function lesson_tracker_plan(p_batch uuid)
returns table (term smallint, class_no smallint, lesson_ids uuid[], done boolean)
language sql stable set search_path = public as $$
  select l.term, l.class_no, array_agg(l.id order by l.position), bool_and(coalesce(bl.status = 'complete', false))
  from batches b
  join lessons l on l.subject_id = b.subject_id and l.year_group = b.year_group and l.active and l.class_no is not null
  left join batch_lessons bl on bl.batch_id = b.id and bl.lesson_id = l.id
  where b.id = p_batch
  group by l.term, l.class_no
$$;

-- 5. Set (or reset) a batch's tracker.
-- p_classes = [{ term, class_no, state: planned | unplaced | done_before, planned_on: 'YYYY-MM-DD' | null }]
-- One entry for every class of the plan. Refused unless the classes match the plan exactly and the dates are
-- exactly the teaching days in class order (Term 1 first, then by Class No.), so nothing can be skipped,
-- repeated, put on a holiday or on or after 21 July, even by calling this directly.
create or replace function set_lesson_tracker(p_batch uuid, p_start date, p_weekdays smallint[], p_scope text, p_classes jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  b record;
  days smallint[];
  n_days int;
  n_to_plan int;
  n_fit int;
  bad record;
  result jsonb;
begin
  if not is_admin() then raise exception 'Only an admin can set the Lesson Tracker.'; end if;
  select id, subject_id, year_group, closed_on into b from batches where id = p_batch for update;
  if not found then raise exception 'Batch not found.'; end if;
  if b.closed_on is not null then raise exception 'This batch is closed, so its Lesson Tracker can''t be changed.'; end if;
  if p_start is null then raise exception 'Choose a start date.'; end if;
  if p_scope is null or p_scope not in ('whole_year', 'remaining') then raise exception 'Choose how to plan the year.'; end if;
  select array_agg(distinct w order by w) into days from unnest(p_weekdays) w where w is not null;
  if days is null or exists (select 1 from unnest(days) w where w not between 1 and 7) then
    raise exception 'Tick at least one teaching day.';
  end if;
  -- Classes happen at the batch's weekly class times, so a batch needs them, and only their days can be ticked.
  if not exists (select 1 from batch_slots where batch_id = p_batch) then
    raise exception 'Add the batch''s weekly class times first: the Lesson Tracker plans the classes on those days.';
  end if;
  if exists (select 1 from unnest(days) w where w not in (select weekday from batch_slots where batch_id = p_batch)) then
    raise exception 'Teaching days must be days the batch has a weekly class time.';
  end if;
  if jsonb_typeof(p_classes) is distinct from 'array' then raise exception 'No classes were sent.'; end if;
  if not exists (select 1 from lesson_tracker_plan(p_batch)) then
    raise exception 'This batch''s lesson plan has no Class No. yet. Import a lesson plan with a Class No. column first.';
  end if;

  -- Each class once, and exactly the classes of the plan.
  if exists (select 1 from jsonb_to_recordset(p_classes) x(term smallint, class_no smallint)
             group by x.term, x.class_no having count(*) > 1) then
    raise exception 'A class is listed twice.';
  end if;
  if exists (
    select 1 from lesson_tracker_plan(p_batch) p
    full join jsonb_to_recordset(p_classes) x(term smallint, class_no smallint) on x.term = p.term and x.class_no = p.class_no
    where p.term is null or x.term is null
  ) then
    raise exception 'The lesson plan changed while the tracker was being set. Reload the page and try again.';
  end if;

  -- States: a date only for planned classes; "done before" only when planning the remaining classes, and then
  -- for exactly the classes whose lessons are all completed.
  if exists (select 1 from jsonb_to_recordset(p_classes) x(state text, planned_on date)
             where x.state is null or x.state not in ('planned', 'unplaced', 'done_before')
                or (x.state = 'planned') <> (x.planned_on is not null)) then
    raise exception 'Each class needs a date, or none if it doesn''t fit or is already done.';
  end if;
  if exists (
    select 1 from lesson_tracker_plan(p_batch) p
    join jsonb_to_recordset(p_classes) x(term smallint, class_no smallint, state text) on x.term = p.term and x.class_no = p.class_no
    where (x.state = 'done_before') <> (p_scope = 'remaining' and p.done)
  ) then
    raise exception 'Only classes already completed can be left out, and only when planning the classes not yet done.';
  end if;

  -- Dates: the k-th class to plan gets the k-th teaching day; those beyond the last teaching day get none.
  select count(*) into n_days from lesson_tracker_days(p_start, days);
  select count(*) into n_to_plan from jsonb_to_recordset(p_classes) x(state text) where x.state <> 'done_before';
  n_fit := least(n_days, n_to_plan);
  select x.term, x.class_no, x.state, x.planned_on, x.k, d.n into bad
  from (
    select x.*, row_number() over (order by x.term, x.class_no) as k
    from jsonb_to_recordset(p_classes) x(term smallint, class_no smallint, state text, planned_on date)
    where x.state <> 'done_before'
  ) x
  left join lesson_tracker_days(p_start, days) d on d.day = x.planned_on
  where (x.k <= n_fit) <> (x.state = 'planned') or (x.state = 'planned' and d.n is distinct from x.k)
  order by x.k
  limit 1;
  if found then
    if bad.state = 'planned' and bad.n is null then
      raise exception 'Term % Class % can''t be on %: it is not a teaching day (a holiday, another weekday, before the start date or from 21 July).',
        bad.term, bad.class_no, to_char(bad.planned_on, 'DD-Mon-YYYY');
    elsif bad.state = 'planned' then
      raise exception 'Term % Class % is on the wrong date: classes must take the teaching days in order, with nothing skipped or repeated.',
        bad.term, bad.class_no;
    else
      raise exception 'Term % Class % has no date, but there is still a teaching day for it.', bad.term, bad.class_no;
    end if;
  end if;

  -- All good: replace the tracker in one go.
  delete from batch_trackers where batch_id = p_batch;
  insert into batch_trackers (batch_id, start_on, weekdays, scope, set_by) values (p_batch, p_start, days, p_scope, auth.uid());
  insert into batch_class_dates (batch_id, term, class_no, state, planned_on, lesson_ids)
  select p_batch, x.term, x.class_no, x.state, x.planned_on, p.lesson_ids
  from jsonb_to_recordset(p_classes) x(term smallint, class_no smallint, state text, planned_on date)
  join lesson_tracker_plan(p_batch) p on p.term = x.term and p.class_no = x.class_no;

  select jsonb_build_object(
    'planned', count(*) filter (where state = 'planned'),
    'unplaced', count(*) filter (where state = 'unplaced'),
    'done_before', count(*) filter (where state = 'done_before'),
    'first', min(planned_on), 'last', max(planned_on))
  into result from batch_class_dates where batch_id = p_batch;
  return result;
end $$;

create or replace function clear_lesson_tracker(p_batch uuid) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'Only an admin can remove the Lesson Tracker.'; end if;
  delete from batch_trackers where batch_id = p_batch;
  return found;
end $$;

revoke execute on function easter_sunday(int), lesson_tracker_cutoff(date), lesson_tracker_days(date, smallint[]),
  lesson_tracker_plan(uuid), set_lesson_tracker(uuid, date, smallint[], text, jsonb), clear_lesson_tracker(uuid) from public, anon;
revoke execute on function lesson_tracker_plan(uuid) from authenticated;
grant execute on function easter_sunday(int), lesson_tracker_cutoff(date), lesson_tracker_days(date, smallint[]),
  set_lesson_tracker(uuid, date, smallint[], text, jsonb), clear_lesson_tracker(uuid) to authenticated;

-- 6. Import (or re-import) one year's plan, now with Class No. Same as 20261024000001_lesson_planner.sql, plus:
--    class_no is saved (empty = none), and lessons of that subject and year that are no longer in the spreadsheet
--    become inactive instead of staying in the plan. Nothing is deleted, so their progress and homework stay.
-- p_lessons = [{ term, module, code, name, position, class_no?, homework: [code1, code2, code3] }]
create or replace function import_lessons(p_subject text, p_year smallint, p_lessons jsonb) returns jsonb
language plpgsql security invoker set search_path = public as $$
declare
  l jsonb;
  lid uuid;
  i int;
  hw text;
  added int := 0;
  updated int := 0;
  sheets int := 0;
  removed int := 0;
  codes text[] := '{}';
begin
  if not is_admin() then raise exception 'Not allowed'; end if;
  for l in select * from jsonb_array_elements(p_lessons) loop
    if exists (select 1 from lessons where code = l->>'code') then updated := updated + 1; else added := added + 1; end if;
    codes := codes || (l->>'code');
    insert into lessons (subject_id, year_group, term, module, code, name, position, class_no, active)
    values (p_subject, p_year, (l->>'term')::smallint, l->>'module', l->>'code', l->>'name', (l->>'position')::smallint,
            nullif(l->>'class_no', '')::smallint, true)
    on conflict (code) do update
      set subject_id = excluded.subject_id, year_group = excluded.year_group, term = excluded.term,
          module = excluded.module, name = excluded.name, position = excluded.position,
          class_no = excluded.class_no, active = true
    returning id into lid;

    for i in 1..3 loop
      hw := nullif(trim(l->'homework'->>(i - 1)), '');
      continue when hw is null;
      sheets := sheets + 1;
      insert into lesson_homework (lesson_id, slot, code) values (lid, i, hw)
      on conflict (lesson_id, slot) do update
        set code = excluded.code,
            drive_file_id = case when lesson_homework.code = excluded.code then lesson_homework.drive_file_id end,
            url = case when lesson_homework.code = excluded.code then lesson_homework.url end,
            file_name = case when lesson_homework.code = excluded.code then lesson_homework.file_name end,
            uploaded_at = case when lesson_homework.code = excluded.code then lesson_homework.uploaded_at end;
    end loop;
  end loop;

  update lessons set active = false
  where subject_id = p_subject and year_group = p_year and active and not (code = any(codes));
  get diagnostics removed = row_count;
  return jsonb_build_object('added', added, 'updated', updated, 'sheets', sheets, 'removed', removed);
end $$;
grant execute on function import_lessons(text, smallint, jsonb) to authenticated;

-- 7. The student's Lesson Plan tab (/me/lesson-plan): for each class the signed-in student is in now (current
--    enrolment), the lesson plan, the class's progress and the tracker's dates. Only that student's own classes:
--    staff and teachers get an empty list. Lesson ids only; no homework codes, Drive files or other students.
--    The page works out Planned date and On time / Late with the same code as the staff pages (tracker.ts).
create or replace function my_lesson_plan() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'batch_id', b.id,
           'subject', sj.name,
           'year_group', b.year_group,
           'tracker', exists (select 1 from batch_trackers t where t.batch_id = b.id),
           'lessons', (select coalesce(jsonb_agg(jsonb_build_object(
                          'id', l.id, 'term', l.term, 'module', l.module, 'code', l.code, 'name', l.name,
                          'class_no', l.class_no, 'active', l.active) order by l.term, l.position), '[]'::jsonb)
                       from lessons l where l.subject_id = b.subject_id and l.year_group = b.year_group),
           'progress', (select coalesce(jsonb_agg(jsonb_build_object(
                           'lesson_id', p.lesson_id, 'status', p.status, 'completed_on', p.completed_on)), '[]'::jsonb)
                        from batch_lessons p where p.batch_id = b.id),
           'classes', (select coalesce(jsonb_agg(jsonb_build_object(
                          'term', d.term, 'class_no', d.class_no, 'state', d.state, 'planned_on', d.planned_on,
                          'lesson_ids', d.lesson_ids)), '[]'::jsonb)
                       from batch_class_dates d where d.batch_id = b.id)
         ) order by sj.sort, sj.name), '[]'::jsonb)
  from enrolments e
  join batches b on b.id = e.batch_id
  join subjects sj on sj.id = b.subject_id
  where e.student_id = current_student_id() and e.ended_on is null
$$;
revoke execute on function my_lesson_plan() from public, anon;
grant execute on function my_lesson_plan() to authenticated;
