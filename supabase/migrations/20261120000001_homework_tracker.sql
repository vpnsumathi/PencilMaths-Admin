-- Homework Tracker (guide 26): one page where staff pick Year, Batch and Student and see every homework, its
-- status, dates, mark and files, and the homework still to come from the Lesson Tracker.
--
-- Read only. No new tables: it reads homework_sheets, homework_results, homework_markups, file_links, enrolments,
-- lessons, lesson_homework, batch_lessons and batch_class_dates.
--
--   homework_state(...)                 the status shown: assigned / overdue / submitted / corrected / excused
--   homework_tracker_upcoming(batch)    Lesson library homework the batch hasn't been given yet, with the
--                                       Lesson Tracker date it is expected on
--   homework_school_year(date)          the school year a date is in (1 September to 31 August; 2026 = 2026-27)
--   homework_tracker_student(student, batch, year)   the Student view (batch empty = all their classes)
--   homework_tracker_batch(batch, term, year)        the Batch view: students x homework of one term (0 = homework
--                                              not from the Lesson library), and each student's totals for the year
--
-- Every function is security invoker: the signed-in person's own rules decide what they read (staff: every batch;
-- a teacher: only their own). Each returns one small JSON answer, so the page never meets the 1000-row limit, and
-- each view is one school year, so the answer stays small however many years of homework there are (guide 27).
--
-- Run after 20261119000002_meet_check_in.sql. Staging first; Production at go-live. Safe to run twice.

-- 1. Indexes. Past classes of a student (guide 19, P9), and every member of a batch, past ones too
--    (enrolments_batch_idx only covers current members).
create index if not exists enrolments_student_idx on enrolments (student_id);
create index if not exists enrolments_batch_all_idx on enrolments (batch_id, started_on) where batch_id is not null;

-- 2. The rules, in one place.
-- What a student's homework shows as. Overdue = Assigned and the due date has passed; no due date = never overdue
-- (the same rule as the dashboard).
create or replace function homework_state(p_status homework_status, p_due date, p_today date) returns text
language sql immutable as $$
  select case p_status
    when 'pending' then case when p_due < p_today then 'overdue' else 'assigned' end
    when 'received' then 'submitted'
    when 'marked' then 'corrected'
    else 'excused'
  end
$$;

-- The day the work came in: the upload date, or for paper homework corrected without an upload, the correction date
-- (the same rule as the dashboard's hand-in rate).
create or replace function homework_in_on(p_status homework_status, p_received date, p_marked date) returns date
language sql immutable as $$
  select coalesce(p_received, case when p_status = 'marked' then p_marked end)
$$;

-- 3. Upcoming: the batch's Lesson library homework not given yet. One row per Hw of an active lesson of the
-- batch's plan (same subject and year), with no homework_sheets row for this batch yet.
--   kind 'upcoming'  the lesson isn't completed; expected on its Lesson Tracker date (null: no tracker, or no Class No.)
--   kind 'not_sent'  the lesson is completed but this Hw was never sent to the class
--   behind           planned date has passed and the lesson isn't completed
--   no_worksheet     no worksheet uploaded in the Lesson library yet
create or replace function homework_tracker_upcoming(p_batch uuid) returns jsonb
language sql stable security invoker set search_path = public as $$
  with today as (select (now() at time zone 'Europe/London')::date as d)
  select coalesce(jsonb_agg(jsonb_build_object(
           'lesson_homework_id', lh.id, 'code', lh.code, 'slot', lh.slot,
           'lesson_code', l.code, 'lesson', l.name, 'module', l.module, 'term', l.term, 'class_no', l.class_no,
           'planned_on', cd.planned_on,
           'kind', case when bl.status = 'complete' then 'not_sent' else 'upcoming' end,
           'completed_on', bl.completed_on,
           'behind', coalesce(coalesce(bl.status, 'not_started') <> 'complete' and cd.planned_on < (select d from today), false),
           'no_worksheet', lh.drive_file_id is null)
         order by (bl.status = 'complete') desc, cd.planned_on nulls last, l.term, l.position, lh.slot), '[]'::jsonb)
  from batches b
  join lessons l on l.subject_id = b.subject_id and l.year_group = b.year_group and l.active
  join lesson_homework lh on lh.lesson_id = l.id
  left join batch_lessons bl on bl.batch_id = b.id and bl.lesson_id = l.id
  left join batch_class_dates cd on cd.batch_id = b.id and cd.term = l.term and cd.class_no = l.class_no and cd.state = 'planned'
  where b.id = p_batch
    and not exists (select 1 from homework_sheets s where s.batch_id = b.id and s.lesson_homework_id = lh.id)
$$;

-- 4. School years (1 September to 31 August, as the Lesson Tracker's year). Both views show one school year at a
--    time, so what they read and send stays the size of one year however many years a batch or student has
--    (guide 27). 2026 = 2026-27.
create or replace function homework_school_year(p_on date) returns smallint
language sql immutable as $$
  select (extract(year from p_on)::int - case when extract(month from p_on) < 9 then 1 else 0 end)::smallint
$$;

-- An earlier version of this script had no school year parameter: remove it so there is one function of each name.
drop function if exists homework_tracker_student(uuid, uuid);
drop function if exists homework_tracker_batch(uuid, smallint);

-- 5. The Student view.
-- p_batch = one batch, or null for every batch the student has been in.
-- p_year  = the school year shown (2026 = 2026-27); null = this school year while they are in a class, otherwise
--           their latest year with homework; 0 = every year (for an export or the tests, never the page).
-- Returns { today, year, years: [{ year, homework, action }], classes: [...], rows: [...], before_joining,
--           totals: {...}, upcoming: { <batch id>: [...] } }. Upcoming only for this school year.
-- A row is a homework of one of those batches that the student was given (has a result row), or should have been
-- ("not_given": set while they were in the batch, but no result row). Homework set before they joined or after
-- they left is only counted (before_joining).
create or replace function homework_tracker_student(p_student uuid, p_batch uuid default null, p_year smallint default null) returns jsonb
language sql stable security invoker set search_path = public as $$
  with today as (select (now() at time zone 'Europe/London')::date as d, homework_school_year((now() at time zone 'Europe/London')::date) as y),
  -- The student's classes: from their enrolments (first start, last end; still in it = no end) and from any
  -- homework they were given in a batch with no enrolment left.
  enrolled as (
    select e.batch_id, min(e.started_on) as from_on,
           case when bool_or(e.ended_on is null) then null else max(e.ended_on) end as to_on
    from enrolments e
    where e.student_id = p_student and e.batch_id is not null and (p_batch is null or e.batch_id = p_batch)
    group by e.batch_id
  ),
  classes as (
    select coalesce(en.batch_id, x.batch_id) as batch_id, en.from_on, en.to_on, en.batch_id is not null as enrolled
    from enrolled en
    full join (
      -- One batch: is there homework of it for them? All classes: each of their results looks up its homework by id.
      -- (A plain join here read every homework of every batch, as one plan has to suit both cases.)
      select p_batch as batch_id where p_batch is not null and exists (
        select 1 from homework_sheets h join homework_results r on r.sheet_id = h.id and r.student_id = p_student
        where h.batch_id = p_batch)
      union all
      select distinct batch_id from (
        select (select h.batch_id from homework_sheets h where h.id = r.sheet_id) as batch_id
        from homework_results r where p_batch is null and r.student_id = p_student
      ) y
    ) x on x.batch_id = en.batch_id
  ),
  -- Every homework of those classes, every year, with the student's result.
  sheets as (
    select h.id, h.batch_id, h.title, h.set_on, h.due_on, h.max_mark, h.created_at, h.lesson_homework_id,
           homework_school_year(h.set_on) as school_year, r.status, r.mark, r.received_on, r.marked_on,
           r.sheet_id is not null as given,
           r.sheet_id is not null or (c.enrolled and h.set_on >= c.from_on and (c.to_on is null or h.set_on <= c.to_on)) as counted
    from classes c
    -- One class at a time through the batch index ("offset 0" keeps Postgres from reading every homework instead).
    cross join lateral (select * from homework_sheets h where h.batch_id = c.batch_id offset 0) h
    left join homework_results r on r.sheet_id = h.id and r.student_id = p_student
  ),
  years as (
    select school_year, count(*) as homework,
           count(*) filter (where not given or status = 'received' or (status = 'pending' and due_on < (select d from today))) as action
    from sheets where counted group by school_year
  ),
  chosen as (
    select coalesce(p_year,
                    case when exists (select 1 from classes where enrolled and to_on is null) then (select y from today) end,
                    (select max(school_year) from years),
                    (select y from today)) as y
  ),
  -- The chosen year's homework, in full.
  rows as (
    select s.*,
           case when s.given then homework_state(s.status, s.due_on, (select d from today)) else 'not_given' end as state,
           homework_in_on(s.status, s.received_on, s.marked_on) as in_on
    from sheets s
    where s.counted and ((select y from chosen) = 0 or s.school_year = (select y from chosen))
  ),
  -- Files: the worksheets of those homework, and the student's own files (submitted and corrected).
  sheet_files as (
    select f.owner_id, jsonb_agg(jsonb_build_object('id', f.id, 'label', f.label) order by f.created_at) as files
    from file_links f
    where f.owner_type = 'homework_sheet' and f.owner_id in (select id from rows)
    group by f.owner_id
  ),
  own_files as (
    select f.owner_id,
           jsonb_agg(jsonb_build_object('id', f.id, 'label', f.label) order by f.created_at) filter (where f.owner_type = 'homework_submission') as handed,
           jsonb_agg(jsonb_build_object('id', f.id, 'label', f.label) order by f.created_at) filter (where f.owner_type = 'homework_correction') as corrected
    from file_links f
    where f.student_id = p_student and f.owner_type in ('homework_submission', 'homework_correction')
      and f.owner_id in (select id from rows)
    group by f.owner_id
  )
  select jsonb_build_object(
    'today', (select d from today),
    'year', (select y from chosen),
    'years', (select coalesce(jsonb_agg(jsonb_build_object('year', school_year, 'homework', homework, 'action', action)
                                        order by school_year desc), '[]'::jsonb) from years),
    'classes', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'batch_id', b.id, 'code', b.code, 'name', b.name, 'subject', sub.name, 'year_group', b.year_group,
               'teacher', t.first_name || ' ' || t.last_name, 'closed_on', b.closed_on,
               'from_on', c.from_on, 'to_on', c.to_on, 'current', c.enrolled and c.to_on is null)
             order by (c.enrolled and c.to_on is null) desc, c.from_on desc nulls last, b.code), '[]'::jsonb)
      from classes c join batches b on b.id = c.batch_id join subjects sub on sub.id = b.subject_id
      left join teachers t on t.id = b.teacher_id),
    'rows', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'sheet_id', r.id, 'batch_id', r.batch_id, 'title', r.title, 'set_on', r.set_on, 'due_on', r.due_on,
               'max_mark', r.max_mark, 'state', r.state, 'mark', r.mark, 'received_on', r.received_on,
               'marked_on', r.marked_on, 'in_on', r.in_on,
               'lesson_code', l.code, 'term', l.term, 'slot', lh.slot, 'hw_code', lh.code,
               'draft', m.draft_file_id is not null,
               'sheets', coalesce(sf.files, '[]'::jsonb), 'handed', coalesce(o.handed, '[]'::jsonb),
               'corrected', coalesce(o.corrected, '[]'::jsonb))
             order by r.set_on desc, r.created_at desc), '[]'::jsonb)
      from rows r
      left join lesson_homework lh on lh.id = r.lesson_homework_id
      left join lessons l on l.id = lh.lesson_id
      left join homework_markups m on m.sheet_id = r.id and m.student_id = p_student
      left join sheet_files sf on sf.owner_id = r.id
      left join own_files o on o.owner_id = r.id),
    'before_joining', (select count(*) from sheets s where not s.counted and ((select y from chosen) = 0 or s.school_year = (select y from chosen))),
    'totals', (
      select jsonb_build_object(
        'assigned', count(*) filter (where state = 'assigned'),
        'overdue', count(*) filter (where state = 'overdue'),
        'submitted', count(*) filter (where state = 'submitted'),
        'corrected', count(*) filter (where state = 'corrected'),
        'excused', count(*) filter (where state = 'excused'),
        'not_given', count(*) filter (where state = 'not_given'),
        -- Completed: Submitted + Corrected out of the homework that is done or past its due date (Excused left out).
        'due', count(*) filter (where state in ('submitted', 'corrected', 'overdue')),
        'done', count(*) filter (where state in ('submitted', 'corrected')),
        -- On time: work in on or before the due date, out of the work in that had a due date.
        'timed', count(*) filter (where in_on is not null and due_on is not null),
        'on_time', count(*) filter (where in_on is not null and due_on is not null and in_on <= due_on),
        'mark_pct', round(avg(100 * mark / max_mark) filter (where state = 'corrected' and mark is not null and max_mark is not null)),
        'correction_days', round(avg(marked_on - received_on) filter (where state = 'corrected' and received_on is not null and marked_on is not null), 1))
      from rows),
    'upcoming', (
      select coalesce(jsonb_object_agg(c.batch_id, homework_tracker_upcoming(c.batch_id)), '{}'::jsonb)
      from classes c where c.enrolled and c.to_on is null and (select y from chosen) in (0, (select y from today)))
  )
$$;

-- 6. The Batch view.
-- p_term = 1, 2 or 3 for that term's Lesson library homework, 0 for homework not from the Lesson library;
--          null = the term of the newest homework.
-- p_year = the school year shown (2026 = 2026-27); null = this school year while the batch is open, otherwise the
--          year of its newest homework; 0 = every year (for an export or the tests, never the page).
-- Returns { today, year, years: [{ year, sheets }], terms: [{ term, sheets }], students: [...with totals for the
--           school year], sheets: [...of p_term], cells: [[sheet index, student index, state, mark, in_on, marked_on,
--           draft], ...], tiles, upcoming }. Upcoming only for this school year.
-- Cells are compact arrays so a term of about 100 homework x 12 students stays small.
-- state is one of assigned / overdue / submitted / corrected / excused, or not_given (set while they were in the
-- batch, no result row). A student who joined after a homework was set has no cell for it.
create or replace function homework_tracker_batch(p_batch uuid, p_term smallint default null, p_year smallint default null) returns jsonb
language sql stable security invoker set search_path = public as $$
  with today as (select (now() at time zone 'Europe/London')::date as d, homework_school_year((now() at time zone 'Europe/London')::date) as y),
  years as (
    select homework_school_year(h.set_on) as school_year, count(*) as n
    from homework_sheets h where h.batch_id = p_batch group by 1
  ),
  chosen_year as (
    select coalesce(p_year,
                    case when exists (select 1 from batches b where b.id = p_batch and b.closed_on is null) then (select y from today) end,
                    (select max(school_year) from years),
                    (select y from today)) as y
  ),
  -- The school year's first day and the next one's (every year: no limits).
  span as (
    select case when y = 0 then '-infinity'::date else make_date(y, 9, 1) end as from_d,
           case when y = 0 then 'infinity'::date else make_date(y + 1, 9, 1) end as to_d,
           y = 0 or y = (select y from today) as live
    from chosen_year
  ),
  members as (
    select e.student_id, min(e.started_on) as from_on,
           case when bool_or(e.ended_on is null) then null else max(e.ended_on) end as to_on
    from enrolments e where e.batch_id = p_batch group by e.student_id
    having min(e.started_on) < (select to_d from span)
       and (bool_or(e.ended_on is null) or max(e.ended_on) >= (select from_d from span))
  ),
  all_sheets as (
    select h.id, h.title, h.set_on, h.due_on, h.max_mark, h.created_at, coalesce(l.term, 0)::smallint as term,
           l.code as lesson_code, lh.slot, lh.code as hw_code
    from homework_sheets h
    left join lesson_homework lh on lh.id = h.lesson_homework_id
    left join lessons l on l.id = lh.lesson_id
    where h.batch_id = p_batch and h.set_on >= (select from_d from span) and h.set_on < (select to_d from span)
  ),
  -- The year's results, read through the batch's homework (index on batch and date, then the results' primary key).
  res as (
    select r.* from homework_sheets h join homework_results r on r.sheet_id = h.id
    where h.batch_id = p_batch and h.set_on >= (select from_d from span) and h.set_on < (select to_d from span)
  ),
  -- Students: everyone in the batch during the year, and anyone given its homework without an enrolment left.
  people as (
    select coalesce(m.student_id, x.student_id) as student_id, m.from_on, m.to_on, m.student_id is not null as enrolled
    from members m
    full join (select distinct student_id from res) x on x.student_id = m.student_id
  ),
  states as (
    select s.id as sheet_id, s.term, s.set_on, s.due_on, s.max_mark, p.student_id, r.mark, r.received_on, r.marked_on,
           case when r.sheet_id is not null then homework_state(r.status, s.due_on, (select d from today)) else 'not_given' end as state,
           homework_in_on(r.status, r.received_on, r.marked_on) as in_on
    from all_sheets s
    cross join people p
    left join res r on r.sheet_id = s.id and r.student_id = p.student_id
    where r.sheet_id is not null
       or (p.enrolled and s.set_on >= p.from_on and (p.to_on is null or s.set_on <= p.to_on))
  ),
  student_list as (
    select p.student_id, st.code, st.first_name, st.last_name, p.from_on, p.to_on,
           (p.enrolled and p.to_on is null) as current,
           row_number() over (order by (p.enrolled and p.to_on is null) desc, st.first_name, st.last_name) - 1 as idx
    from people p join students st on st.id = p.student_id
  ),
  term_sheets as (
    select s.*, row_number() over (order by s.set_on desc, s.created_at desc) - 1 as idx
    from all_sheets s where p_term is null or s.term = p_term
  ),
  -- The term shown when none is chosen: the term of the newest homework.
  chosen as (select coalesce(p_term, (select term from all_sheets order by set_on desc, created_at desc limit 1)) as term)
  select jsonb_build_object(
    'today', (select d from today),
    'year', (select y from chosen_year),
    'years', (select coalesce(jsonb_agg(jsonb_build_object('year', school_year, 'sheets', n) order by school_year desc), '[]'::jsonb) from years),
    'batch', (
      select jsonb_build_object('id', b.id, 'code', b.code, 'name', b.name, 'subject', sub.name, 'year_group', b.year_group,
                                'teacher', t.first_name || ' ' || t.last_name, 'closed_on', b.closed_on,
                                'tracker', exists (select 1 from batch_trackers bt where bt.batch_id = b.id))
      from batches b join subjects sub on sub.id = b.subject_id left join teachers t on t.id = b.teacher_id
      where b.id = p_batch),
    'term', (select term from chosen),
    'terms', (
      select coalesce(jsonb_agg(jsonb_build_object('term', term, 'sheets', n) order by term = 0, term), '[]'::jsonb)
      from (select term, count(*) as n from all_sheets group by term) t),
    'students', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'id', sl.student_id, 'code', sl.code, 'first_name', sl.first_name, 'last_name', sl.last_name,
               'from_on', sl.from_on, 'to_on', sl.to_on, 'current', sl.current,
               'totals', (
                 select jsonb_build_object(
                   'assigned', count(*) filter (where state = 'assigned'),
                   'overdue', count(*) filter (where state = 'overdue'),
                   'submitted', count(*) filter (where state = 'submitted'),
                   'corrected', count(*) filter (where state = 'corrected'),
                   'excused', count(*) filter (where state = 'excused'),
                   'not_given', count(*) filter (where state = 'not_given'),
                   'due', count(*) filter (where state in ('submitted', 'corrected', 'overdue')),
                   'done', count(*) filter (where state in ('submitted', 'corrected')),
                   'timed', count(*) filter (where in_on is not null and due_on is not null),
                   'on_time', count(*) filter (where in_on is not null and due_on is not null and in_on <= due_on),
                   'mark_pct', round(avg(100 * mark / max_mark) filter (where state = 'corrected' and mark is not null and max_mark is not null)))
                 from states x where x.student_id = sl.student_id))
             order by sl.idx), '[]'::jsonb)
      from student_list sl),
    'sheets', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'id', s.id, 'title', s.title, 'set_on', s.set_on, 'due_on', s.due_on, 'max_mark', s.max_mark,
               'lesson_code', s.lesson_code, 'slot', s.slot, 'hw_code', s.hw_code)
             order by s.idx), '[]'::jsonb)
      from term_sheets s where s.term = (select term from chosen)),
    'cells', (
      select coalesce(jsonb_agg(jsonb_build_array(s.idx2, sl.idx, x.state, x.mark, x.in_on, x.marked_on, m.draft_file_id is not null)), '[]'::jsonb)
      from (select *, row_number() over (order by idx) - 1 as idx2 from term_sheets where term = (select term from chosen)) s
      join states x on x.sheet_id = s.id
      join student_list sl on sl.student_id = x.student_id
      left join homework_markups m on m.sheet_id = x.sheet_id and m.student_id = x.student_id),
    -- Tiles: this school year, the students in the batch now; an earlier year, everyone who was in it then.
    'tiles', (
      select jsonb_build_object(
        'assigned', count(*) filter (where x.state = 'assigned'),
        'overdue', count(*) filter (where x.state = 'overdue'),
        'submitted', count(*) filter (where x.state = 'submitted'),
        'corrected', count(*) filter (where x.state = 'corrected'),
        'not_given', count(*) filter (where x.state = 'not_given'),
        'oldest_submitted', min(x.received_on) filter (where x.state = 'submitted'))
      from states x join student_list sl on sl.student_id = x.student_id and (sl.current or not (select live from span))),
    'upcoming', case when (select live from span) then homework_tracker_upcoming(p_batch) else '[]'::jsonb end
  )
$$;

-- The answers are small, but the planner can't know that before it runs, and Postgres's JIT compiler then spends
-- seconds preparing a query that takes milliseconds (guide 18, D5). These functions never need it.
alter function homework_tracker_student(uuid, uuid, smallint) set jit = off;
alter function homework_tracker_batch(uuid, smallint, smallint) set jit = off;
alter function homework_tracker_upcoming(uuid) set jit = off;

revoke execute on function homework_tracker_upcoming(uuid), homework_tracker_student(uuid, uuid, smallint),
  homework_tracker_batch(uuid, smallint, smallint) from public, anon;
grant execute on function homework_tracker_upcoming(uuid), homework_tracker_student(uuid, uuid, smallint),
  homework_tracker_batch(uuid, smallint, smallint) to authenticated;

analyze enrolments;
