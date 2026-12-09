-- The Dashboard (guide 28): two small ready-made answers, so the landing page never fetches rows.
--
--   dashboard_today()     today's classes (weekly and extra) with what the saved Meet check-in records say about each,
--                         and the finished classes today with no Attendance. For the Today band.
--   dashboard_summary()   the week tiles with their 6-week trends, the Needs you groups (counts plus the first 3 of
--                         each) and At a glance. For the rest of the page.
--
-- Read only. No new tables and no new indexes: every part is bounded by a fixed date window (today, 7 days, 6 weeks
-- or this school year), and the indexes it needs already exist (guide 18; checked with explain analyze, guide 28).
-- Nothing here asks Google: Live now shows only what the Meet check-in has already saved (guide 21, section 15).
--
-- Who sees what: staff see everything; a teacher sees only their own batches and extra classes, and no enquiries,
-- batch places, parents' phone numbers or other teachers. Both functions are security definer because a teacher
-- can't read extra classes directly, and the other report functions they reuse (attendance_missing, attendance_rows,
-- meet_attention, extra_class_attention) are security definer already. Each one checks is_staff() and
-- current_teacher_id() itself, the same way as meet_attention, and never takes a teacher from the browser.
--
-- The rules, so the numbers match the other pages:
--   Attendance %        (present + late) / recorded marks (attendance_rows, as on the Attendance page), with the
--                       number of marks. Coverage: expected classes that have finished, and how many have Attendance.
--   Homework on time    work due from Monday up to today (not Excused) that came in on or before its due date
--                       (homework_in_on, as in the Homework Tracker).
--   Overdue             Assigned, due date passed, set this school year, in an open batch the student is still in.
--   Falling behind      2 or more overdue.
--   To mark             Submitted, not Corrected, student not left, and not saved with Save & close (that is
--                       "Corrected, not sent").
--   Absence streak      3 or more absences in a row in a batch, from recorded marks in the last 6 weeks. A class with
--                       no Attendance is unknown: it neither counts as an absence nor ends a streak.
--   Teacher late        late, not seen or absent in 2 or more classes in the last 7 days (teacher_class_attendance).
--   Lesson Tracker behind   classes whose planned date has passed and whose lessons aren't all completed.
--   Enquiry waiting     open enquiry with no stage change for 7 days or more.
--   Trends              complete Monday to Sunday weeks; this week is shown on its own as "so far".
--
-- Run after 20261120000001_homework_tracker.sql (it needs the Attendance, Meet check-in, Lesson Tracker and
-- Homework Tracker scripts). Staging first; Production at go-live. Safe to run twice. Undo: drop the two functions.

-- ---------- Today ----------
create or replace function dashboard_today() returns jsonb
language plpgsql stable security definer set search_path = public set jit = off as $$
declare
  staff_view boolean := is_staff();
  me uuid := current_teacher_id();
  d date := (now() at time zone 'Europe/London')::date;
  result jsonb;
begin
  if not staff_view and me is null then raise exception 'Not allowed'; end if;
  with weekly as (
    select b.id, b.code, b.name, sub.name as subject, b.teacher_id, s.start_time,
           t.first_name || ' ' || t.last_name as teacher
    from batch_slots s
    join batches b on b.id = s.batch_id
    join subjects sub on sub.id = b.subject_id
    left join teachers t on t.id = b.teacher_id
    where s.weekday = extract(isodow from d) and b.closed_on is null and b.started_on <= d
      and (staff_view or b.teacher_id = me)
  ),
  weekly_rows as (
    select jsonb_build_object(
      'kind', 'batch', 'id', w.id, 'code', w.code, 'name', w.name, 'subject', w.subject, 'teacher', w.teacher,
      'start', to_char(w.start_time, 'HH24:MI'), 'end', null,
      'has_room', exists (select 1 from batch_meet_rooms r where r.batch_id = w.id),
      'expected', (select count(*) from enrolments e where e.batch_id = w.id and e.ended_on is null and e.started_on <= d),
      'checked_in', (select count(*) from class_sessions cs join attendance a on a.session_id = cs.id
                     where cs.batch_id = w.id and cs.class_date = d and a.status <> 'absent' and a.source <> 'auto'),
      'taken', exists (select 1 from class_sessions cs join attendance a on a.session_id = cs.id
                       where cs.batch_id = w.id and cs.class_date = d and a.source = 'staff'),
      'meet', (select jsonb_build_object('state', m.state, 'checked_at', m.checked_at, 'final', m.final,
                                         'unknown_guests', m.unknown_guests)
               from meet_checks m where m.batch_id = w.id and m.class_date = d),
      'teacher_meet', (select jsonb_build_object('first_join', r.first_join, 'last_leave', r.last_leave, 'status', r.status)
                       from teacher_class_attendance r where r.batch_id = w.id and r.class_date = d)
    ) as j, w.start_time as sort_time, w.code
    from weekly w
  ),
  extra_rows as (
    select jsonb_build_object(
      'kind', 'extra', 'id', c.id, 'code', c.code, 'name', null, 'subject', sub.name,
      'teacher', t.first_name || ' ' || t.last_name,
      'start', to_char(c.starts_at at time zone 'Europe/London', 'HH24:MI'),
      'end', to_char(c.ends_at at time zone 'Europe/London', 'HH24:MI'),
      'has_room', c.meet_space_name is not null,
      'expected', (select count(*) from extra_class_students es where es.extra_class_id = c.id),
      'checked_in', (select count(*) from extra_class_students es where es.extra_class_id = c.id and es.mark in ('present', 'late')),
      'taken', not exists (select 1 from extra_class_students es where es.extra_class_id = c.id and es.mark_source is distinct from 'staff'),
      'meet', (select jsonb_build_object('state', m.state, 'checked_at', m.checked_at, 'final', m.final,
                                         'unknown_guests', m.unknown_guests)
               from meet_checks m where m.extra_class_id = c.id),
      'teacher_meet', (select jsonb_build_object('first_join', r.first_join, 'last_leave', r.last_leave, 'status', r.status)
                       from teacher_class_attendance r where r.extra_class_id = c.id)
    ) as j, (c.starts_at at time zone 'Europe/London')::time as sort_time, c.code
    from extra_classes c
    join subjects sub on sub.id = c.subject_id
    left join teachers t on t.id = c.teacher_id
    -- starts_at is indexed: one UK day, whatever the clocks do.
    where c.starts_at >= (d::timestamp at time zone 'Europe/London')
      and c.starts_at < ((d + 1)::timestamp at time zone 'Europe/London')
      and c.cancelled_at is null and (staff_view or c.teacher_id = me)
  ),
  everything as (select * from weekly_rows union all select * from extra_rows)
  select jsonb_build_object(
    'role', case when staff_view then 'staff' else 'teacher' end,
    'date', d,
    'classes', coalesce((select jsonb_agg(x.j order by x.sort_time, x.code) from everything x), '[]'::jsonb),
    -- Finished weekly classes today with no Attendance (the Attendance page's rule, attendance_missing).
    'missing', coalesce((select jsonb_agg(jsonb_build_object('batch_id', m.batch_id, 'code', m.batch_code,
                                                             'start', to_char(m.start_time, 'HH24:MI'))
                                          order by m.start_time, m.batch_code)
                         from attendance_missing(d, d) m), '[]'::jsonb)
  ) into result;
  return result;
end $$;

-- ---------- Tiles, Needs you and At a glance ----------
create or replace function dashboard_summary() returns jsonb
language plpgsql stable security definer set search_path = public set jit = off as $$
declare
  staff_view boolean := is_staff();
  me uuid := current_teacher_id();
  now_uk timestamp := now() at time zone 'Europe/London';
  d date := (now() at time zone 'Europe/London')::date;
  ws date := date_trunc('week', (now() at time zone 'Europe/London')::date)::date;  -- this Monday
  sy smallint := homework_school_year((now() at time zone 'Europe/London')::date);
  sy_start date := make_date(homework_school_year((now() at time zone 'Europe/London')::date), 9, 1);
  late_after int := (select after_minutes from class_window());
  t_students jsonb; t_attendance jsonb; t_homework jsonb; t_enquiries jsonb;
  g_attendance jsonb; g_meet jsonb; g_teachers jsonb; g_streaks jsonb; g_lessons jsonb; g_extra jsonb;
  g_setup jsonb; g_enquiries jsonb; g_full jsonb; g_to_mark jsonb; g_not_sent jsonb; g_behind jsonb;
  glance jsonb;
begin
  if not staff_view and me is null then raise exception 'Not allowed'; end if;

  -- ===== Students =====
  -- Staff: every current student (not left). A teacher: students with a current enrolment in their batches.
  -- Trend: students on roll at the end of each of the last 6 complete weeks (Sundays). Always 6 numbers: the left join
  -- keeps every week when there are no students yet (an empty database, a new teacher), so the page never gets null.
  if staff_view then
    select jsonb_build_object(
      'current', count(*) filter (where s.status <> 'left'),
      'active', count(*) filter (where s.status = 'active'),
      'trial', count(*) filter (where s.status = 'trial'),
      'new_28', count(*) filter (where s.status <> 'left' and s.start_date > d - 28),
      'left_28', count(*) filter (where s.status = 'left' and s.left_on > d - 28),
      'trend', (select jsonb_agg(n order by k) from (
                  select k, count(*) filter (where s2.start_date <= ws - 1 - 7 * (5 - k)
                    and ((s2.left_on is null and s2.status <> 'left') or s2.left_on > ws - 1 - 7 * (5 - k))) as n
                  from generate_series(0, 5) k left join students s2 on true group by k) w))
    into t_students from students s;
  else
    with mine as (
      select e.student_id, min(e.started_on) as started_on, max(coalesce(e.ended_on, 'infinity'::date)) as ended_on
      from enrolments e join batches b on b.id = e.batch_id
      where b.teacher_id = me and b.closed_on is null group by e.student_id)
    select jsonb_build_object(
      'current', count(*) filter (where m.ended_on = 'infinity' and s.status <> 'left'),
      'active', count(*) filter (where m.ended_on = 'infinity' and s.status = 'active'),
      'trial', count(*) filter (where m.ended_on = 'infinity' and s.status = 'trial'),
      'new_28', count(*) filter (where m.ended_on = 'infinity' and s.status <> 'left' and m.started_on > d - 28),
      'left_28', count(*) filter (where m.ended_on < 'infinity' and m.ended_on > d - 28),
      'trend', (select jsonb_agg(n order by k) from (
                  select k, count(*) filter (where m2.started_on <= ws - 1 - 7 * (5 - k) and m2.ended_on > ws - 1 - 7 * (5 - k)) as n
                  from generate_series(0, 5) k left join mine m2 on true group by k) w))
    into t_students from mine m join students s on s.id = m.student_id;
  end if;

  -- ===== Attendance tile and absence streaks (one read of the recorded marks of the last 6 weeks + this week) =====
  with r as (
    select * from attendance_rows(ws - 42, d) r where staff_view or r.teacher_id = me
  ),
  weeks as (
    select ((date_trunc('week', r.class_date)::date - ws) / 7 + 6) as k,  -- 0..5 = the complete weeks, 6 = this week so far
           count(*) as marks, count(*) filter (where r.status in ('present', 'late')) as here,
           count(*) filter (where r.status = 'late') as late
    from r group by 1
  ),
  expected as (
    select ec.batch_id, ec.class_date, ec.session_id
    from expected_classes(ws, d) ec join batches b on b.id = ec.batch_id
    where (staff_view or b.teacher_id = me)
      and ec.class_date + ec.start_time + make_interval(mins => late_after) < now_uk
  ),
  ordered as (
    select r.batch_id, r.batch_code, r.student_id, r.status, r.class_date,
           row_number() over (partition by r.batch_id, r.student_id order by r.class_date desc) as rn
    from r
  ),
  streak as (
    select o.batch_id, o.batch_code, o.student_id,
           coalesce(min(o.rn) filter (where o.status <> 'absent') - 1, count(*)) as absences
    from ordered o group by o.batch_id, o.batch_code, o.student_id
  ),
  streaks as (
    select st.*, s.first_name, s.last_name,
           (select min(o.class_date) from ordered o where o.batch_id = st.batch_id and o.student_id = st.student_id
              and o.rn <= st.absences) as since
    from streak st join students s on s.id = st.student_id
    where st.absences >= 3 and s.status <> 'left'
      -- still in that batch, and the batch is still open
      and exists (select 1 from enrolments e join batches b on b.id = e.batch_id
                  where e.batch_id = st.batch_id and e.student_id = st.student_id and e.ended_on is null and b.closed_on is null)
  )
  select
    jsonb_build_object(
      'marks', coalesce((select marks from weeks where k = 6), 0),
      'here', coalesce((select here from weeks where k = 6), 0),
      'late', coalesce((select late from weeks where k = 6), 0),
      'expected', (select count(*) from expected),
      'recorded', (select count(*) from expected where session_id is not null),
      'trend', (select jsonb_agg(case when w.marks > 0 then round(100.0 * w.here / w.marks) end order by k.k)
                from generate_series(0, 5) k(k) left join weeks w on w.k = k.k)),
    case when exists (select 1 from streaks) then jsonb_build_object(
      'total', (select count(*) from streaks),
      'oldest', (select min(since) from streaks),
      'items', (select jsonb_agg(x) from (
                  select st.student_id, st.first_name || ' ' || st.last_name as name, st.batch_id, st.batch_code,
                         st.absences, st.since
                  from streaks st order by st.absences desc, st.since, st.last_name, st.first_name limit 3) x)) end
  into t_attendance, g_streaks;
  if not staff_view then g_streaks := null; end if;  -- the teacher's dashboard keeps to its four groups (guide 28)

  -- ===== Attendance not taken (last 7 days, the Attendance page's rule) =====
  with m as (select * from attendance_missing(d - 6, d) m where staff_view or m.teacher_id = me)
  select case when exists (select 1 from m) then jsonb_build_object(
    'total', (select count(*) from m),
    'oldest', (select min(class_date) from m),
    'items', (select jsonb_agg(x) from (
                select m.batch_id, m.batch_code as code, m.class_date, to_char(m.start_time, 'HH24:MI') as start
                from m order by m.class_date, m.start_time, m.batch_code limit 3) x)) end
  into g_attendance;

  -- ===== Homework: To mark, Corrected not sent, overdue, falling behind, the tile =====
  -- Each part reads only what its own window needs (the homework tables are the biggest in the database):
  -- Submitted results through their index, this school year's sheets for overdue, 6 weeks of due dates for the tile.
  with mine as (
    select b.id, b.code, b.closed_on from batches b where staff_view or b.teacher_id = me
  ),
  drafts as (
    select m.sheet_id, m.student_id, m.draft_saved_at from homework_markups m
    where m.draft_file_id is not null
  ),
  to_mark as (
    select r.sheet_id, r.student_id, h.batch_id, b.code, h.title, coalesce(r.received_on, h.set_on) as since,
           s.first_name, s.last_name
    from homework_results r
    join homework_sheets h on h.id = r.sheet_id
    join mine b on b.id = h.batch_id
    join students s on s.id = r.student_id and s.status <> 'left'
    where r.status = 'received'
      and not exists (select 1 from drafts x where x.sheet_id = r.sheet_id and x.student_id = r.student_id)
  ),
  not_sent as (
    select x.sheet_id, x.student_id, h.batch_id, b.code, h.title, x.draft_saved_at, s.first_name, s.last_name
    from drafts x join homework_sheets h on h.id = x.sheet_id join mine b on b.id = h.batch_id
    join students s on s.id = x.student_id
  ),
  current_places as materialized (
    select e.student_id, e.batch_id from enrolments e where e.ended_on is null and e.batch_id is not null
  ),
  overdue as (
    select r.student_id, h.batch_id, b.code, h.title, h.due_on
    from homework_sheets h
    join mine b on b.id = h.batch_id and b.closed_on is null
    join homework_results r on r.sheet_id = h.id and r.status = 'pending'
    join current_places e on e.student_id = r.student_id and e.batch_id = h.batch_id
    where h.set_on >= sy_start and h.due_on < d
  ),
  behind as (
    select o.student_id, count(*) as overdue, min(o.due_on) as oldest_due,
           string_agg(distinct o.code, ', ') as batches,
           (array_agg(o.title order by o.due_on, o.title))[1:6] as titles
    from overdue o group by o.student_id having count(*) >= 2
  ),
  -- The sheets due in the last 6 weeks and this week so far, then each sheet's own results through its key.
  due_sheets as materialized (
    select h.id, h.due_on from homework_sheets h join mine b on b.id = h.batch_id
    where h.due_on >= ws - 42 and h.due_on <= d
  ),
  due_week as (
    select ((date_trunc('week', h.due_on)::date - ws) / 7 + 6) as k, sum(x.due) as due, sum(x.on_time) as on_time
    from due_sheets h
    cross join lateral (
      select count(*) as due, count(*) filter (where homework_in_on(r.status, r.received_on, r.marked_on) <= h.due_on) as on_time
      from homework_results r where r.sheet_id = h.id and r.status <> 'excused') x
    group by 1
  )
  select
    jsonb_build_object(
      'due', coalesce((select due from due_week where k = 6), 0),
      'on_time', coalesce((select on_time from due_week where k = 6), 0),
      'to_mark', (select count(*) from to_mark),
      'overdue', (select count(*) from overdue),
      'trend', (select jsonb_agg(case when w.due > 0 then round(100.0 * w.on_time / w.due) end order by k.k)
                from generate_series(0, 5) k(k) left join due_week w on w.k = k.k)),
    case when exists (select 1 from to_mark) then jsonb_build_object(
      'total', (select count(*) from to_mark), 'oldest', (select min(since) from to_mark),
      'items', (select jsonb_agg(x) from (
                  select t.sheet_id, t.student_id, t.batch_id, t.code, t.title, t.since,
                         t.first_name || ' ' || t.last_name as name
                  from to_mark t order by t.since, t.code, t.last_name, t.first_name limit 3) x)) end,
    case when exists (select 1 from not_sent) then jsonb_build_object(
      'total', (select count(*) from not_sent), 'oldest', (select min(draft_saved_at)::date from not_sent),
      'items', (select jsonb_agg(x) from (
                  select n.sheet_id, n.student_id, n.batch_id, n.code, n.title, n.draft_saved_at::date as since,
                         n.first_name || ' ' || n.last_name as name
                  from not_sent n order by n.draft_saved_at nulls first, n.code, n.last_name limit 3) x)) end,
    case when exists (select 1 from behind) then jsonb_build_object(
      'total', (select count(*) from behind), 'oldest', (select min(oldest_due) from behind),
      'items', (select jsonb_agg(x) from (
                  select b.student_id, s.first_name || ' ' || s.last_name as name, s.first_name, b.batches,
                         b.overdue, b.titles, b.oldest_due,
                         -- The WhatsApp nudge (staff only): the family's main guardian with a phone, and its group.
                         case when staff_view then (select g.phone from guardians g where g.family_id = s.family_id
                           and g.phone is not null order by g.is_primary desc, g.created_at limit 1) end as phone,
                         case when staff_view then (select split_part(g.full_name, ' ', 1) from guardians g
                           where g.family_id = s.family_id and g.phone is not null
                           order by g.is_primary desc, g.created_at limit 1) end as parent,
                         case when staff_view then (select f.whatsapp_group_name from families f where f.id = s.family_id) end as "group"
                  from behind b join students s on s.id = b.student_id
                  order by b.overdue desc, b.oldest_due, s.last_name, s.first_name limit 3) x)) end
  into t_homework, g_to_mark, g_not_sent, g_behind;

  -- ===== Meet check to review (unknown guests or the check failed, last 7 days; Meet check-in) =====
  if staff_view then
    with m as (
      select x from jsonb_array_elements(meet_attention(d - 6, d)) x where x->>'why' in ('unknown_guests', 'error'))
    select case when exists (select 1 from m) then jsonb_build_object(
      'total', (select count(*) from m),
      'oldest', (select min((x->>'class_date')::date) from m),
      'items', (select jsonb_agg(jsonb_build_object('kind', x->>'kind', 'batch_id', x->>'batch_id',
                         'extra_class_id', x->>'extra_class_id', 'code', x->>'code', 'class_date', x->>'class_date',
                         'why', x->>'why', 'unknown_guests', (x->>'unknown_guests')::int) order by o)
                from (select x, row_number() over (order by (x->>'starts_at')::timestamptz, x->>'code') as o from m) q
                where o <= 3)) end
    into g_meet;

    -- ===== Teacher late or not in the call, 2 or more in the last 7 days =====
    with t as (
      select r.teacher_id, count(*) as n, min(r.starts_at) as first_at, max(r.starts_at) as last_at
      from teacher_class_attendance r
      where r.starts_at >= ((d - 6)::timestamp at time zone 'Europe/London') and r.starts_at < now()
        and r.status in ('late', 'not_seen', 'absent')
      group by r.teacher_id having count(*) >= 2)
    select case when exists (select 1 from t) then jsonb_build_object(
      'total', (select count(*) from t),
      'oldest', (select min(first_at at time zone 'Europe/London')::date from t),
      'items', (select jsonb_agg(x) from (
                  select t.teacher_id, tc.first_name || ' ' || tc.last_name as name, t.n,
                         (t.last_at at time zone 'Europe/London')::date as last_date
                  from t join teachers tc on tc.id = t.teacher_id
                  order by t.n desc, t.first_at, tc.last_name limit 3) x)) end
    into g_teachers;
  end if;

  -- ===== Lesson Tracker behind =====
  -- Each past planned class, one row per lesson in it; a class is behind when one of its lessons isn't completed.
  with planned as (
    select cd.batch_id, b.code, cd.term, cd.class_no, cd.planned_on, l.id as lesson_id
    from batch_class_dates cd
    join batches b on b.id = cd.batch_id and b.closed_on is null and (staff_view or b.teacher_id = me)
    cross join unnest(cd.lesson_ids) l(id)
    where cd.state = 'planned' and cd.planned_on < d
  ),
  behind_classes as (
    select p.batch_id, p.code, p.term, p.class_no, min(p.planned_on) as planned_on
    from planned p
    left join batch_lessons bl on bl.batch_id = p.batch_id and bl.lesson_id = p.lesson_id and bl.status = 'complete'
    where bl.batch_id is null
    group by p.batch_id, p.code, p.term, p.class_no
  ),
  c as (
    select batch_id, code, count(*) as classes, min(planned_on) as oldest from behind_classes group by batch_id, code)
  select case when exists (select 1 from c) then jsonb_build_object(
    'total', (select count(*) from c), 'oldest', (select min(oldest) from c),
    'items', (select jsonb_agg(x) from (
                select c.batch_id, c.code, c.classes, c.oldest from c order by c.oldest, c.code limit 3) x)) end
  into g_lessons;

  if staff_view then
    -- ===== Extra classes: Attendance to take, or a catch-up still to create (no-show) (guide 24) =====
    with a as (select extra_class_attention() as j),
    x as (
      select 'to_mark' as what, e from a, jsonb_array_elements(a.j->'to_mark') e
      union all
      select 'no_show', e from a, jsonb_array_elements(a.j->'no_shows') e)
    select case when exists (select 1 from x) then jsonb_build_object(
      'total', (select count(*) from x),
      'oldest', (select min((e->>'starts_at')::timestamptz at time zone 'Europe/London')::date from x),
      'items', (select jsonb_agg(jsonb_build_object('id', e->>'id', 'code', e->>'code', 'starts_at', e->>'starts_at',
                                                    'what', what, 'students', e->>'students') order by o)
                from (select what, e, row_number() over (order by (e->>'starts_at')::timestamptz, e->>'code') as o from x) q
                where o <= 3)) end
    into g_extra;

    -- ===== Student setup: a current student with no current class, or one missing a batch or teacher =====
    -- (Fixes the old dashboard, which missed a student with no enrolment at all.)
    with s as (
      select s.id, s.first_name, s.last_name, s.start_date,
             case when not exists (select 1 from enrolments e where e.student_id = s.id and e.ended_on is null) then 'no_class'
                  when exists (select 1 from enrolments e where e.student_id = s.id and e.ended_on is null and e.batch_id is null) then 'no_batch'
                  else 'no_teacher' end as what
      from students s
      where s.status <> 'left'
        and (not exists (select 1 from enrolments e where e.student_id = s.id and e.ended_on is null)
             or exists (select 1 from enrolments e where e.student_id = s.id and e.ended_on is null
                        and (e.batch_id is null or e.teacher_id is null))))
    select case when exists (select 1 from s) then jsonb_build_object(
      'total', (select count(*) from s), 'oldest', (select min(start_date) from s),
      'items', (select jsonb_agg(x) from (
                  select s.id, s.first_name || ' ' || s.last_name as name, s.what, s.start_date
                  from s order by s.start_date, s.last_name, s.first_name limit 3) x)) end
    into g_setup;

    -- ===== Enquiry waiting: no stage change for 7 days or more =====
    with q as (
      select e.id, e.child_first_name || ' ' || e.child_last_name as name, e.stage, e.stage_changed_at,
             d - (e.stage_changed_at at time zone 'Europe/London')::date as days
      from enquiries e
      where e.stage not in ('enrolled', 'not_proceeding') and e.stage_changed_at < now() - interval '7 days')
    select case when exists (select 1 from q) then jsonb_build_object(
      'total', (select count(*) from q), 'oldest', (select min(stage_changed_at at time zone 'Europe/London')::date from q),
      'items', (select jsonb_agg(x) from (
                  select q.id, q.name, q.stage, q.days from q order by q.stage_changed_at, q.name limit 3) x)) end
    into g_enquiries;

    -- ===== Batch full =====
    with f as (
      select b.id, b.code, b.capacity,
             (select count(*) from enrolments e where e.batch_id = b.id and e.ended_on is null) as members
      from batches b where b.closed_on is null and b.capacity > 0),
    full_ as (select * from f where members >= capacity)
    select case when exists (select 1 from full_) then jsonb_build_object(
      'total', (select count(*) from full_), 'oldest', null,
      'items', (select jsonb_agg(x) from (
                  select id as batch_id, code, members, capacity from full_ order by members - capacity desc, code limit 3) x)) end
    into g_full;

    -- ===== Enquiries tile =====
    select jsonb_build_object(
      'open', count(*) filter (where e.stage not in ('enrolled', 'not_proceeding')),
      'new_week', count(*) filter (where (e.created_at at time zone 'Europe/London')::date >= ws),
      'enrolled', count(*) filter (where e.stage = 'enrolled' and (e.created_at at time zone 'Europe/London')::date >= sy_start),
      'decided', count(*) filter (where e.stage in ('enrolled', 'not_proceeding') and (e.created_at at time zone 'Europe/London')::date >= sy_start),
      'stages', jsonb_build_object(
        'new', count(*) filter (where e.stage = 'new'),
        'assessment_sent', count(*) filter (where e.stage = 'assessment_sent'),
        'assessment_returned', count(*) filter (where e.stage = 'assessment_returned'),
        'results_shared', count(*) filter (where e.stage = 'results_shared'),
        'confirmed', count(*) filter (where e.stage = 'confirmed')),
      'trend', (select jsonb_agg(n order by k) from (
                  select k.k, (select count(*) from enquiries e2
                               where (e2.created_at at time zone 'Europe/London')::date >= ws - 7 * (6 - k.k)
                                 and (e2.created_at at time zone 'Europe/London')::date < ws - 7 * (5 - k.k)) as n
                  from generate_series(0, 5) k(k)) w))
    into t_enquiries from enquiries e;
  end if;

  -- ===== At a glance: this week so far, and (staff) batch places =====
  select jsonb_build_object(
    'classes_held', (select count(*) from class_sessions cs join batches b on b.id = cs.batch_id
                     where cs.class_date between ws and d and (staff_view or b.teacher_id = me)),
    -- (staff: straight from the received_on / marked_on indexes; a teacher: only their own batches' sheets)
    'submitted', (select count(*) from homework_results r where r.received_on between ws and d
                  and (staff_view or r.sheet_id in (select h.id from homework_sheets h join batches b on b.id = h.batch_id where b.teacher_id = me))),
    'corrected', (select count(*) from homework_results r where r.status = 'marked' and r.marked_on between ws and d
                  and (staff_view or r.sheet_id in (select h.id from homework_sheets h join batches b on b.id = h.batch_id where b.teacher_id = me))),
    'places', case when staff_view then (
      with f as (
        select b.id, b.code, b.capacity,
               (select count(*) from enrolments e where e.batch_id = b.id and e.ended_on is null) as members
        from batches b where b.closed_on is null)
      select jsonb_build_object(
        'used', coalesce(sum(members), 0), 'seats', coalesce(sum(capacity), 0), 'batches', count(*),
        'nearly_full', coalesce((select jsonb_agg(x) from (
            select f2.id as batch_id, f2.code, f2.members, f2.capacity from f f2
            where f2.capacity > 0 and f2.members * 10 >= f2.capacity * 9
            order by f2.members::numeric / f2.capacity desc, f2.code limit 5) x), '[]'::jsonb))
      from f) end)
  into glance;

  return jsonb_build_object(
    'role', case when staff_view then 'staff' else 'teacher' end,
    'date', d, 'week_start', ws, 'school_year', sy,
    'tiles', jsonb_build_object('students', t_students, 'attendance', t_attendance, 'homework', t_homework,
                                'enquiries', t_enquiries),
    -- Each group: { total, oldest, items: the first 3 } or null when there is nothing. The page ranks them.
    'needs', (select coalesce(jsonb_object_agg(k, v), '{}'::jsonb) from (values
      ('attendance_missing', g_attendance), ('meet_review', g_meet), ('teacher_late', g_teachers),
      ('to_mark', g_to_mark), ('not_sent', g_not_sent), ('falling_behind', g_behind), ('absence_streak', g_streaks),
      ('lesson_behind', g_lessons), ('extra_classes', g_extra), ('student_setup', g_setup),
      ('enquiry_waiting', g_enquiries), ('batch_full', g_full)) n(k, v) where v is not null),
    'glance', glance
  );
end $$;

revoke execute on function dashboard_today(), dashboard_summary() from public, anon;
grant execute on function dashboard_today(), dashboard_summary() to authenticated;
