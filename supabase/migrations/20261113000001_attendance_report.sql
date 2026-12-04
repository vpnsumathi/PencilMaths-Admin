-- Attendance page (/attendance) and the student page's Attendance card. Read-only: no new tables, nothing is changed.
--  1. attendance_summary    the tiles: classes held, attended, check-ins not confirmed, classes with no register, corrections
--  2. attendance_grid       "Attendance List": one batch, students down the side, class dates across the top
--  3. attendance_list       "All Attendance": one row per mark, newest first, a page at a time (also the CSV export)
--  4. attendance_corrections "Corrections": every changed mark with its reason (from attendance_changes)
--  5. attendance_attention  "Needs attention": registers not confirmed, classes with no register, absent twice in a row
--  6. student_attendance    the student page card: totals, one row of marks per class, warnings
-- Who sees what: staff see every batch; a teacher sees only their own open batches (my_batch_ids), as everywhere
-- else in the app. Students and families get nothing here.
-- Like attendance_totals: a student who hasn't checked in to a class that is still running isn't counted yet.
-- Run after 20261111000001_class_link_attendance.sql. Run on Staging first; on Production at go-live. Safe to run twice.

-- Internal: the attendance marks the signed-in person may see, between two class dates. ----------------------
create or replace function attendance_rows(p_from date, p_to date)
returns table (batch_id uuid, batch_code text, subject text, teacher_id uuid, session_id uuid, class_date date,
               start_time time, student_id uuid, status attendance_status, source attendance_source,
               joined_at timestamptz, marked_by uuid, updated_at timestamptz)
language sql stable security definer set search_path = public as $$
  select b.id, b.code, sub.name, b.teacher_id, cs.id, cs.class_date, cs.start_time,
         a.student_id, a.status, a.source, a.joined_at, a.marked_by, a.updated_at
  from class_sessions cs
  join batches b on b.id = cs.batch_id
  join subjects sub on sub.id = b.subject_id
  join attendance a on a.session_id = cs.id
  where cs.class_date between p_from and p_to
    and ((select is_staff()) or b.id in (select my_batch_ids()))
    and not (a.source = 'auto'
             and (cs.class_date + coalesce(cs.start_time, time '00:00'))
                 + make_interval(mins => (select after_minutes from class_window()))
                 > (now() at time zone 'Europe/London'))
$$;

-- Internal: planned classes (from the batches' class times) that are over and have no register at all.
-- One per batch per day. Holidays show here too: the page says so.
create or replace function attendance_missing(p_from date, p_to date)
returns table (batch_id uuid, batch_code text, teacher_id uuid, class_date date, start_time time)
language sql stable security definer set search_path = public as $$
  select distinct on (ec.batch_id, ec.class_date) ec.batch_id, b.code, b.teacher_id, ec.class_date, ec.start_time
  from expected_classes(p_from, least(p_to, (now() at time zone 'Europe/London')::date)) ec
  join batches b on b.id = ec.batch_id
  where ec.session_id is null
    and ((select is_staff()) or b.id in (select my_batch_ids()))
    and (ec.class_date + ec.start_time) + make_interval(mins => (select after_minutes from class_window()))
        < (now() at time zone 'Europe/London')
  order by ec.batch_id, ec.class_date, ec.start_time
$$;

-- Internal: a login's name: the staff member's full name, or the teacher's name.
create or replace function person_name(p uuid) returns text
language sql stable security definer set search_path = public as $$
  select coalesce((select full_name from staff where id = p),
                  (select first_name || coalesce(' ' || nullif(last_name, ''), '') from teachers where auth_user_id = p))
$$;

-- Internal: stops anyone who is neither staff nor a teacher, and checks the dates.
create or replace function attendance_check(p_from date, p_to date) returns void
language plpgsql stable security definer set search_path = public as $$
begin
  if not ((select is_staff()) or current_teacher_id() is not null) then raise exception 'Not allowed'; end if;
  if p_from is null or p_to is null then raise exception 'Choose the dates.'; end if;
  if p_from > p_to then raise exception 'The start date must be before the end date.'; end if;
end $$;

-- 1. The tiles ---------------------------------------------------------------------------------------------------
create or replace function attendance_summary(p_from date, p_to date, p_batch uuid default null,
                                              p_student uuid default null, p_teacher uuid default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare result jsonb;
begin
  perform attendance_check(p_from, p_to);
  with r as (
    select * from attendance_rows(p_from, p_to) r
    where (p_batch is null or r.batch_id = p_batch) and (p_student is null or r.student_id = p_student)
      and (p_teacher is null or r.teacher_id = p_teacher)
  )
  select jsonb_build_object(
    'classes_held', (select count(distinct session_id) from r),
    'marks', (select count(*) from r),
    'present', (select count(*) from r where status = 'present'),
    'late', (select count(*) from r where status = 'late'),
    'absent', (select count(*) from r where status = 'absent'),
    'checked_in', (select count(*) from r where source = 'link'),
    'not_checked_in', (select count(*) from r where source = 'auto'),
    'corrections', (
      select count(*) from attendance_changes c
      join class_sessions cs on cs.id = c.session_id
      join batches b on b.id = cs.batch_id
      where cs.class_date between p_from and p_to
        and c.old_status is not null and c.old_status <> c.new_status
        and ((select is_staff()) or b.id in (select my_batch_ids()))
        and (p_batch is null or b.id = p_batch) and (p_student is null or c.student_id = p_student)
        and (p_teacher is null or b.teacher_id = p_teacher)),
    'missing_registers', (
      select count(*) from attendance_missing(p_from, p_to) m
      where (p_batch is null or m.batch_id = p_batch) and (p_teacher is null or m.teacher_id = p_teacher)
        and (p_student is null or exists (select 1 from enrolments e where e.batch_id = m.batch_id and e.student_id = p_student
                                           and e.started_on <= m.class_date and (e.ended_on is null or e.ended_on >= m.class_date)))))
  into result;
  return result;
end $$;

-- 2. "Attendance List": one batch as a grid ---------------------------------------------------------------------
-- { dates: [{ class_date, start_time, session_id, missing, attended, total }],
--   students: [{ id, code, first_name, last_name, in_batch, started_on, ended_on,
--                marks: { "2026-11-10": { status, source, joined_at, by, corrected, reason } } }] }
-- The most recent 120 class days in the range.
create or replace function attendance_grid(p_batch uuid, p_from date, p_to date, p_student uuid default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare result jsonb;
begin
  perform attendance_check(p_from, p_to);
  if p_batch is null then raise exception 'Choose a batch.'; end if;
  if not ((select is_staff()) or p_batch in (select my_batch_ids())) then raise exception 'Not allowed'; end if;

  with r as (select * from attendance_rows(p_from, p_to) r where r.batch_id = p_batch),
  days as (
    select d.* from (
      select cs.class_date, cs.start_time, cs.id as session_id, false as missing
      from class_sessions cs where cs.batch_id = p_batch and cs.class_date between p_from and p_to
      union all
      select m.class_date, m.start_time, null, true from attendance_missing(p_from, p_to) m where m.batch_id = p_batch
    ) d order by d.class_date desc limit 120
  ),
  people as (
    select e.student_id, bool_or(e.ended_on is null) as in_batch, min(e.started_on) as started_on,
           case when bool_or(e.ended_on is null) then null else max(e.ended_on) end as ended_on
    from enrolments e
    where e.batch_id = p_batch and e.started_on <= p_to and (e.ended_on is null or e.ended_on >= p_from)
    group by e.student_id
    union
    select r.student_id, false, null, null from r
    where not exists (select 1 from enrolments e where e.batch_id = p_batch and e.student_id = r.student_id
                        and e.started_on <= p_to and (e.ended_on is null or e.ended_on >= p_from))
  ),
  who as (
    select p.student_id, bool_or(p.in_batch) as in_batch, min(p.started_on) as started_on, max(p.ended_on) as ended_on
    from people p where p_student is null or p.student_id = p_student group by p.student_id
  )
  select jsonb_build_object(
    'dates', coalesce((
      select jsonb_agg(jsonb_build_object(
               'class_date', d.class_date, 'start_time', d.start_time, 'session_id', d.session_id, 'missing', d.missing,
               'attended', (select count(*) from r where r.session_id = d.session_id and r.status <> 'absent'
                              and (p_student is null or r.student_id = p_student)),
               'total', (select count(*) from r where r.session_id = d.session_id and (p_student is null or r.student_id = p_student)))
             order by d.class_date)
      from days d), '[]'::jsonb),
    'students', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', s.id, 'code', s.code, 'first_name', s.first_name, 'last_name', s.last_name,
               'in_batch', w.in_batch, 'started_on', w.started_on, 'ended_on', w.ended_on,
               'marks', coalesce((
                 select jsonb_object_agg(r.class_date::text, jsonb_build_object(
                          'status', r.status, 'source', r.source, 'joined_at', r.joined_at, 'by', person_name(r.marked_by),
                          'corrected', c.id is not null, 'reason', c.reason))
                 from r
                 left join lateral (
                   select ch.id, ch.reason from attendance_changes ch
                   where ch.session_id = r.session_id and ch.student_id = r.student_id
                     and ch.old_status is not null and ch.old_status <> ch.new_status
                   order by ch.changed_at desc, ch.id desc limit 1) c on true
                 where r.student_id = s.id and r.class_date in (select class_date from days)), '{}'::jsonb)
             ) order by s.first_name, s.last_name, s.id)
      from who w join students s on s.id = w.student_id), '[]'::jsonb))
  into result;
  return result;
end $$;

-- 3. "All Attendance": one row per mark, newest first -------------------------------------------------------------
-- p_show: 'all' | 'absent' | 'late' | 'checked_in' (portal, not confirmed) | 'not_checked_in' | 'corrected'.
-- Returns { total, rows: [...] }. Up to 5000 rows a call (the CSV export asks for that many).
create or replace function attendance_list(p_from date, p_to date, p_batch uuid default null, p_student uuid default null,
                                           p_teacher uuid default null, p_show text default 'all',
                                           p_limit int default 50, p_offset int default 0) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare result jsonb;
begin
  perform attendance_check(p_from, p_to);
  if coalesce(p_show, 'all') not in ('all', 'absent', 'late', 'checked_in', 'not_checked_in', 'corrected') then
    raise exception 'Unknown filter.';
  end if;

  with r as (
    select r.*,
           (select jsonb_build_object('from', ch.old_status, 'from_source', ch.old_source, 'to', ch.new_status,
                                      'reason', ch.reason, 'by', person_name(ch.changed_by), 'at', ch.changed_at)
            from attendance_changes ch
            where ch.session_id = r.session_id and ch.student_id = r.student_id
              and ch.old_status is not null and ch.old_status <> ch.new_status
            order by ch.changed_at desc, ch.id desc limit 1) as last_change
    from attendance_rows(p_from, p_to) r
    where (p_batch is null or r.batch_id = p_batch) and (p_student is null or r.student_id = p_student)
      and (p_teacher is null or r.teacher_id = p_teacher)
      and case coalesce(p_show, 'all')
            when 'absent' then r.status = 'absent'
            when 'late' then r.status = 'late'
            when 'checked_in' then r.source = 'link'
            when 'not_checked_in' then r.source = 'auto'
            else true end
  ),
  f as (select * from r where coalesce(p_show, 'all') <> 'corrected' or r.last_change is not null)
  select jsonb_build_object(
    'total', (select count(*) from f),
    'rows', coalesce((
      select jsonb_agg(x.j order by x.class_date desc, x.batch_code, x.last_name, x.first_name)
      from (
        select f.class_date, f.batch_code, s.last_name, s.first_name,
               jsonb_build_object(
                 'class_date', f.class_date, 'start_time', f.start_time, 'batch_id', f.batch_id, 'batch_code', f.batch_code,
                 'subject', f.subject, 'student_id', s.id, 'student_code', s.code, 'first_name', s.first_name,
                 'last_name', s.last_name, 'status', f.status, 'source', f.source, 'joined_at', f.joined_at,
                 'set_by', person_name(f.marked_by), 'last_change', f.last_change) as j
        from f join students s on s.id = f.student_id
        order by f.class_date desc, f.batch_code, s.last_name, s.first_name
        limit least(greatest(coalesce(p_limit, 50), 1), 5000) offset greatest(coalesce(p_offset, 0), 0)
      ) x), '[]'::jsonb))
  into result;
  return result;
end $$;

-- 4. "Corrections": every changed mark, newest change first ------------------------------------------------------
create or replace function attendance_corrections(p_from date, p_to date, p_batch uuid default null, p_student uuid default null,
                                                  p_teacher uuid default null, p_limit int default 50, p_offset int default 0) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare result jsonb;
begin
  perform attendance_check(p_from, p_to);
  with c as (
    select ch.*, cs.class_date, b.id as batch_id, b.code as batch_code
    from attendance_changes ch
    join class_sessions cs on cs.id = ch.session_id
    join batches b on b.id = cs.batch_id
    where cs.class_date between p_from and p_to
      and ch.old_status is not null and ch.old_status <> ch.new_status
      and ((select is_staff()) or b.id in (select my_batch_ids()))
      and (p_batch is null or b.id = p_batch) and (p_student is null or ch.student_id = p_student)
      and (p_teacher is null or b.teacher_id = p_teacher)
  )
  select jsonb_build_object(
    'total', (select count(*) from c),
    'rows', coalesce((
      select jsonb_agg(x.j order by x.changed_at desc, x.id desc)
      from (
        select c.changed_at, c.id, jsonb_build_object(
                 'changed_at', c.changed_at, 'class_date', c.class_date, 'batch_id', c.batch_id, 'batch_code', c.batch_code,
                 'student_id', s.id, 'first_name', s.first_name, 'last_name', s.last_name,
                 'from', c.old_status, 'from_source', c.old_source, 'to', c.new_status, 'reason', c.reason,
                 'by', person_name(c.changed_by)) as j
        from c join students s on s.id = c.student_id
        order by c.changed_at desc, c.id desc
        limit least(greatest(coalesce(p_limit, 50), 1), 5000) offset greatest(coalesce(p_offset, 0), 0)
      ) x), '[]'::jsonb))
  into result;
  return result;
end $$;

-- 5. "Needs attention" -------------------------------------------------------------------------------------------
-- unconfirmed: classes that are over whose register still has check-ins or "has not checked in" entries;
-- missing: planned classes that are over with no register; streaks: students whose latest 2 or more marks
-- in a batch are all Absent. Up to 100 of each.
create or replace function attendance_attention(p_from date, p_to date, p_batch uuid default null, p_student uuid default null,
                                                p_teacher uuid default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare result jsonb;
begin
  perform attendance_check(p_from, p_to);
  with r as (
    select * from attendance_rows(p_from, p_to) r
    where (p_batch is null or r.batch_id = p_batch) and (p_student is null or r.student_id = p_student)
      and (p_teacher is null or r.teacher_id = p_teacher)
  ),
  ordered as (
    select r.*, row_number() over (partition by r.batch_id, r.student_id order by r.class_date desc) as rn
    from r
  ),
  streak as (
    select o.batch_id, o.batch_code, o.student_id,
           coalesce(min(o.rn) filter (where o.status <> 'absent') - 1, count(*)) as absences
    from ordered o group by o.batch_id, o.batch_code, o.student_id
  )
  select jsonb_build_object(
    'unconfirmed', coalesce((
      select jsonb_agg(u order by u.class_date desc, u.batch_code) from (
        select r.batch_id, r.batch_code, r.class_date,
               count(*) filter (where r.source = 'link') as checked_in,
               count(*) filter (where r.source = 'auto') as not_checked_in
        from r
        where (r.class_date + coalesce(r.start_time, time '00:00'))
              + make_interval(mins => (select after_minutes from class_window())) < (now() at time zone 'Europe/London')
        group by r.batch_id, r.batch_code, r.class_date
        having count(*) filter (where r.source in ('link', 'auto')) > 0
        order by r.class_date desc, r.batch_code limit 100) u), '[]'::jsonb),
    'missing', coalesce((
      select jsonb_agg(m order by m.class_date desc, m.batch_code) from (
        select m.batch_id, m.batch_code, m.class_date, m.start_time
        from attendance_missing(p_from, p_to) m
        where (p_batch is null or m.batch_id = p_batch) and (p_teacher is null or m.teacher_id = p_teacher)
          and (p_student is null or exists (select 1 from enrolments e where e.batch_id = m.batch_id and e.student_id = p_student
                                             and e.started_on <= m.class_date and (e.ended_on is null or e.ended_on >= m.class_date)))
        order by m.class_date desc, m.batch_code limit 100) m), '[]'::jsonb),
    'streaks', coalesce((
      select jsonb_agg(x order by x.absences desc, x.batch_code, x.last_name) from (
        select st.batch_id, st.batch_code, st.student_id, s.first_name, s.last_name, st.absences,
               (select jsonb_agg(o.class_date order by o.class_date desc) from ordered o
                where o.batch_id = st.batch_id and o.student_id = st.student_id and o.rn <= st.absences) as dates
        from streak st join students s on s.id = st.student_id
        where st.absences >= 2
        order by st.absences desc, st.batch_code, s.last_name limit 100) x), '[]'::jsonb))
  into result;
  return result;
end $$;

-- 6. The student page card ---------------------------------------------------------------------------------------
-- p_from empty = all time. { present, late, absent, checked_in, total, last: {...},
--   classes: [{ batch_id, batch_code, subject, teacher, in_batch, attended, total, earlier,
--               marks: [{ class_date, status, source, joined_at, by, corrected, reason }] (oldest first, latest 60) }],
--   streaks: [{ batch_code, dates }] }
-- Staff see all the student's classes; a teacher only their own batches, and only their own students.
create or replace function student_attendance(p_student uuid, p_from date default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  today date := (now() at time zone 'Europe/London')::date;
  result jsonb;
begin
  if not ((select is_staff()) or teaches_student(p_student)) then raise exception 'Not allowed'; end if;

  with r as (select * from attendance_rows(coalesce(p_from, date '2000-01-01'), today) r where r.student_id = p_student),
  cls as (
    select r.batch_id from r
    union
    select e.batch_id from enrolments e
    where e.student_id = p_student and e.ended_on is null and e.batch_id is not null
      and ((select is_staff()) or e.batch_id in (select my_batch_ids()))
  ),
  ordered as (select r.*, row_number() over (partition by r.batch_id order by r.class_date desc) as rn from r),
  streak as (
    select o.batch_id, coalesce(min(o.rn) filter (where o.status <> 'absent') - 1, count(*)) as absences
    from ordered o group by o.batch_id
  )
  select jsonb_build_object(
    'total', (select count(*) from r),
    'present', (select count(*) from r where status = 'present'),
    'late', (select count(*) from r where status = 'late'),
    'absent', (select count(*) from r where status = 'absent'),
    'checked_in', (select count(*) from r where source = 'link'),
    'last', (select jsonb_build_object('class_date', r.class_date, 'batch_code', r.batch_code, 'subject', r.subject,
                                       'status', r.status, 'source', r.source, 'joined_at', r.joined_at)
             from r order by r.class_date desc, r.start_time desc nulls last limit 1),
    'classes', coalesce((
      select jsonb_agg(jsonb_build_object(
               'batch_id', b.id, 'batch_code', b.code, 'subject', sub.name,
               'teacher', nullif(concat_ws(' ', t.first_name, t.last_name), ''),
               'times', (select string_agg(weekday_name(bs.weekday) || ' ' || to_char(bs.start_time, 'HH24:MI'), ', '
                                           order by bs.weekday, bs.start_time)
                         from batch_slots bs where bs.batch_id = b.id),
               'in_batch', exists (select 1 from enrolments e where e.student_id = p_student and e.batch_id = b.id and e.ended_on is null),
               'attended', (select count(*) from r where r.batch_id = b.id and r.status <> 'absent'),
               'total', (select count(*) from r where r.batch_id = b.id),
               'earlier', greatest((select count(*) from r where r.batch_id = b.id) - 60, 0),
               'marks', coalesce((
                 select jsonb_agg(jsonb_build_object(
                          'class_date', o.class_date, 'status', o.status, 'source', o.source, 'joined_at', o.joined_at,
                          'by', person_name(o.marked_by), 'corrected', c.id is not null, 'reason', c.reason)
                        order by o.class_date)
                 from ordered o
                 left join lateral (
                   select ch.id, ch.reason from attendance_changes ch
                   where ch.session_id = o.session_id and ch.student_id = o.student_id
                     and ch.old_status is not null and ch.old_status <> ch.new_status
                   order by ch.changed_at desc, ch.id desc limit 1) c on true
                 where o.batch_id = b.id and o.rn <= 60), '[]'::jsonb))
             order by sub.sort, b.code)
      from cls join batches b on b.id = cls.batch_id
      join subjects sub on sub.id = b.subject_id
      left join teachers t on t.id = b.teacher_id), '[]'::jsonb),
    'streaks', coalesce((
      select jsonb_agg(jsonb_build_object(
               'batch_code', b.code, 'subject', sub.name,
               'dates', (select jsonb_agg(o.class_date order by o.class_date desc) from ordered o
                         where o.batch_id = st.batch_id and o.rn <= st.absences)))
      from streak st join batches b on b.id = st.batch_id join subjects sub on sub.id = b.subject_id
      where st.absences >= 2), '[]'::jsonb))
  into result;
  return result;
end $$;

-- Who may call what ----------------------------------------------------------------------------------------------
revoke execute on function attendance_rows(date, date), attendance_missing(date, date), person_name(uuid),
  attendance_check(date, date) from public, anon, authenticated;
revoke execute on function attendance_summary(date, date, uuid, uuid, uuid), attendance_grid(uuid, date, date, uuid),
  attendance_list(date, date, uuid, uuid, uuid, text, int, int), attendance_corrections(date, date, uuid, uuid, uuid, int, int),
  attendance_attention(date, date, uuid, uuid, uuid), student_attendance(uuid, date) from public, anon;
grant execute on function attendance_summary(date, date, uuid, uuid, uuid), attendance_grid(uuid, date, date, uuid),
  attendance_list(date, date, uuid, uuid, uuid, text, int, int), attendance_corrections(date, date, uuid, uuid, uuid, int, int),
  attendance_attention(date, date, uuid, uuid, uuid), student_attendance(uuid, date) to authenticated;
