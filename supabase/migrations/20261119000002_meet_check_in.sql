-- Checked in from Google Meet (guide 21, section 15): a student is checked in by being in the class's Meet call,
-- not by pressing Join class, and the teacher's joining is recorded too.
--
-- How it works (decided 19 Nov 2026):
--   * The app's server reads the class's Meet calls (every call in the room during the class time, so a call that
--     restarted is still one class) and matches the people (Google account links, and "This is…" for one call).
--     It then calls save_meet_check() below with what it found. Nothing runs on a timer: the server checks a class
--     when someone looks at it (attendance, Class Schedule), and catches up on classes nobody looked at whenever
--     someone opens a dashboard, the Attendance page or the student login (meet_checks_due). Each class is checked
--     once more after it ends and is then "final": Google is not asked about it again (Refresh from Meet still can).
--   * A student's FIRST join decides: up to late_minutes (10) after the start is Present, later is Late. It shows as
--     "Checked in" (source 'link', meet_joined_at set) until staff or the teacher save the attendance, as before.
--   * The Join class press still checks in straight away (record_class_join, unchanged), so students see it during
--     class. When Meet saw the call, a press-only check-in is taken back once the class is final (back to "Has not
--     checked in", the press time stays in joined_at), unless someone in the call is still unidentified (they may be
--     that student). When Meet can't see the class (no room made by the app, nobody started the room, or Google
--     couldn't be reached), the press counts, as before.
--   * A mark saved by staff or the teacher is never changed. Meet only adds its join time beside it.
--   * Teachers: first join, last leave, minutes in the call and how many times they dropped out; on time up to
--     teacher_late_minutes() (5) after the start, otherwise late; "not seen" when Meet never saw them. Staff can
--     correct it with a reason (kept in teacher_attendance_changes). The teacher's record is kept for record keeping
--     (a log of each class), not to assess teachers.
--
-- Tables written only by the server (service_role) or the functions here: meet_checks, teacher_class_attendance,
-- teacher_attendance_changes. Read: staff everything; a teacher their own classes and their own records.
-- Run after 20261119000001_lesson_tracker.sql. Staging first; Production at go-live. Safe to run twice, and safe to
-- run over the "joined only" version of 19 Nov 2026 (it puts the teacher's times back: see section 3).

-- ---------- 1. Meet's join time beside each mark ----------
alter table attendance add column if not exists meet_joined_at timestamptz;
alter table extra_class_students add column if not exists meet_joined_at timestamptz;

-- The teacher's "late after" minutes, in one place (as class_window() is for students).
create or replace function teacher_late_minutes() returns int
language sql immutable set search_path = public as $$ select 5 $$;

-- ---------- 2. meet_checks: when Meet was last asked about a class, and what it said ----------
-- One row per weekly class (batch + date) or extra class. state: seen (a call for the class was found), no_call
-- (nobody started the room for it), no_room (the batch has no Meet room made by the app), error (Google couldn't be
-- asked). unknown_guests: people in the call the app couldn't match. final: checked after the class ended.
create table if not exists meet_checks (
  id bigint generated always as identity primary key,
  batch_id uuid references batches(id) on delete cascade,
  class_date date,
  extra_class_id uuid references extra_classes(id) on delete cascade,
  state text not null check (state in ('seen', 'no_call', 'no_room', 'error')),
  problem text check (problem is null or length(problem) <= 300),
  calls int not null default 0 check (calls >= 0),
  unknown_guests int not null default 0 check (unknown_guests >= 0),
  final boolean not null default false,
  checked_at timestamptz not null default now(),
  constraint meet_checks_one_class check (
    (batch_id is not null and class_date is not null and extra_class_id is null)
    or (batch_id is null and class_date is null and extra_class_id is not null)),
  unique (batch_id, class_date),
  unique (extra_class_id)
);
create index if not exists meet_checks_due_idx on meet_checks (final, checked_at);

alter table meet_checks enable row level security;
drop policy if exists meet_checks_read on meet_checks;
create policy meet_checks_read on meet_checks for select to authenticated
  using ((select is_staff())
         or batch_id in (select my_batch_ids())
         or extra_class_id in (select id from extra_classes where teacher_id = (select current_teacher_id())));
revoke all on meet_checks from anon, authenticated;
grant select on meet_checks to authenticated;
grant all on meet_checks to service_role;

-- ---------- 3. The teacher's record for each class ----------
-- status: on_time, late, not_seen (from Meet), or absent (only staff set it). source: meet, or staff once corrected.
-- meet_status keeps what Meet said, so a correction never hides it. minutes and drops are filled in once final.
create table if not exists teacher_class_attendance (
  id bigint generated always as identity primary key,
  batch_id uuid references batches(id) on delete cascade,
  class_date date,
  extra_class_id uuid references extra_classes(id) on delete cascade,
  teacher_id uuid not null references teachers(id) on delete cascade,
  starts_at timestamptz not null,
  first_join timestamptz,
  last_leave timestamptz,
  minutes int check (minutes is null or minutes between 0 and 1440),
  drops int check (drops is null or drops >= 0),
  meet_status text not null,
  status text not null,
  source text not null default 'meet' check (source in ('meet', 'staff')),
  reason text check (reason is null or length(reason) <= 300),
  corrected_by uuid references auth.users(id) on delete set null,
  corrected_at timestamptz,
  updated_at timestamptz not null default now(),
  constraint teacher_class_attendance_one_class check (
    (batch_id is not null and class_date is not null and extra_class_id is null)
    or (batch_id is null and class_date is null and extra_class_id is not null)),
  unique (batch_id, class_date),
  unique (extra_class_id)
);
-- Over the "joined only" version (19 Nov 2026): put the time columns back, and turn joined into on time or late
-- from the first join, and not_joined into absent (in the records and their history). Minutes and drop-outs of
-- those classes come back with Refresh from Meet. On a new database this only sets the two status rules.
alter table teacher_class_attendance add column if not exists last_leave timestamptz,
  add column if not exists minutes int check (minutes is null or minutes between 0 and 1440),
  add column if not exists drops int check (drops is null or drops >= 0),
  drop constraint if exists teacher_class_attendance_meet_status_check,
  drop constraint if exists teacher_class_attendance_status_check;
update teacher_class_attendance
  set meet_status = case when meet_status <> 'joined' then meet_status
                         when first_join > starts_at + make_interval(mins => teacher_late_minutes()) then 'late' else 'on_time' end,
      status = case when status = 'not_joined' then 'absent' when status <> 'joined' then status
                    when first_join > starts_at + make_interval(mins => teacher_late_minutes()) then 'late' else 'on_time' end
  where meet_status = 'joined' or status in ('joined', 'not_joined');
alter table teacher_class_attendance
  add constraint teacher_class_attendance_meet_status_check check (meet_status in ('on_time', 'late', 'not_seen')),
  add constraint teacher_class_attendance_status_check check (status in ('on_time', 'late', 'not_seen', 'absent'));
create index if not exists teacher_class_attendance_teacher_idx on teacher_class_attendance (teacher_id, starts_at);
create index if not exists teacher_class_attendance_starts_idx on teacher_class_attendance (starts_at);

alter table teacher_class_attendance enable row level security;
drop policy if exists meet_teacher_record_read on teacher_class_attendance;
create policy meet_teacher_record_read on teacher_class_attendance for select to authenticated
  using ((select is_staff()) or teacher_id = (select current_teacher_id()));
revoke all on teacher_class_attendance from anon, authenticated;
grant select on teacher_class_attendance to authenticated;
grant all on teacher_class_attendance to service_role;

create table if not exists teacher_attendance_changes (
  id bigint generated always as identity primary key,
  record_id bigint not null references teacher_class_attendance(id) on delete cascade,
  old_status text,
  new_status text not null,
  reason text not null check (length(reason) between 1 and 300),
  changed_by uuid references auth.users(id) on delete set null,
  changed_at timestamptz not null default now()
);
create index if not exists teacher_attendance_changes_record_idx on teacher_attendance_changes (record_id, changed_at);
-- History from the "joined only" version: joined becomes on_time (the time isn't known there), not_joined absent.
update teacher_attendance_changes
  set old_status = case old_status when 'joined' then 'on_time' when 'not_joined' then 'absent' else old_status end,
      new_status = case new_status when 'joined' then 'on_time' when 'not_joined' then 'absent' else new_status end
  where old_status in ('joined', 'not_joined') or new_status in ('joined', 'not_joined');
alter table teacher_attendance_changes enable row level security;
drop policy if exists meet_teacher_changes_read on teacher_attendance_changes;
create policy meet_teacher_changes_read on teacher_attendance_changes for select to authenticated
  using ((select is_staff())
         or record_id in (select id from teacher_class_attendance where teacher_id = (select current_teacher_id())));
revoke all on teacher_attendance_changes from anon, authenticated;
grant select on teacher_attendance_changes to authenticated;
grant all on teacher_attendance_changes to service_role;

-- ---------- 4. Saving what Meet said (the server only) ----------
-- p = { kind: 'batch' | 'extra', batch_id, class_date (UK date) | extra_class_id,
--       state, problem?, final, calls, unknown,
--       students: [{ id, first_join }]      the class's students Meet saw, with their first join,
--       teacher: { id, first_join, last_leave, minutes, drops } | null   the class's teacher, if Meet saw them,
--       replace?: true when the server has just asked Google afresh (Refresh from Meet, or after "This is…" or
--                 "Not them?"): the students list is then the whole truth, so a join time saved before for a student
--                 Meet no longer sees (a link that was taken away) is forgotten, and they go back to their own
--                 Join class press, or to "has not checked in". Otherwise the earliest join ever seen is kept. }
-- Returns { session_id, checked_in, taken_back }.
create or replace function save_meet_check(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  kind text := p->>'kind';
  state text := p->>'state';
  is_final boolean := coalesce((p->>'final')::boolean, false);
  unknown int := greatest(coalesce((p->>'unknown')::int, 0), 0);
  replace_all boolean := coalesce((p->>'replace')::boolean, false);
  seen_ids uuid[];
  d date;
  b batches;
  c extra_classes;
  slot time;
  sess uuid;
  starts timestamptz;
  late_after timestamptz;
  t jsonb := case when jsonb_typeof(p->'teacher') = 'object' then p->'teacher' end;
  t_id uuid;
  t_status text;
  s record;
  n_in int := 0;
  n_back int := 0;
  n int;
begin
  if state is null or state not in ('seen', 'no_call', 'no_room', 'error') then raise exception 'Unknown Meet state.'; end if;
  if jsonb_typeof(coalesce(p->'students', '[]'::jsonb)) <> 'array' then raise exception 'students must be a list.'; end if;
  select coalesce(array_agg(x.id), '{}') into seen_ids
  from jsonb_to_recordset(coalesce(p->'students', '[]'::jsonb)) as x(id uuid, first_join timestamptz)
  where x.id is not null and x.first_join is not null;

  if kind = 'batch' then
    d := (p->>'class_date')::date;
    select * into b from batches where id = (p->>'batch_id')::uuid;
    if b.id is null or d is null then raise exception 'Batch not found.'; end if;
    perform pg_advisory_xact_lock(hashtext('meet_check:' || b.id::text || ':' || d::text));
    select id, start_time into sess, slot from class_sessions where batch_id = b.id and class_date = d;
    slot := coalesce(slot, (select min(start_time) from batch_slots where batch_id = b.id and weekday = extract(isodow from d)::int));
    if slot is null then raise exception 'This batch has no class on that day.'; end if;
    starts := (d + slot) at time zone 'Europe/London';
    late_after := starts + make_interval(mins => (select late_minutes from class_window()));
    t_id := b.teacher_id;

    -- Meet saw the class's call: make that day's attendance if no one pressed Join class (everyone in the batch
    -- that day starts as "has not checked in", as with a first press).
    if state = 'seen' and sess is null then
      insert into class_sessions (batch_id, class_date, start_time, received_via)
      values (b.id, d, slot, 'other')
      on conflict (batch_id, class_date) do nothing
      returning id into sess;
      if sess is null then
        select id into sess from class_sessions where batch_id = b.id and class_date = d;
      end if;
      insert into attendance (session_id, student_id, status, source, updated_at)
      select sess, e.student_id, 'absent', 'auto', now()
      from enrolments e
      where e.batch_id = b.id and e.started_on <= d and (e.ended_on is null or e.ended_on >= d)
      on conflict (session_id, student_id) do nothing;
    end if;

    if sess is not null and state = 'seen' then
      -- Students Meet saw (only the batch's students that day). Their first join decides Present or Late, unless
      -- staff or the teacher saved a mark: then only the Meet time is added beside it.
      for s in
        select distinct on (x.id) x.id, x.first_join
        from jsonb_to_recordset(coalesce(p->'students', '[]'::jsonb)) as x(id uuid, first_join timestamptz)
        where x.id is not null and x.first_join is not null
          and exists (select 1 from enrolments e where e.batch_id = b.id and e.student_id = x.id
                      and e.started_on <= d and (e.ended_on is null or e.ended_on >= d))
        order by x.id, x.first_join
      loop
        insert into attendance as a (session_id, student_id, status, source, meet_joined_at, updated_at)
        values (sess, s.id, case when s.first_join > late_after then 'late'::attendance_status else 'present'::attendance_status end,
                'link', s.first_join, now())
        on conflict (session_id, student_id) do update set
          meet_joined_at = case when replace_all then excluded.meet_joined_at
                                else least(coalesce(a.meet_joined_at, excluded.meet_joined_at), excluded.meet_joined_at) end,
          status = case when a.source = 'staff' then a.status
                        when (case when replace_all then excluded.meet_joined_at
                                   else least(coalesce(a.meet_joined_at, excluded.meet_joined_at), excluded.meet_joined_at) end) > late_after
                          then 'late'::attendance_status else 'present'::attendance_status end,
          source = case when a.source = 'staff' then a.source else 'link'::attendance_source end,
          updated_at = case when a.source = 'staff' then a.updated_at else now() end;
        n_in := n_in + 1;
      end loop;

      -- Asked afresh: a join time saved before for a student Meet no longer sees is forgotten (a staff mark stays).
      if replace_all then
        update attendance a set meet_joined_at = null,
          status = case when a.source = 'staff' then a.status when a.joined_at is null then 'absent'::attendance_status
                        when a.joined_at > late_after then 'late'::attendance_status else 'present'::attendance_status end,
          source = case when a.source = 'staff' then a.source when a.joined_at is null then 'auto'::attendance_source
                        else 'link'::attendance_source end,
          updated_at = case when a.source = 'staff' then a.updated_at else now() end
        where a.session_id = sess and a.meet_joined_at is not null and not (a.student_id = any (seen_ids));
      end if;

      -- Final, and everyone in the call is known: a Join class press with no join in Meet doesn't count.
      if is_final and unknown = 0 then
        update attendance set status = 'absent', source = 'auto', updated_at = now()
        where session_id = sess and source = 'link' and meet_joined_at is null;
        get diagnostics n_back = row_count;
      end if;
    end if;

  elsif kind = 'extra' then
    select * into c from extra_classes where id = (p->>'extra_class_id')::uuid;
    if c.id is null then raise exception 'Extra class not found.'; end if;
    if c.cancelled_at is not null then raise exception 'This class was cancelled.'; end if;
    perform pg_advisory_xact_lock(hashtext('meet_check:' || c.id::text));
    starts := c.starts_at;
    late_after := starts + make_interval(mins => (select late_minutes from class_window()));
    t_id := c.teacher_id;

    if state = 'seen' then
      for s in
        select distinct on (x.id) x.id, x.first_join
        from jsonb_to_recordset(coalesce(p->'students', '[]'::jsonb)) as x(id uuid, first_join timestamptz)
        where x.id is not null and x.first_join is not null
          and exists (select 1 from extra_class_students es where es.extra_class_id = c.id and es.student_id = x.id)
        order by x.id, x.first_join
      loop
        update extra_class_students es set
          meet_joined_at = case when replace_all then s.first_join else least(coalesce(es.meet_joined_at, s.first_join), s.first_join) end,
          mark = case when es.mark_source = 'staff' then es.mark
                      when (case when replace_all then s.first_join
                                 else least(coalesce(es.meet_joined_at, s.first_join), s.first_join) end) > late_after
                        then 'late'::attendance_status else 'present'::attendance_status end,
          mark_source = case when es.mark_source = 'staff' then es.mark_source else 'link'::attendance_source end
        where es.extra_class_id = c.id and es.student_id = s.id;
        n_in := n_in + 1;
      end loop;
      if replace_all then
        update extra_class_students es set meet_joined_at = null,
          mark = case when es.mark_source = 'staff' then es.mark when es.joined_at is null then null
                      when es.joined_at > late_after then 'late'::attendance_status else 'present'::attendance_status end,
          mark_source = case when es.mark_source = 'staff' then es.mark_source when es.joined_at is null then null
                             else 'link'::attendance_source end
        where es.extra_class_id = c.id and es.meet_joined_at is not null and not (es.student_id = any (seen_ids));
      end if;
      if is_final and unknown = 0 then
        update extra_class_students set mark = null, mark_source = null
        where extra_class_id = c.id and mark_source = 'link' and meet_joined_at is null;
        get diagnostics n_back = row_count;
      end if;
    end if;
  else
    raise exception 'kind must be batch or extra.';
  end if;

  -- The teacher's record: when Meet saw them, or when the class is final and Meet saw the call without them.
  -- A record staff corrected keeps its status; the Meet times are still brought up to date.
  if t_id is not null and state = 'seen' and (t is not null or is_final) then
    if t is not null and (t->>'id')::uuid is distinct from t_id then raise exception 'That is not this class''s teacher.'; end if;
    t_status := case when t is null or t->>'first_join' is null then 'not_seen'
                     when (t->>'first_join')::timestamptz > starts + make_interval(mins => teacher_late_minutes()) then 'late'
                     else 'on_time' end;
    -- Make the row if there is none yet, then bring it up to date (one statement per kind: each has its own key).
    if kind = 'batch' then
      insert into teacher_class_attendance (batch_id, class_date, teacher_id, starts_at, meet_status, status)
      values (b.id, d, t_id, starts, t_status, t_status)
      on conflict (batch_id, class_date) do nothing;
    else
      insert into teacher_class_attendance (extra_class_id, teacher_id, starts_at, meet_status, status)
      values (c.id, t_id, starts, t_status, t_status)
      on conflict (extra_class_id) do nothing;
    end if;
    if kind = 'batch' then
      update teacher_class_attendance r set teacher_id = t_id, starts_at = starts,
        first_join = (t->>'first_join')::timestamptz, last_leave = (t->>'last_leave')::timestamptz,
        minutes = least(greatest((t->>'minutes')::int, 0), 1440), drops = greatest((t->>'drops')::int, 0),
        meet_status = t_status, status = case when r.source = 'staff' then r.status else t_status end, updated_at = now()
      where r.batch_id = b.id and r.class_date = d;
    else
      update teacher_class_attendance r set teacher_id = t_id, starts_at = starts,
        first_join = (t->>'first_join')::timestamptz, last_leave = (t->>'last_leave')::timestamptz,
        minutes = least(greatest((t->>'minutes')::int, 0), 1440), drops = greatest((t->>'drops')::int, 0),
        meet_status = t_status, status = case when r.source = 'staff' then r.status else t_status end, updated_at = now()
      where r.extra_class_id = c.id;
    end if;
  end if;

  -- When it was checked. Once final, a class stays final.
  if kind = 'batch' then
    insert into meet_checks as m (batch_id, class_date, state, problem, calls, unknown_guests, final, checked_at)
    values (b.id, d, state, left(p->>'problem', 300), greatest(coalesce((p->>'calls')::int, 0), 0), unknown, is_final, now())
    on conflict (batch_id, class_date) do update set state = excluded.state, problem = excluded.problem,
      calls = excluded.calls, unknown_guests = excluded.unknown_guests, final = m.final or excluded.final, checked_at = now();
  else
    insert into meet_checks as m (extra_class_id, state, problem, calls, unknown_guests, final, checked_at)
    values (c.id, state, left(p->>'problem', 300), greatest(coalesce((p->>'calls')::int, 0), 0), unknown, is_final, now())
    on conflict (extra_class_id) do update set state = excluded.state, problem = excluded.problem,
      calls = excluded.calls, unknown_guests = excluded.unknown_guests, final = m.final or excluded.final, checked_at = now();
  end if;

  return jsonb_build_object('session_id', sess, 'checked_in', n_in, 'taken_back', n_back);
end $$;

-- ---------- 5. Staff correct a teacher's record (with a reason) ----------
-- p_status: on_time, late or absent. Returns 1 when it changed, 0 when it was already that.
create or replace function correct_teacher_attendance(p_id bigint, p_status text, p_reason text) returns int
language plpgsql security definer set search_path = public as $$
declare
  r teacher_class_attendance;
  why text := left(nullif(trim(p_reason), ''), 300);
begin
  if not is_staff() then raise exception 'Only staff can correct a teacher''s attendance.'; end if;
  if p_status is null or p_status not in ('on_time', 'late', 'absent') then raise exception 'Choose On time, Late or Absent.'; end if;
  if why is null then raise exception 'Please give a reason for the change.'; end if;
  select * into r from teacher_class_attendance where id = p_id for update;
  if r.id is null then raise exception 'Teacher attendance not found.'; end if;
  if r.status = p_status and r.source = 'staff' then return 0; end if;
  update teacher_class_attendance set status = p_status, source = 'staff', reason = why,
    corrected_by = auth.uid(), corrected_at = now(), updated_at = now()
  where id = p_id;
  insert into teacher_attendance_changes (record_id, old_status, new_status, reason, changed_by)
  values (p_id, r.status, p_status, why, auth.uid());
  return 1;
end $$;

-- ---------- 6. Classes the server should still check with Meet (the catch-up; the server only) ----------
-- Classes from the last p_days that are over (the check-in time has ended), have a Meet room made by the app, and
-- aren't final yet; each at most once every 10 minutes. Oldest first, at most p_limit.
create or replace function meet_checks_due(p_days int default 7, p_limit int default 3)
returns table (kind text, batch_id uuid, class_date date, start_time time, extra_class_id uuid)
language sql stable security definer set search_path = public as $$
  with now_uk as (select (now() at time zone 'Europe/London') as t),
  weekly as (
    select 'batch'::text as kind, ec.batch_id, ec.class_date, coalesce(cs.start_time, ec.start_time) as start_time,
           null::uuid as extra_class_id, ((ec.class_date + ec.start_time) at time zone 'Europe/London') as starts
    from expected_classes(((select t from now_uk)::date - greatest(least(p_days, 31), 1)), (select t from now_uk)::date) ec
    join batches b on b.id = ec.batch_id and b.closed_on is null
    join batch_meet_rooms r on r.batch_id = ec.batch_id
    left join class_sessions cs on cs.id = ec.session_id
    left join meet_checks m on m.batch_id = ec.batch_id and m.class_date = ec.class_date
    where (ec.class_date + ec.start_time) + make_interval(mins => (select after_minutes from class_window())) < (select t from now_uk)
      and (m.id is null or (not m.final and m.checked_at < now() - interval '10 minutes'))
  ),
  extra as (
    select 'extra'::text, null::uuid, null::date, null::time, c.id, c.starts_at
    from extra_classes c
    left join meet_checks m on m.extra_class_id = c.id
    where c.cancelled_at is null and c.meet_space_name is not null
      and c.ends_at < now() and c.ends_at > now() - make_interval(days => greatest(least(p_days, 31), 1))
      and (m.id is null or (not m.final and m.checked_at < now() - interval '10 minutes'))
  )
  select q.kind, q.batch_id, q.class_date, q.start_time, q.extra_class_id
  from (
    select * from (select distinct on (w.batch_id, w.class_date) w.* from weekly w
                   order by w.batch_id, w.class_date, w.start_time) w1
    union all
    select * from extra
  ) q
  order by q.starts
  limit greatest(least(p_limit, 20), 1)
$$;

-- ---------- 7. Reading ----------
-- Teachers' records between two dates, for the Attendance page's Teachers tab. Staff see everyone (or one teacher);
-- a teacher sees only their own. Newest first.
create or replace function teacher_attendance_list(p_from date, p_to date, p_teacher uuid default null,
  p_limit int default 200, p_offset int default 0) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  staff_view boolean := is_staff();
  me uuid := current_teacher_id();
begin
  if not staff_view and me is null then raise exception 'Not allowed'; end if;
  if p_from is null or p_to is null or p_from > p_to then raise exception 'Choose the dates.'; end if;
  return (
    with rows as (
      select r.*, coalesce(b.code, x.code) as class_code, (r.extra_class_id is not null) as extra,
             t.first_name || ' ' || t.last_name as teacher,
             (r.starts_at at time zone 'Europe/London')::date as uk_date
      from teacher_class_attendance r
      join teachers t on t.id = r.teacher_id
      left join batches b on b.id = r.batch_id
      left join extra_classes x on x.id = r.extra_class_id
      where (r.starts_at at time zone 'Europe/London')::date between p_from and p_to
        and (case when staff_view then (p_teacher is null or r.teacher_id = p_teacher) else r.teacher_id = me end)
    )
    select jsonb_build_object(
      'total', (select count(*) from rows),
      'summary', jsonb_build_object(
        'on_time', (select count(*) from rows where status = 'on_time'),
        'late', (select count(*) from rows where status = 'late'),
        'not_seen', (select count(*) from rows where status = 'not_seen'),
        'absent', (select count(*) from rows where status = 'absent'),
        'minutes', coalesce((select sum(minutes) from rows), 0)),
      'rows', coalesce((
        select jsonb_agg(jsonb_build_object(
                 'id', q.id, 'date', q.uk_date, 'starts_at', q.starts_at, 'class_code', q.class_code, 'extra', q.extra,
                 'batch_id', q.batch_id, 'extra_class_id', q.extra_class_id, 'teacher_id', q.teacher_id, 'teacher', q.teacher,
                 'first_join', q.first_join, 'last_leave', q.last_leave, 'minutes', q.minutes, 'drops', q.drops,
                 'meet_status', q.meet_status, 'status', q.status, 'source', q.source, 'reason', q.reason,
                 'corrected_by', person_name(q.corrected_by), 'corrected_at', q.corrected_at)
               order by q.starts_at desc, q.id desc)
        from (select * from rows order by starts_at desc, id desc
              limit greatest(least(p_limit, 5000), 1) offset greatest(p_offset, 0)) q), '[]'::jsonb)));
end $$;

-- Classes Meet couldn't confirm, for the Attendance page's Needs attention tab: over, with a Meet room, and either
-- never checked, not final, Google couldn't be asked, or someone in the call was still unidentified when it ended.
-- Left out: a class whose marks were all saved by staff or the teacher (Meet no longer matters there), and a class
-- never checked from before the first check of all (classes from before this script ran). Staff see all; a teacher
-- their own classes.
create or replace function meet_attention(p_from date, p_to date) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  staff_view boolean := is_staff();
  me uuid := current_teacher_id();
  first_check date := coalesce((select min(checked_at) from meet_checks)::date, 'infinity'::date);
begin
  if not staff_view and me is null then raise exception 'Not allowed'; end if;
  if p_from is null or p_to is null or p_from > p_to then raise exception 'Choose the dates.'; end if;
  return coalesce((
    select jsonb_agg(to_jsonb(q) order by q.starts_at desc)
    from (
      select 'batch' as kind, ec.batch_id, null::uuid as extra_class_id, b.code, b.teacher_id, ec.class_date,
             ((ec.class_date + ec.start_time) at time zone 'Europe/London') as starts_at,
             case when m.id is null then 'not_checked' when m.state = 'error' then 'error'
                  when m.unknown_guests > 0 then 'unknown_guests' else 'not_final' end as why,
             m.problem, m.unknown_guests, m.checked_at
      from expected_classes(p_from, least(p_to, (now() at time zone 'Europe/London')::date)) ec
      join batches b on b.id = ec.batch_id
      join batch_meet_rooms r on r.batch_id = ec.batch_id
      left join meet_checks m on m.batch_id = ec.batch_id and m.class_date = ec.class_date
      where (ec.class_date + ec.start_time) + make_interval(mins => (select after_minutes from class_window()))
            < (now() at time zone 'Europe/London')
        and (staff_view or b.teacher_id = me)
        and (m.id is null or m.state = 'error' or not m.final or (m.state = 'seen' and m.unknown_guests > 0))
        and (m.id is not null or ec.class_date >= first_check)
        and (ec.session_id is null
             or exists (select 1 from attendance a where a.session_id = ec.session_id and a.source <> 'staff'))
      union all
      select 'extra', null, c.id, c.code, c.teacher_id, (c.starts_at at time zone 'Europe/London')::date, c.starts_at,
             case when m.id is null then 'not_checked' when m.state = 'error' then 'error'
                  when m.unknown_guests > 0 then 'unknown_guests' else 'not_final' end,
             m.problem, m.unknown_guests, m.checked_at
      from extra_classes c
      left join meet_checks m on m.extra_class_id = c.id
      where c.cancelled_at is null and c.meet_space_name is not null and c.ends_at < now()
        and (c.starts_at at time zone 'Europe/London')::date between p_from and p_to
        and (staff_view or c.teacher_id = me)
        and (m.id is null or m.state = 'error' or not m.final or (m.state = 'seen' and m.unknown_guests > 0))
        and (m.id is not null or (c.starts_at at time zone 'Europe/London')::date >= first_check)
        and exists (select 1 from extra_class_students es where es.extra_class_id = c.id
                    and es.mark_source is distinct from 'staff')
      limit 500
    ) q), '[]'::jsonb);
end $$;

-- ---------- 8. Who can run what ----------
revoke execute on function teacher_late_minutes(), save_meet_check(jsonb), correct_teacher_attendance(bigint, text, text),
  meet_checks_due(int, int), teacher_attendance_list(date, date, uuid, int, int), meet_attention(date, date)
  from public, anon;
-- Supabase gives every new function to signed-in users by default, so the two server-only ones are taken back.
revoke execute on function save_meet_check(jsonb), meet_checks_due(int, int) from authenticated;
grant execute on function teacher_late_minutes(), correct_teacher_attendance(bigint, text, text),
  teacher_attendance_list(date, date, uuid, int, int), meet_attention(date, date) to authenticated;
grant execute on function teacher_late_minutes(), save_meet_check(jsonb), correct_teacher_attendance(bigint, text, text),
  meet_checks_due(int, int), teacher_attendance_list(date, date, uuid, int, int), meet_attention(date, date) to service_role;
