-- Extra classes: one-off classes on a set date for one or more students (catch-ups, extra practice, exam prep).
-- Design: "Extra classes for one student: design" (Claude Doc, https://claude.ai/artifact/8yA3BPgSV9o9criJHp9sBN),
-- decisions of 14 Nov 2026. Help guide 24.
--
--  1. extra_classes: subject, teacher, start and length (UK time), type, note, optional batch, its own Meet room,
--     cancelled (who asked, why), and a version number so two people can't overwrite each other's change. The
--     version also goes up when a student is added or taken off, or their missed class changes (not for marks).
--  2. extra_class_students: who is on it, with each student's mark (Present / Late / Absent), a portal check-in,
--     and optionally the batch class they missed (a catch-up).
--  3. extra_class_events: the history. Every change is written by the database itself (triggers), so it holds for
--     the app, scripts and the SQL Editor alike. It is append-only for normal use: updates and deletes are refused,
--     except by supabase/clear_all_people_data.sql (and a database owner can always remove the protection).
--     Extra classes are never deleted either, only cancelled.
--  4. Clash rules (in the database, checked under a lock so two saves at the same moment can't both slip through):
--       refused: the teacher has another extra class at an overlapping time; the teacher has a weekly batch class
--                on that weekday at the same start time (the batch rule); a student has another extra class at an
--                overlapping time; a student or teacher who has left; a time in the past (except "Record a past
--                extra class").
--       warning (staff tick "Create anyway"): the teacher or a student has a weekly batch class that overlaps
--                (weekly classes are taken as 60 minutes); the teacher is on leave.
--       the other way round: a batch class time is refused when it starts during one of the teacher's upcoming
--                extra classes on that weekday (check_teacher_times, replaced in section 4).
--  5. Who can do what: staff book, change, cancel and restore; staff and the class's teacher take the register;
--     a student or family login checks in at class time. Teachers and students read only through the functions
--     below, which check who is asking. Staff can also read the tables directly.
--  6. A student who leaves (status Left): their upcoming extra classes are cancelled, or, where other active
--     students are on the class, only they are taken off it.
--  Statuses are worked out, not stored (apart from Cancelled): Upcoming, Live now, To mark, Done, No-show.
--  Extra classes are not part of the weekly attendance figures (attendance_totals and the Attendance page).
--
-- Run after 20261114000001_meet_rooms.sql. Staging first; on Production at go-live. Safe to run twice.

-- 1. Tables -----------------------------------------------------------------------------------------------------
do $$
begin
  if not exists (select 1 from pg_type where typname = 'extra_class_kind') then
    create type extra_class_kind as enum ('catch_up', 'extra_practice', 'exam_prep', 'other');
  end if;
  if not exists (select 1 from pg_type where typname = 'extra_cancel_asked_by') then
    create type extra_cancel_asked_by as enum ('family', 'teacher', 'office');
  end if;
end $$;

create sequence if not exists extra_class_code_seq;

create table if not exists extra_classes (
  id uuid primary key default gen_random_uuid(),
  code text not null unique default ('X-' || lpad(nextval('extra_class_code_seq')::text, 3, '0')),
  subject_id text not null references subjects(id),
  teacher_id uuid not null references teachers(id),
  starts_at timestamptz not null,
  length_minutes smallint not null check (length_minutes between 15 and 180 and length_minutes % 5 = 0),
  ends_at timestamptz not null,                 -- always starts_at + length (set by extra_classes_stamp)
  kind extra_class_kind not null default 'catch_up',
  note text check (note is null or length(note) <= 500),
  note_for_family boolean not null default false,
  batch_id uuid references batches(id) on delete set null,   -- for context only (the student's batch)
  recorded_after boolean not null default false,             -- "Record a past extra class"
  meet_space_name text unique check (meet_space_name is null or meet_space_name ~ '^spaces/[A-Za-z0-9_-]{1,128}$'),
  meeting_uri text check (meeting_uri is null or meeting_uri ~ '^https://meet\.google\.com/[a-z0-9-]{1,64}$'),
  uri_checked_at timestamptz,
  cancelled_at timestamptz,
  cancelled_by uuid references auth.users(id) on delete set null,
  cancel_asked_by extra_cancel_asked_by,
  cancel_reason text check (cancel_reason is null or length(cancel_reason) <= 300),
  version int not null default 1,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint extra_classes_cancelled check ((cancelled_at is null) = (cancel_asked_by is null))
);
create index if not exists extra_classes_starts_idx on extra_classes (starts_at);
create index if not exists extra_classes_teacher_idx on extra_classes (teacher_id, starts_at);

create table if not exists extra_class_students (
  extra_class_id uuid not null references extra_classes(id) on delete cascade,
  student_id uuid not null references students(id) on delete cascade,
  missed_session_id uuid references class_sessions(id) on delete set null,   -- the batch class this makes up
  mark attendance_status,                       -- null: not marked yet
  mark_source attendance_source,                -- 'link': portal check-in, 'staff': saved on the register
  joined_at timestamptz,                        -- first portal check-in
  marked_by uuid references auth.users(id) on delete set null,
  marked_at timestamptz,
  added_at timestamptz not null default now(),
  primary key (extra_class_id, student_id),
  constraint extra_class_students_mark check ((mark is null) = (mark_source is null))
);
create index if not exists extra_class_students_student_idx on extra_class_students (student_id);
create index if not exists extra_class_students_missed_idx on extra_class_students (missed_session_id) where missed_session_id is not null;

create table if not exists extra_class_events (
  id bigint generated always as identity primary key,
  extra_class_id uuid not null references extra_classes(id) on delete cascade,
  student_id uuid references students(id) on delete set null,
  event text not null check (event in ('booked', 'recorded', 'rescheduled', 'teacher_changed', 'details_changed',
    'student_added', 'student_removed', 'cancelled', 'restored', 'clash_overridden', 'meet_room', 'check_in', 'mark')),
  detail jsonb not null default '{}'::jsonb,
  reason text check (reason is null or length(reason) <= 300),
  done_by uuid references auth.users(id) on delete set null,   -- null: the app's server or a script
  done_at timestamptz not null default now()
);
create index if not exists extra_class_events_class_idx on extra_class_events (extra_class_id, done_at);
create index if not exists extra_class_events_at_idx on extra_class_events (done_at);

-- Staff read the tables; nobody signed in writes them directly (only through the functions below).
alter table extra_classes enable row level security;
alter table extra_class_students enable row level security;
alter table extra_class_events enable row level security;
drop policy if exists extra_classes_staff_read on extra_classes;
create policy extra_classes_staff_read on extra_classes for select to authenticated using ((select is_staff()));
drop policy if exists extra_class_students_staff_read on extra_class_students;
create policy extra_class_students_staff_read on extra_class_students for select to authenticated using ((select is_staff()));
drop policy if exists extra_class_events_staff_read on extra_class_events;
create policy extra_class_events_staff_read on extra_class_events for select to authenticated using ((select is_staff()));
revoke all on extra_classes, extra_class_students, extra_class_events from anon, authenticated;
grant select on extra_classes, extra_class_students, extra_class_events to authenticated;
grant all on extra_classes, extra_class_students, extra_class_events to service_role;
revoke all on sequence extra_class_code_seq from anon, authenticated;

-- 2. Small helpers ----------------------------------------------------------------------------------------------
-- A UK date and time as a moment (summer time is handled by the date).
create or replace function extra_start_at(p_date date, p_time time) returns timestamptz
language sql stable set search_path = public as $$
  select (p_date + p_time) at time zone 'Europe/London'
$$;

-- "Mon 17 Nov 16:30–17:15" in UK time.
create or replace function extra_when(p_start timestamptz, p_end timestamptz) returns text
language sql stable set search_path = public as $$
  select to_char(p_start at time zone 'Europe/London', 'Dy FMDD Mon HH24:MI') || '–' ||
         to_char(p_end at time zone 'Europe/London', 'HH24:MI')
$$;

-- The name of a staff member or teacher login, for the history and the register.
create or replace function extra_person_name(p_user uuid) returns text
language sql stable security definer set search_path = public as $$
  select coalesce((select full_name from staff where id = p_user),
                  (select concat_ws(' ', first_name, last_name) from teachers where auth_user_id = p_user))
$$;

create or replace function extra_student_name(p_student uuid) returns text
language sql stable security definer set search_path = public as $$
  select concat_ws(' ', first_name, last_name) from students where id = p_student
$$;

create or replace function extra_teacher_name(p_teacher uuid) returns text
language sql stable security definer set search_path = public as $$
  select concat_ws(' ', first_name, last_name) from teachers where id = p_teacher
$$;

-- The status of one extra class, worked out from the time and the register.
create or replace function extra_class_status(p_id uuid) returns text
language sql stable security definer set search_path = public as $$
  select case
    when c.cancelled_at is not null then 'cancelled'
    when now() < c.starts_at - make_interval(mins => (select before_minutes from class_window())) then 'upcoming'
    when now() <= c.ends_at then 'live'
    when exists (select 1 from extra_class_students s where s.extra_class_id = c.id and s.mark_source is distinct from 'staff') then 'to_mark'
    when not exists (select 1 from extra_class_students s where s.extra_class_id = c.id and s.mark <> 'absent') then 'no_show'
    else 'done' end
  from extra_classes c where c.id = p_id
$$;

-- 3. Keeping the row right, and the history -----------------------------------------------------------------------
-- End time, version and the change time are filled in by the database. Who made it and when can't be changed.
-- The version goes up by one for a change to the fields below, or when extra_bump() asks for it.
create or replace function extra_classes_stamp() returns trigger
language plpgsql set search_path = public as $$
begin
  new.ends_at := new.starts_at + make_interval(mins => new.length_minutes);
  if tg_op = 'UPDATE' then
    new.created_at := old.created_at;
    new.created_by := old.created_by;
    new.code := old.code;
    if (new.subject_id, new.teacher_id, new.starts_at, new.length_minutes, new.kind, new.note, new.note_for_family,
        new.batch_id, new.cancelled_at, new.cancel_asked_by, new.cancel_reason, new.meet_space_name)
       is distinct from
       (old.subject_id, old.teacher_id, old.starts_at, old.length_minutes, old.kind, old.note, old.note_for_family,
        old.batch_id, old.cancelled_at, old.cancel_asked_by, old.cancel_reason, old.meet_space_name)
       or new.version > old.version then   -- extra_bump(): the students on the class changed
      new.version := old.version + 1;
      new.updated_at := now();
    else
      new.version := old.version;
    end if;
  else
    new.version := 1;
    new.created_by := coalesce(new.created_by, auth.uid());
  end if;
  return new;
end $$;
drop trigger if exists extra_classes_stamp on extra_classes;
create trigger extra_classes_stamp before insert or update on extra_classes
  for each row execute function extra_classes_stamp();

-- Extra classes and their history are never deleted by hand (cancel instead). Deletes that follow from deleting
-- a student or the class (on delete cascade) are allowed, and so is supabase/clear_all_people_data.sql.
create or replace function extra_no_delete() returns trigger
language plpgsql set search_path = public as $$
begin
  if pg_trigger_depth() = 1 and coalesce(current_setting('pm.clearing_data', true), '') <> 'yes' then
    if tg_table_name = 'extra_class_events' then
      raise exception 'The extra class history can''t be changed or deleted.';
    end if;
    raise exception 'Extra classes can''t be deleted. Cancel the class instead.';
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;
drop trigger if exists extra_classes_no_delete on extra_classes;
create trigger extra_classes_no_delete before delete on extra_classes
  for each row execute function extra_no_delete();
drop trigger if exists extra_class_events_no_change on extra_class_events;
create trigger extra_class_events_no_change before update or delete on extra_class_events
  for each row execute function extra_no_delete();

-- The history. The reason for a change comes from the setting pm.extra_reason (set by the functions below).
create or replace function extra_log(p_class uuid, p_student uuid, p_event text, p_detail jsonb) returns void
language sql security definer set search_path = public as $$
  insert into extra_class_events (extra_class_id, student_id, event, detail, reason, done_by)
  values (p_class, p_student, p_event, coalesce(p_detail, '{}'::jsonb),
          left(nullif(trim(coalesce(current_setting('pm.extra_reason', true), '')), ''), 300), auth.uid())
$$;

create or replace function extra_classes_log() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    perform extra_log(new.id, null, case when new.recorded_after then 'recorded' else 'booked' end, jsonb_build_object(
      'starts_at', new.starts_at, 'length_minutes', new.length_minutes, 'subject_id', new.subject_id,
      'teacher', jsonb_build_object('id', new.teacher_id, 'name', extra_teacher_name(new.teacher_id)),
      'kind', new.kind, 'note', new.note));
    return null;
  end if;
  if (new.starts_at, new.length_minutes) is distinct from (old.starts_at, old.length_minutes) then
    perform extra_log(new.id, null, 'rescheduled', jsonb_build_object(
      'from', jsonb_build_object('starts_at', old.starts_at, 'length_minutes', old.length_minutes),
      'to', jsonb_build_object('starts_at', new.starts_at, 'length_minutes', new.length_minutes)));
  end if;
  if new.teacher_id is distinct from old.teacher_id then
    perform extra_log(new.id, null, 'teacher_changed', jsonb_build_object(
      'from', jsonb_build_object('id', old.teacher_id, 'name', extra_teacher_name(old.teacher_id)),
      'to', jsonb_build_object('id', new.teacher_id, 'name', extra_teacher_name(new.teacher_id))));
  end if;
  if (new.subject_id, new.kind, new.note, new.note_for_family, new.batch_id)
     is distinct from (old.subject_id, old.kind, old.note, old.note_for_family, old.batch_id) then
    perform extra_log(new.id, null, 'details_changed', jsonb_build_object(
      'from', jsonb_strip_nulls(jsonb_build_object(
        'subject_id', case when new.subject_id is distinct from old.subject_id then old.subject_id end,
        'kind', case when new.kind is distinct from old.kind then old.kind end,
        'note', case when new.note is distinct from old.note then coalesce(old.note, '') end,
        'note_for_family', case when new.note_for_family is distinct from old.note_for_family then old.note_for_family end,
        'batch_id', case when new.batch_id is distinct from old.batch_id then old.batch_id end)),
      'to', jsonb_strip_nulls(jsonb_build_object(
        'subject_id', case when new.subject_id is distinct from old.subject_id then new.subject_id end,
        'kind', case when new.kind is distinct from old.kind then new.kind end,
        'note', case when new.note is distinct from old.note then coalesce(new.note, '') end,
        'note_for_family', case when new.note_for_family is distinct from old.note_for_family then new.note_for_family end,
        'batch_id', case when new.batch_id is distinct from old.batch_id then new.batch_id end))));
  end if;
  if old.cancelled_at is null and new.cancelled_at is not null then
    insert into extra_class_events (extra_class_id, event, detail, reason, done_by)
    values (new.id, 'cancelled', jsonb_build_object('asked_by', new.cancel_asked_by), new.cancel_reason, auth.uid());
  elsif old.cancelled_at is not null and new.cancelled_at is null then
    perform extra_log(new.id, null, 'restored', jsonb_build_object(
      'was_cancelled_at', old.cancelled_at, 'asked_by', old.cancel_asked_by, 'reason', old.cancel_reason));
  end if;
  if new.meet_space_name is distinct from old.meet_space_name then
    perform extra_log(new.id, null, 'meet_room', jsonb_build_object('made', new.meet_space_name is not null,
      'replaced', old.meet_space_name is not null));
  end if;
  return null;
end $$;
drop trigger if exists extra_classes_log on extra_classes;
create trigger extra_classes_log after insert or update on extra_classes
  for each row execute function extra_classes_log();

-- A change to who is on the class (or a student's missed class) raises the class's version, so a form opened
-- before it can't save over it. Marks and check-ins don't.
create or replace function extra_bump(p_class uuid) returns void
language sql security definer set search_path = public as $$
  update extra_classes set version = version + 1 where id = p_class
$$;

create or replace function extra_class_students_log() returns trigger
language plpgsql security definer set search_path = public as $$
declare booked_now boolean;
begin
  if tg_op = 'DELETE' then
    -- Skipped when the student or the whole class is being deleted (nothing left to write the history against).
    if exists (select 1 from extra_classes where id = old.extra_class_id)
       and exists (select 1 from students where id = old.student_id) then
      perform extra_log(old.extra_class_id, old.student_id, 'student_removed',
                        jsonb_build_object('name', extra_student_name(old.student_id), 'mark', old.mark));
    end if;
    if exists (select 1 from extra_classes where id = old.extra_class_id) then perform extra_bump(old.extra_class_id); end if;
    return null;
  end if;
  if tg_op = 'INSERT' then
    -- Students booked together with the class are already in its "booked" entry.
    select created_at = now() into booked_now from extra_classes where id = new.extra_class_id;
    if not coalesce(booked_now, false) then
      perform extra_log(new.extra_class_id, new.student_id, 'student_added',
                        jsonb_build_object('name', extra_student_name(new.student_id)));
      perform extra_bump(new.extra_class_id);
    end if;
    return null;
  end if;
  if new.mark_source = 'staff' and (old.mark is distinct from new.mark or old.mark_source is distinct from 'staff') then
    perform extra_log(new.extra_class_id, new.student_id, 'mark', jsonb_build_object(
      'from', old.mark, 'from_source', old.mark_source, 'to', new.mark));
  elsif new.mark_source = 'link' and old.mark_source is null then
    perform extra_log(new.extra_class_id, new.student_id, 'check_in', jsonb_build_object(
      'mark', new.mark, 'at', new.joined_at));
  end if;
  if new.missed_session_id is distinct from old.missed_session_id then
    perform extra_log(new.extra_class_id, new.student_id, 'details_changed', jsonb_build_object(
      'from', jsonb_build_object('missed_session_id', old.missed_session_id),
      'to', jsonb_build_object('missed_session_id', new.missed_session_id)));
    perform extra_bump(new.extra_class_id);
  end if;
  return null;
end $$;
drop trigger if exists extra_class_students_log on extra_class_students;
create trigger extra_class_students_log after insert or update or delete on extra_class_students
  for each row execute function extra_class_students_log();

-- 4. The clash rules -------------------------------------------------------------------------------------------
-- Every problem with a proposed time: kind 'error' (refused) or 'warning' (staff may tick "Create anyway").
-- p_id is the class being changed (so it doesn't clash with itself), or null for a new one.
create or replace function extra_class_problems(p_id uuid, p_teacher uuid, p_starts timestamptz, p_length int,
                                                p_students uuid[])
returns table (kind text, message text)
language plpgsql stable security definer set search_path = public as $$
declare
  p_ends timestamptz := p_starts + make_interval(mins => p_length);
  d date := (p_starts at time zone 'Europe/London')::date;
  t_start time := (p_starts at time zone 'Europe/London')::time;
  t record;
  r record;
begin
  select id, concat_ws(' ', first_name, last_name) as name, status into t from teachers where id = p_teacher;
  if t.id is null then
    kind := 'error'; message := 'Choose a teacher.'; return next; return;
  end if;
  if t.status = 'left' then
    kind := 'error'; message := t.name || ' has left Pencil Maths. Choose another teacher.'; return next;
  elsif t.status = 'on_leave' then
    kind := 'warning'; message := t.name || ' is marked as on leave.'; return next;
  end if;

  -- The teacher's other extra classes that overlap.
  for r in
    select c.code, c.starts_at, c.ends_at,
           (select string_agg(extra_student_name(s.student_id), ', ' order by 1) from extra_class_students s
            where s.extra_class_id = c.id) as who
    from extra_classes c
    where c.teacher_id = p_teacher and c.cancelled_at is null and c.id is distinct from p_id
      and c.starts_at < p_ends and c.ends_at > p_starts
    order by c.starts_at
  loop
    kind := 'error';
    message := format('%s already has extra class %s%s on %s. Choose another time or another teacher.',
                      t.name, r.code, coalesce(' (' || r.who || ')', ''), extra_when(r.starts_at, r.ends_at));
    return next;
  end loop;

  -- The teacher's weekly batch classes on that weekday: the same start time is refused, an overlap is a warning.
  for r in
    select b.code, bs.start_time
    from batch_slots bs join batches b on b.id = bs.batch_id
    where b.teacher_id = p_teacher and b.closed_on is null and b.started_on <= d
      and bs.weekday = extract(isodow from d)::int
      and extra_start_at(d, bs.start_time) < p_ends
      and extra_start_at(d, bs.start_time) + interval '60 minutes' > p_starts
    order by bs.start_time
  loop
    if r.start_time = t_start then
      kind := 'error';
      message := format('%s teaches %s every %s at %s. Choose another time or another teacher.',
                        t.name, r.code, trim(to_char(d, 'Day')), to_char(r.start_time, 'HH24:MI'));
    else
      kind := 'warning';
      message := format('%s teaches %s on %ss at %s, which overlaps this class.',
                        t.name, r.code, trim(to_char(d, 'Day')), to_char(r.start_time, 'HH24:MI'));
    end if;
    return next;
  end loop;

  -- Each student: has left, another extra class that overlaps, or their own weekly class at that time.
  for r in
    select s.id, concat_ws(' ', s.first_name, s.last_name) as name, s.status
    from students s where s.id = any(p_students) order by s.first_name, s.last_name
  loop
    if r.status = 'left' then
      kind := 'error'; message := r.name || ' has left Pencil Maths.'; return next;
    end if;
  end loop;

  for r in
    select extra_student_name(s.student_id) as name, c.code, c.starts_at, c.ends_at
    from extra_class_students s join extra_classes c on c.id = s.extra_class_id
    where s.student_id = any(p_students) and c.cancelled_at is null and c.id is distinct from p_id
      and c.starts_at < p_ends and c.ends_at > p_starts
    order by 1, c.starts_at
  loop
    kind := 'error';
    message := format('%s already has extra class %s on %s.', r.name, r.code, extra_when(r.starts_at, r.ends_at));
    return next;
  end loop;

  for r in
    select extra_student_name(e.student_id) as name, b.code, bs.start_time
    from enrolments e
    join batches b on b.id = e.batch_id and b.closed_on is null
    join batch_slots bs on bs.batch_id = b.id and bs.weekday = extract(isodow from d)::int
    where e.student_id = any(p_students) and e.ended_on is null and e.started_on <= d
      and extra_start_at(d, bs.start_time) < p_ends
      and extra_start_at(d, bs.start_time) + interval '60 minutes' > p_starts
    order by 1, bs.start_time
  loop
    kind := 'warning';
    message := format('%s has their %s class on %ss at %s.', r.name, r.code, trim(to_char(d, 'Day')),
                      to_char(r.start_time, 'HH24:MI'));
    return next;
  end loop;
end $$;

-- The batch class-time check (20261105000001_teacher_time_clash.sql), now also the other way round: a weekly class
-- time is refused when it starts during one of the teacher's upcoming extra classes on that weekday (from the
-- batch's start date). Same lock as before, so a batch save and an extra class booking wait for each other.
-- Runs for the batch form, Bulk import and the SQL Editor alike (the triggers on batch_slots and batches).
create or replace function check_teacher_times(p_batch uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  b record;
  c record;
begin
  select id, teacher_id, closed_on, started_on into b from batches where id = p_batch;
  if b.id is null or b.closed_on is not null then return; end if;
  -- One check at a time per teacher, so two saves at the same moment can't both slip through.
  perform pg_advisory_xact_lock(hashtext('teacher_times:' || b.teacher_id::text));

  select mine.weekday, mine.start_time, ob.code as their_code,
         t.first_name || coalesce(' ' || nullif(t.last_name, ''), '') as teacher
    into c
  from batch_slots mine
  join batch_slots other on other.weekday = mine.weekday and other.start_time = mine.start_time
   and other.batch_id <> mine.batch_id
  join batches ob on ob.id = other.batch_id and ob.teacher_id = b.teacher_id and ob.closed_on is null
  join teachers t on t.id = b.teacher_id
  where mine.batch_id = b.id
  order by mine.weekday, mine.start_time
  limit 1;
  if c.weekday is not null then
    raise exception '% already teaches % on % at %. Choose another time or another teacher.',
      c.teacher, c.their_code, weekday_name(c.weekday), to_char(c.start_time, 'HH24:MI');
  end if;

  select mine.weekday, mine.start_time, x.code, x.starts_at, x.ends_at,
         t.first_name || coalesce(' ' || nullif(t.last_name, ''), '') as teacher
    into c
  from batch_slots mine
  join extra_classes x on x.teacher_id = b.teacher_id and x.cancelled_at is null and x.starts_at > now()
   and extract(isodow from x.starts_at at time zone 'Europe/London')::int = mine.weekday
   and (x.starts_at at time zone 'Europe/London')::date >= coalesce(b.started_on, '-infinity'::date)
   and mine.start_time >= (x.starts_at at time zone 'Europe/London')::time
   and mine.start_time < (x.ends_at at time zone 'Europe/London')::time
  join teachers t on t.id = b.teacher_id
  where mine.batch_id = b.id
  order by x.starts_at
  limit 1;
  if c.code is not null then
    raise exception '% has extra class % on %, so a % class at % would start during it. Choose another time, or move the extra class first.',
      c.teacher, c.code, extra_when(c.starts_at, c.ends_at), weekday_name(c.weekday), to_char(c.start_time, 'HH24:MI');
  end if;
end $$;
revoke execute on function check_teacher_times(uuid) from public, anon, authenticated;

-- One check at a time for the same teacher or student. The teacher lock is the same one the batch clash check
-- (check_teacher_times) takes, so a batch time and an extra class can't be saved into the same slot at once.
create or replace function extra_lock(p_teacher uuid, p_students uuid[]) returns void
language plpgsql security definer set search_path = public as $$
declare s uuid;
begin
  perform pg_advisory_xact_lock(hashtext('teacher_times:' || p_teacher::text));
  for s in select distinct x from unnest(p_students) x order by 1 loop
    perform pg_advisory_xact_lock(hashtext('extra_student:' || s::text));
  end loop;
end $$;

-- 5. For the booking form: the problems with a time, before saving --------------------------------------------
-- p = { id?, teacher_id, class_date, start_time, length_minutes, students: [uuid, ...] }
-- Returns { errors: [text], warnings: [text] }. Staff only.
create or replace function extra_class_check(p jsonb) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  starts timestamptz;
  ids uuid[];
begin
  if not is_staff() then raise exception 'Only staff can book extra classes.'; end if;
  if nullif(p->>'class_date', '') is null or nullif(p->>'start_time', '') is null then
    return jsonb_build_object('errors', '[]'::jsonb, 'warnings', '[]'::jsonb);
  end if;
  starts := extra_start_at((p->>'class_date')::date, (p->>'start_time')::time);
  select coalesce(array_agg(distinct x::uuid), '{}') into ids
  from jsonb_array_elements_text(coalesce(p->'students', '[]'::jsonb)) x;
  return (
    select jsonb_build_object(
      'errors', coalesce(jsonb_agg(message) filter (where kind = 'error'), '[]'::jsonb),
      'warnings', coalesce(jsonb_agg(message) filter (where kind = 'warning'), '[]'::jsonb))
    from extra_class_problems(nullif(p->>'id', '')::uuid, nullif(p->>'teacher_id', '')::uuid, starts,
                              coalesce(nullif(p->>'length_minutes', '')::int, 60), ids));
end $$;

-- 6. Book or change an extra class (staff), all in one go ----------------------------------------------------------
-- p = { id?, version? (needed to change one), subject_id, teacher_id, class_date, start_time, length_minutes,
--       kind, note?, note_for_family?, batch_id?, recorded? (a past class), override? ("Create anyway"), reason?,
--       students: [{ student_id, missed_session_id? }, ...] }
-- Returns { id, code, version }.
create or replace function save_extra_class(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  cid uuid := nullif(p->>'id', '')::uuid;
  old extra_classes;
  starts timestamptz;
  len int := nullif(p->>'length_minutes', '')::int;
  tid uuid := nullif(p->>'teacher_id', '')::uuid;
  subj text := nullif(p->>'subject_id', '');
  recorded boolean := coalesce((p->>'recorded')::boolean, false);
  reason text := nullif(trim(coalesce(p->>'reason', '')), '');
  ids uuid[];
  errs text;
  warns jsonb;
  st record;
  res extra_classes;
  time_change boolean;
begin
  if not is_staff() then raise exception 'Only staff can create or change extra classes.'; end if;
  if nullif(p->>'class_date', '') is null or nullif(p->>'start_time', '') is null then
    raise exception 'Choose the date and the start time.';
  end if;
  starts := extra_start_at((p->>'class_date')::date, (p->>'start_time')::time);
  if len is null or len not between 15 and 180 or len % 5 <> 0 then raise exception 'Choose how long the class is.'; end if;
  if subj is null or not exists (select 1 from subjects where id = subj) then raise exception 'Choose a subject.'; end if;
  if tid is null then raise exception 'Choose a teacher.'; end if;
  if coalesce(p->>'kind', '') not in ('catch_up', 'extra_practice', 'exam_prep', 'other') then
    raise exception 'Choose the type of class.';
  end if;
  if length(p->>'note') > 500 then raise exception 'Keep the note under 500 characters.'; end if;
  if length(reason) > 300 then raise exception 'Keep the reason under 300 characters.'; end if;
  if jsonb_typeof(p->'students') is distinct from 'array' or jsonb_array_length(p->'students') = 0 then
    raise exception 'Choose at least one student.';
  end if;
  select array_agg(distinct (x->>'student_id')::uuid order by (x->>'student_id')::uuid) into ids from jsonb_array_elements(p->'students') x;
  if exists (select 1 from unnest(ids) i where not exists (select 1 from students s where s.id = i)) then
    raise exception 'One of the students was not found.';
  end if;
  -- Each student must be studying that subject now.
  for st in
    select extra_student_name(i) as name from unnest(ids) i
    where not exists (select 1 from enrolments e where e.student_id = i and e.subject_id = subj and e.ended_on is null)
  loop
    raise exception '% isn''t enrolled in %.', st.name, (select name from subjects where id = subj);
  end loop;
  -- A catch-up must point at a class that student missed.
  for st in
    select extra_student_name((x->>'student_id')::uuid) as name from jsonb_array_elements(p->'students') x
    where nullif(x->>'missed_session_id', '') is not null
      and not exists (select 1 from attendance a where a.session_id = (x->>'missed_session_id')::uuid
                        and a.student_id = (x->>'student_id')::uuid and a.status = 'absent')
  loop
    raise exception 'The missed class chosen for % isn''t one of their absences.', st.name;
  end loop;
  if nullif(p->>'batch_id', '') is not null
     and not exists (select 1 from batches where id = (p->>'batch_id')::uuid and subject_id = subj) then
    raise exception 'The batch chosen is not for this subject.';
  end if;

  if cid is not null then
    select * into old from extra_classes where id = cid for update;
    if old.id is null then raise exception 'Extra class not found.'; end if;
    if nullif(p->>'version', '') is null or (p->>'version')::int <> old.version then
      raise exception '% changed this class at %. Reload the page to see the change, then try again.',
        coalesce((select extra_person_name(done_by) from extra_class_events where extra_class_id = cid
                  order by done_at desc, id desc limit 1), 'Someone'),
        to_char(old.updated_at at time zone 'Europe/London', 'HH24:MI');
    end if;
    if old.cancelled_at is not null then raise exception 'This class is cancelled. Restore it first.'; end if;
    recorded := old.recorded_after;
    time_change := (starts, len, tid) is distinct from (old.starts_at, old.length_minutes, old.teacher_id)
                   or ids is distinct from (select array_agg(student_id order by student_id) from extra_class_students
                                            where extra_class_id = cid);
    if time_change and old.starts_at <= now() then
      raise exception 'This class has already started, so its time, teacher and students can''t be changed.';
    end if;
    if (starts, len) is distinct from (old.starts_at, old.length_minutes) and reason is null then
      raise exception 'Give a reason for moving this class.';
    end if;
    if tid is distinct from old.teacher_id and reason is null then
      raise exception 'Give a reason for changing the teacher.';
    end if;
  else
    time_change := true;
  end if;

  -- The time: in the future, or for a past class one that has finished.
  if time_change then
    if recorded then
      if starts + make_interval(mins => len) > now() then
        raise exception 'A past extra class must have finished already. Use Book extra class for one still to come.';
      end if;
    elsif starts <= now() then
      raise exception 'That time has passed. Use Record a past extra class for a class that already happened.';
    end if;
  end if;

  perform extra_lock(tid, ids);
  if time_change then
    select string_agg(message, ' ') filter (where kind = 'error'),
           coalesce(jsonb_agg(message) filter (where kind = 'warning'), '[]'::jsonb)
      into errs, warns
    from extra_class_problems(cid, tid, starts, len, ids);
    if errs is not null then raise exception '%', errs; end if;
    if jsonb_array_length(warns) > 0 and not coalesce((p->>'override')::boolean, false) then
      raise exception 'Please check: % Tick "Create anyway" to go ahead.',
        (select string_agg(w, ' ') from jsonb_array_elements_text(warns) w);
    end if;
  else
    warns := '[]'::jsonb;
  end if;

  perform set_config('pm.extra_reason', coalesce(reason, ''), true);
  if cid is null then
    insert into extra_classes (subject_id, teacher_id, starts_at, length_minutes, kind, note, note_for_family,
                               batch_id, recorded_after, created_by)
    values (subj, tid, starts, len, (p->>'kind')::extra_class_kind, nullif(trim(coalesce(p->>'note', '')), ''),
            coalesce((p->>'note_for_family')::boolean, false), nullif(p->>'batch_id', '')::uuid, recorded, auth.uid())
    returning * into res;
  else
    update extra_classes set subject_id = subj, teacher_id = tid, starts_at = starts, length_minutes = len,
      kind = (p->>'kind')::extra_class_kind, note = nullif(trim(coalesce(p->>'note', '')), ''),
      note_for_family = coalesce((p->>'note_for_family')::boolean, false),
      batch_id = nullif(p->>'batch_id', '')::uuid
    where id = cid returning * into res;
    -- Students taken off (only before the class starts, and never one who already has a mark).
    for st in
      select s.student_id, extra_student_name(s.student_id) as name from extra_class_students s
      where s.extra_class_id = cid and s.student_id <> all(ids) and s.mark is not null
    loop
      raise exception '% already has a mark on this class, so can''t be taken off it.', st.name;
    end loop;
    delete from extra_class_students where extra_class_id = cid and student_id <> all(ids);
  end if;

  insert into extra_class_students as s (extra_class_id, student_id, missed_session_id)
  select distinct on ((x->>'student_id')::uuid) res.id, (x->>'student_id')::uuid, nullif(x->>'missed_session_id', '')::uuid
  from jsonb_array_elements(p->'students') x
  on conflict (extra_class_id, student_id) do update set missed_session_id = excluded.missed_session_id
  where s.missed_session_id is distinct from excluded.missed_session_id;

  if jsonb_array_length(warns) > 0 then
    perform extra_log(res.id, null, 'clash_overridden', jsonb_build_object('warnings', warns));
  end if;
  perform set_config('pm.extra_reason', '', true);
  select version into res.version from extra_classes where id = res.id;
  return jsonb_build_object('id', res.id, 'code', res.code, 'version', res.version);
end $$;

-- 7. Cancel and restore (staff) ------------------------------------------------------------------------------------
create or replace function cancel_extra_class(p_id uuid, p_version int, p_asked_by text, p_reason text) returns int
language plpgsql security definer set search_path = public as $$
declare
  c extra_classes;
  why text := nullif(trim(coalesce(p_reason, '')), '');
begin
  if not is_staff() then raise exception 'Only staff can cancel extra classes.'; end if;
  select * into c from extra_classes where id = p_id for update;
  if c.id is null then raise exception 'Extra class not found.'; end if;
  if p_version is distinct from c.version then
    raise exception 'This class was changed at %. Reload the page to see the change, then try again.',
      to_char(c.updated_at at time zone 'Europe/London', 'HH24:MI');
  end if;
  if c.cancelled_at is not null then raise exception 'This class is already cancelled.'; end if;
  if c.ends_at <= now() then raise exception 'This class has already finished. Take attendance instead.'; end if;
  if exists (select 1 from extra_class_students where extra_class_id = p_id and mark_source = 'staff') then
    raise exception 'Attendance for this class has already been taken, so it can''t be cancelled.';
  end if;
  if coalesce(p_asked_by, '') not in ('family', 'teacher', 'office') then
    raise exception 'Choose who asked for the cancellation.';
  end if;
  if why is null then raise exception 'Give a reason for cancelling.'; end if;
  if length(why) > 300 then raise exception 'Keep the reason under 300 characters.'; end if;
  update extra_classes set cancelled_at = now(), cancelled_by = auth.uid(),
    cancel_asked_by = p_asked_by::extra_cancel_asked_by, cancel_reason = why
  where id = p_id;
  return c.version + 1;
end $$;

create or replace function restore_extra_class(p_id uuid, p_version int) returns int
language plpgsql security definer set search_path = public as $$
declare
  c extra_classes;
  ids uuid[];
  errs text;
begin
  if not is_staff() then raise exception 'Only staff can restore extra classes.'; end if;
  select * into c from extra_classes where id = p_id for update;
  if c.id is null then raise exception 'Extra class not found.'; end if;
  if p_version is distinct from c.version then
    raise exception 'This class was changed at %. Reload the page to see the change, then try again.',
      to_char(c.updated_at at time zone 'Europe/London', 'HH24:MI');
  end if;
  if c.cancelled_at is null then raise exception 'This class is not cancelled.'; end if;
  if c.starts_at <= now() then
    raise exception 'This class''s start time has passed, so it can''t be restored. Book a new one instead.';
  end if;
  select coalesce(array_agg(student_id), '{}') into ids from extra_class_students where extra_class_id = p_id;
  if cardinality(ids) = 0 then raise exception 'This class has no students left, so it can''t be restored.'; end if;
  perform extra_lock(c.teacher_id, ids);
  select string_agg(message, ' ') into errs
  from extra_class_problems(p_id, c.teacher_id, c.starts_at, c.length_minutes, ids) where kind = 'error';
  if errs is not null then raise exception 'It can''t be restored: %', errs; end if;
  update extra_classes set cancelled_at = null, cancelled_by = null, cancel_asked_by = null, cancel_reason = null
  where id = p_id;
  return c.version + 1;
end $$;

-- 8. A student who leaves ------------------------------------------------------------------------------------------
-- Their upcoming extra classes are cancelled; on a class with other active students, only they are taken off.
create or replace function extra_classes_student_left() returns trigger
language plpgsql security definer set search_path = public as $$
declare c record;
begin
  perform set_config('pm.extra_reason', 'Student left', true);
  for c in
    select x.id from extra_classes x join extra_class_students s on s.extra_class_id = x.id
    where s.student_id = new.id and x.cancelled_at is null and x.starts_at > now()
  loop
    if exists (select 1 from extra_class_students s join students o on o.id = s.student_id
               where s.extra_class_id = c.id and s.student_id <> new.id and o.status <> 'left') then
      delete from extra_class_students where extra_class_id = c.id and student_id = new.id;
    else
      update extra_classes set cancelled_at = now(), cancelled_by = auth.uid(), cancel_asked_by = 'office',
        cancel_reason = 'Student left' where id = c.id;
    end if;
  end loop;
  perform set_config('pm.extra_reason', '', true);
  return null;
end $$;
drop trigger if exists extra_classes_student_left on students;
create trigger extra_classes_student_left after update of status on students
  for each row when (new.status = 'left' and old.status is distinct from 'left')
  execute function extra_classes_student_left();

-- 9. Join class at class time (student or family login) ----------------------------------------------------------
-- From 15 minutes before the start until the end. Late after 10 minutes (class_window()).
-- Returns { attendance: 'present' | 'late' | 'already' | 'outside', opens_at, ends_at }.
-- The Meet link itself is handed over by the app's server, never by this function.
create or replace function join_extra_class(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  sid uuid := current_student_id();
  c extra_classes;
  w record;
  m attendance_status;
  was attendance_source;
begin
  if sid is null then raise exception 'Only a student login can join a class here.'; end if;
  select x.* into c from extra_classes x join extra_class_students s on s.extra_class_id = x.id and s.student_id = sid
  where x.id = p_id;
  if c.id is null then raise exception 'This is not one of your classes.'; end if;
  if c.cancelled_at is not null then raise exception 'This class was cancelled.'; end if;
  select * into w from class_window();
  if now() < c.starts_at - make_interval(mins => w.before_minutes) or now() > c.ends_at then
    return jsonb_build_object('attendance', 'outside',
      'opens_at', c.starts_at - make_interval(mins => w.before_minutes), 'ends_at', c.ends_at);
  end if;
  m := case when now() > c.starts_at + make_interval(mins => w.late_minutes) then 'late' else 'present' end;
  select mark_source into was from extra_class_students where extra_class_id = p_id and student_id = sid for update;
  update extra_class_students set
    mark = case when mark is null then m else mark end,
    mark_source = case when mark is null then 'link'::attendance_source else mark_source end,
    joined_at = coalesce(joined_at, now())
  where extra_class_id = p_id and student_id = sid;
  return jsonb_build_object('attendance', case when was is null then m::text else 'already' end,
                            'opens_at', c.starts_at - make_interval(mins => w.before_minutes), 'ends_at', c.ends_at);
end $$;

-- 10. The register (staff, or the class's teacher) -----------------------------------------------------------------
-- p_marks = [{ student_id, status: 'present' | 'late' | 'absent', reason? }, ...]. Returns how many changed.
-- A reason is needed to change a saved mark, or to give a checked-in student a different mark (as for batches).
create or replace function save_extra_register(p_id uuid, p_marks jsonb) returns int
language plpgsql security definer set search_path = public as $$
declare
  c extra_classes;
  mk record;
  was record;
  changed int := 0;
  n int;
begin
  select * into c from extra_classes where id = p_id;
  if c.id is null then raise exception 'Extra class not found.'; end if;
  if not (is_staff() or (c.teacher_id = current_teacher_id())) then
    raise exception 'You can only take attendance for your own extra classes.';
  end if;
  if c.cancelled_at is not null then raise exception 'This class was cancelled.'; end if;
  if now() < c.starts_at - make_interval(mins => (select before_minutes from class_window())) then
    raise exception 'Attendance opens 15 minutes before the class starts.';
  end if;
  if jsonb_typeof(p_marks) is distinct from 'array' or jsonb_array_length(p_marks) = 0 then
    raise exception 'Mark at least one student first.';
  end if;
  if exists (select 1 from jsonb_array_elements(p_marks) m where coalesce(m->>'status', '') not in ('present', 'late', 'absent')) then
    raise exception 'Each student must be Present, Late or Absent.';
  end if;
  if exists (select 1 from jsonb_array_elements(p_marks) m
             where not exists (select 1 from extra_class_students s
                               where s.extra_class_id = p_id and s.student_id = (m->>'student_id')::uuid)) then
    raise exception 'One of the students is not on this class.';
  end if;
  for mk in
    select distinct on ((x->>'student_id')::uuid) (x->>'student_id')::uuid as student_id,
           (x->>'status')::attendance_status as status, nullif(trim(coalesce(x->>'reason', '')), '') as reason
    from jsonb_array_elements(p_marks) x
  loop
    -- Locked, so two register saves (or a save and a check-in) at the same moment are checked one after the other.
    select s.mark, s.mark_source into was from extra_class_students s
    where s.extra_class_id = p_id and s.student_id = mk.student_id for update;
    if was.mark is not null and was.mark <> mk.status and mk.reason is null then
      raise exception 'Give a reason for changing % to %.', extra_student_name(mk.student_id), initcap(mk.status::text);
    end if;
    if length(mk.reason) > 300 then raise exception 'Keep each reason under 300 characters.'; end if;
    perform set_config('pm.extra_reason', coalesce(mk.reason, ''), true);
    update extra_class_students set mark = mk.status, mark_source = 'staff', marked_by = auth.uid(), marked_at = now()
    where extra_class_id = p_id and student_id = mk.student_id
      and (mark is distinct from mk.status or mark_source is distinct from 'staff');
    get diagnostics n = row_count;
    changed := changed + n;
  end loop;
  perform set_config('pm.extra_reason', '', true);
  return changed;
end $$;

-- 11. Reading: one class, the list, the history, what needs attention ----------------------------------------------
-- Who may see a class: staff all, a teacher their own (as the class's teacher now).
create or replace function extra_can_see(p_teacher uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select is_staff() or (p_teacher is not null and p_teacher = current_teacher_id())
$$;

-- One extra class with its students, register and history. Staff also get each family's phone (WhatsApp parent).
create or replace function extra_class_detail(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  c extra_classes;
  staff_view boolean := is_staff();
begin
  select * into c from extra_classes where id = p_id;
  if c.id is null or not extra_can_see(c.teacher_id) then raise exception 'Extra class not found.'; end if;
  return jsonb_build_object(
    'id', c.id, 'code', c.code, 'version', c.version, 'status', extra_class_status(c.id),
    'subject_id', c.subject_id, 'subject', (select name from subjects where id = c.subject_id),
    'teacher_id', c.teacher_id, 'teacher', extra_teacher_name(c.teacher_id),
    'teacher_status', (select status from teachers where id = c.teacher_id),
    'starts_at', c.starts_at, 'ends_at', c.ends_at, 'length_minutes', c.length_minutes,
    'class_date', (c.starts_at at time zone 'Europe/London')::date,
    'start_time', to_char(c.starts_at at time zone 'Europe/London', 'HH24:MI'),
    'kind', c.kind, 'note', c.note, 'note_for_family', c.note_for_family,
    'batch_id', c.batch_id, 'batch_code', (select code from batches where id = c.batch_id),
    'recorded_after', c.recorded_after, 'has_meet_room', c.meet_space_name is not null,
    'cancelled_at', c.cancelled_at, 'cancelled_by', extra_person_name(c.cancelled_by),
    'cancel_asked_by', c.cancel_asked_by, 'cancel_reason', c.cancel_reason,
    'created_at', c.created_at, 'created_by', extra_person_name(c.created_by),
    'opens_at', c.starts_at - make_interval(mins => (select before_minutes from class_window())),
    'late_after', c.starts_at + make_interval(mins => (select late_minutes from class_window())),
    'students', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', s.id, 'first_name', s.first_name, 'last_name', s.last_name, 'student_status', s.status,
        'mark', x.mark, 'mark_source', x.mark_source, 'joined_at', x.joined_at,
        'marked_by', extra_person_name(x.marked_by), 'marked_at', x.marked_at,
        'missed_session_id', x.missed_session_id,
        'missed_date', (select cs.class_date from class_sessions cs where cs.id = x.missed_session_id),
        'missed_batch', (select b.code from class_sessions cs join batches b on b.id = cs.batch_id where cs.id = x.missed_session_id),
        'parent_phone', case when staff_view then (
            select g.phone from guardians g where g.family_id = s.family_id and g.phone is not null
            order by g.is_primary desc nulls last limit 1) end,
        'parent_name', case when staff_view then (
            select g.full_name from guardians g where g.family_id = s.family_id
            order by g.is_primary desc nulls last limit 1) end
      ) order by s.first_name, s.last_name)
      from extra_class_students x join students s on s.id = x.student_id
      where x.extra_class_id = c.id), '[]'::jsonb),
    'history', coalesce((
      select jsonb_agg(jsonb_build_object('id', e.id, 'at', e.done_at, 'event', e.event, 'detail', e.detail,
               'reason', e.reason, 'by', extra_person_name(e.done_by), 'student', extra_student_name(e.student_id))
             order by e.done_at desc, e.id desc)
      from extra_class_events e where e.extra_class_id = c.id), '[]'::jsonb)
  );
end $$;

-- The list for the Extra classes page, the student page card, the teacher's dashboard and Class Schedule.
-- p = { from?, to? (UK dates), status? ([...] of upcoming, live, to_mark, done, no_show, cancelled), student?,
--       teacher?, subject?, kind?, booked_by?, cancelled_by? (family/teacher/office), catch_up? (true), code?,
--       order? ('soonest' = by start time), page? (from 1), page_size? (default 50, at most 50000 for an export) }
-- Returns { total, page, page_size, rows: [...], summary: { upcoming, live, to_mark, done, no_show, cancelled,
--           minutes_taught } }. The summary uses every filter except status.
create or replace function extra_class_list(p jsonb default '{}'::jsonb) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  staff_view boolean := is_staff();
  me uuid := current_teacher_id();
  size int := least(greatest(coalesce(nullif(p->>'page_size', '')::int, 50), 1), 50000);
  pg int := greatest(coalesce(nullif(p->>'page', '')::int, 1), 1);
  statuses text[];
  result jsonb;
begin
  if not staff_view and me is null then raise exception 'Not allowed'; end if;
  statuses := case
    when jsonb_typeof(p->'status') = 'array' then (select array_agg(x) from jsonb_array_elements_text(p->'status') x)
    when nullif(p->>'status', '') is not null then array[p->>'status'] end;

  with base as (
    select c.*, extra_class_status(c.id) as status
    from extra_classes c
    where (staff_view or c.teacher_id = me)
      and (nullif(p->>'from', '') is null or c.starts_at >= extra_start_at((p->>'from')::date, '00:00'))
      and (nullif(p->>'to', '') is null or c.starts_at < extra_start_at((p->>'to')::date + 1, '00:00'))
      and (nullif(p->>'teacher', '') is null or c.teacher_id = (p->>'teacher')::uuid)
      and (nullif(p->>'subject', '') is null or c.subject_id = p->>'subject')
      and (nullif(p->>'kind', '') is null or c.kind::text = p->>'kind')
      and (nullif(p->>'booked_by', '') is null or c.created_by = (p->>'booked_by')::uuid)
      and (nullif(p->>'cancelled_by', '') is null or c.cancel_asked_by::text = p->>'cancelled_by')
      and (nullif(p->>'code', '') is null or c.code ilike '%' || (p->>'code') || '%')
      and (nullif(p->>'student', '') is null or exists (select 1 from extra_class_students s
             where s.extra_class_id = c.id and s.student_id = (p->>'student')::uuid))
      and (coalesce((p->>'catch_up')::boolean, false) = false or exists (select 1 from extra_class_students s
             where s.extra_class_id = c.id and s.missed_session_id is not null))
  ),
  picked as (select * from base where statuses is null or status = any(statuses)),
  page_rows as (
    select * from picked
    order by case when coalesce(p->>'order', '') = 'soonest' then 0 when ends_at >= now() then 0 else 1 end,
             case when coalesce(p->>'order', '') = 'soonest' or ends_at >= now() then starts_at end asc,
             starts_at desc, code
    limit size offset (pg - 1) * size
  )
  select jsonb_build_object(
    'total', (select count(*) from picked), 'page', pg, 'page_size', size,
    'summary', (select jsonb_build_object(
        'upcoming', count(*) filter (where status = 'upcoming'), 'live', count(*) filter (where status = 'live'),
        'to_mark', count(*) filter (where status = 'to_mark'), 'done', count(*) filter (where status = 'done'),
        'no_show', count(*) filter (where status = 'no_show'), 'cancelled', count(*) filter (where status = 'cancelled'),
        'minutes_taught', coalesce(sum(length_minutes) filter (where status = 'done'), 0)) from base),
    'rows', coalesce((select jsonb_agg(jsonb_build_object(
        'id', r.id, 'code', r.code, 'status', r.status, 'version', r.version,
        'starts_at', r.starts_at, 'ends_at', r.ends_at, 'length_minutes', r.length_minutes,
        'subject', (select name from subjects where id = r.subject_id), 'subject_id', r.subject_id,
        'teacher_id', r.teacher_id, 'teacher', extra_teacher_name(r.teacher_id), 'kind', r.kind,
        'batch_code', (select code from batches where id = r.batch_id), 'has_meet_room', r.meet_space_name is not null,
        'booked_by', extra_person_name(r.created_by), 'created_at', r.created_at, 'recorded_after', r.recorded_after,
        'cancel_asked_by', r.cancel_asked_by, 'cancel_reason', r.cancel_reason, 'note', r.note,
        'students', coalesce((select jsonb_agg(jsonb_build_object('id', s.student_id,
              'name', extra_student_name(s.student_id), 'mark', s.mark, 'mark_source', s.mark_source,
              'missed_date', (select cs.class_date from class_sessions cs where cs.id = s.missed_session_id))
            order by extra_student_name(s.student_id))
          from extra_class_students s where s.extra_class_id = r.id), '[]'::jsonb),
        'last_change', (select jsonb_build_object('event', e.event, 'at', e.done_at, 'by', extra_person_name(e.done_by))
                        from extra_class_events e where e.extra_class_id = r.id order by e.done_at desc, e.id desc limit 1)
      ) order by case when coalesce(p->>'order', '') = 'soonest' then 0 when r.ends_at >= now() then 0 else 1 end,
                 case when coalesce(p->>'order', '') = 'soonest' or r.ends_at >= now() then r.starts_at end asc,
                 r.starts_at desc, r.code)
      from page_rows r), '[]'::jsonb)
  ) into result;
  return result;
end $$;

-- The history of every extra class (staff), or of a teacher's own extra classes.
-- p = { from?, to? (UK dates), event?, done_by?, student?, teacher?, code?, page?, page_size? }
create or replace function extra_class_history(p jsonb default '{}'::jsonb) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  staff_view boolean := is_staff();
  me uuid := current_teacher_id();
  size int := least(greatest(coalesce(nullif(p->>'page_size', '')::int, 50), 1), 50000);
  pg int := greatest(coalesce(nullif(p->>'page', '')::int, 1), 1);
  result jsonb;
begin
  if not staff_view and me is null then raise exception 'Not allowed'; end if;
  with picked as (
    select e.*, c.code, c.teacher_id, c.starts_at, c.ends_at
    from extra_class_events e join extra_classes c on c.id = e.extra_class_id
    where (staff_view or c.teacher_id = me)
      and (nullif(p->>'from', '') is null or e.done_at >= extra_start_at((p->>'from')::date, '00:00'))
      and (nullif(p->>'to', '') is null or e.done_at < extra_start_at((p->>'to')::date + 1, '00:00'))
      and (nullif(p->>'event', '') is null or e.event = p->>'event')
      and (nullif(p->>'done_by', '') is null or e.done_by = (p->>'done_by')::uuid)
      and (nullif(p->>'teacher', '') is null or c.teacher_id = (p->>'teacher')::uuid)
      and (nullif(p->>'code', '') is null or c.code ilike '%' || (p->>'code') || '%')
      and (nullif(p->>'student', '') is null or e.student_id = (p->>'student')::uuid
           or (e.student_id is null and exists (select 1 from extra_class_students s
                where s.extra_class_id = c.id and s.student_id = (p->>'student')::uuid)))
  )
  select jsonb_build_object('total', (select count(*) from picked), 'page', pg, 'page_size', size,
    'rows', coalesce((select jsonb_agg(jsonb_build_object(
        'id', r.id, 'at', r.done_at, 'event', r.event, 'detail', r.detail, 'reason', r.reason,
        'by', extra_person_name(r.done_by), 'extra_class_id', r.extra_class_id, 'code', r.code,
        'starts_at', r.starts_at, 'ends_at', r.ends_at, 'teacher', extra_teacher_name(r.teacher_id),
        'student', extra_student_name(r.student_id),
        'students', (select string_agg(extra_student_name(s.student_id), ', ' order by 1)
                     from extra_class_students s where s.extra_class_id = r.extra_class_id))
      order by r.done_at desc, r.id desc)
      from (select * from picked order by done_at desc, id desc limit size offset (pg - 1) * size) r), '[]'::jsonb)
  ) into result;
  return result;
end $$;

-- What needs attention (staff): registers to take, classes needing a teacher, no Meet room soon,
-- students no longer active, and no-shows in the last 4 weeks not booked again.
create or replace function extra_class_attention() returns jsonb
language sql stable security definer set search_path = public as $$
  select case when not is_staff() then null else jsonb_build_object(
    'to_mark', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'code', c.code, 'starts_at', c.starts_at,
        'ends_at', c.ends_at, 'teacher', extra_teacher_name(c.teacher_id),
        'students', (select string_agg(extra_student_name(s.student_id), ', ' order by 1) from extra_class_students s where s.extra_class_id = c.id))
        order by c.starts_at)
      from extra_classes c where c.cancelled_at is null and c.ends_at < now() and extra_class_status(c.id) = 'to_mark'), '[]'::jsonb),
    'needs_teacher', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'code', c.code, 'starts_at', c.starts_at,
        'ends_at', c.ends_at, 'teacher', extra_teacher_name(c.teacher_id), 'teacher_status', t.status) order by c.starts_at)
      from extra_classes c join teachers t on t.id = c.teacher_id
      where c.cancelled_at is null and c.starts_at > now() and t.status in ('left', 'on_leave')), '[]'::jsonb),
    'no_meet_room', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'code', c.code, 'starts_at', c.starts_at,
        'ends_at', c.ends_at, 'teacher', extra_teacher_name(c.teacher_id)) order by c.starts_at)
      from extra_classes c where c.cancelled_at is null and c.meet_space_name is null
        and c.ends_at > now() and c.starts_at < now() + interval '24 hours'), '[]'::jsonb),
    'inactive_students', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'code', c.code, 'starts_at', c.starts_at,
        'ends_at', c.ends_at, 'student', extra_student_name(s.student_id), 'student_status', st.status) order by c.starts_at)
      from extra_classes c join extra_class_students s on s.extra_class_id = c.id join students st on st.id = s.student_id
      where c.cancelled_at is null and c.starts_at > now() and st.status <> 'active' and st.status <> 'trial'), '[]'::jsonb),
    'no_shows', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'code', c.code, 'starts_at', c.starts_at,
        'ends_at', c.ends_at, 'subject_id', c.subject_id,
        'students', (select string_agg(extra_student_name(s.student_id), ', ' order by 1) from extra_class_students s where s.extra_class_id = c.id))
        order by c.starts_at desc)
      from extra_classes c
      where c.cancelled_at is null and c.ends_at < now() and c.ends_at > now() - interval '28 days'
        and extra_class_status(c.id) = 'no_show'
        and not exists (select 1 from extra_classes n join extra_class_students ns on ns.extra_class_id = n.id
                        join extra_class_students os on os.extra_class_id = c.id and os.student_id = ns.student_id
                        where n.id <> c.id and n.subject_id = c.subject_id and n.cancelled_at is null and n.created_at > c.ends_at)), '[]'::jsonb)
  ) end
$$;

-- For a teacher's dashboard: changes the office made to their extra classes in the last 48 hours,
-- including a class that was moved to another teacher.
create or replace function teacher_extra_changes() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('at', e.done_at, 'event', e.event, 'detail', e.detail,
           'extra_class_id', c.id, 'code', c.code, 'starts_at', c.starts_at, 'ends_at', c.ends_at,
           'still_mine', c.teacher_id = current_teacher_id(), 'reason', e.reason,
           'students', (select string_agg(extra_student_name(s.student_id), ', ' order by 1)
                        from extra_class_students s where s.extra_class_id = c.id))
         order by e.done_at desc, e.id desc), '[]'::jsonb)
  from extra_class_events e join extra_classes c on c.id = e.extra_class_id
  where current_teacher_id() is not null
    and e.done_at > now() - interval '48 hours'
    and e.event in ('booked', 'rescheduled', 'teacher_changed', 'cancelled', 'restored', 'student_added', 'student_removed')
    and e.done_by is distinct from auth.uid()
    and (c.teacher_id = current_teacher_id()
         or (e.event = 'teacher_changed' and e.detail->'from'->>'id' = current_teacher_id()::text))
$$;

-- 12. The student or family login -------------------------------------------------------------------------------
-- { upcoming: [...], taken: [...], attended, total, window }. Upcoming: not finished yet, plus classes cancelled in the
-- last 7 days. Taken: finished, newest first. attended / total: finished, not cancelled, marked classes.
-- The office note only when "Show to family" is ticked; never who booked or the office's reasons.
create or replace function my_extra_classes() returns jsonb
language sql stable security definer set search_path = public as $$
  with mine as (
    select c.*, s.mark, s.mark_source,
           (select (e.detail->'from'->>'starts_at')::timestamptz from extra_class_events e
            where e.extra_class_id = c.id and e.event = 'rescheduled' order by e.done_at desc, e.id desc limit 1) as moved_from
    from extra_class_students s join extra_classes c on c.id = s.extra_class_id
    where s.student_id = current_student_id()
  ),
  shown as (
    select m.*, jsonb_build_object(
      'id', m.id, 'starts_at', m.starts_at, 'ends_at', m.ends_at, 'length_minutes', m.length_minutes,
      'subject', (select name from subjects where id = m.subject_id), 'teacher', extra_teacher_name(m.teacher_id),
      'kind', m.kind, 'note', case when m.note_for_family then m.note end,
      'cancelled', m.cancelled_at is not null, 'moved_from', case when m.cancelled_at is null then m.moved_from end,
      'opens_at', m.starts_at - make_interval(mins => (select before_minutes from class_window())),
      'in_window', m.cancelled_at is null
                   and now() >= m.starts_at - make_interval(mins => (select before_minutes from class_window()))
                   and now() <= m.ends_at,
      'mark', m.mark, 'mark_source', m.mark_source) as item
    from mine m
  )
  select jsonb_build_object(
    'upcoming', coalesce((select jsonb_agg(item order by starts_at) from shown
                          where ends_at >= now() and (cancelled_at is null or cancelled_at > now() - interval '7 days')), '[]'::jsonb),
    'taken', coalesce((select jsonb_agg(item order by starts_at desc) from shown where ends_at < now()), '[]'::jsonb),
    'attended', (select count(*) from shown where ends_at < now() and cancelled_at is null and mark in ('present', 'late')),
    'total', (select count(*) from shown where ends_at < now() and cancelled_at is null and mark is not null),
    'window', (select to_jsonb(w) from class_window() w))
  where current_student_id() is not null
$$;

-- 13. Who can run what --------------------------------------------------------------------------------------------
revoke execute on function extra_person_name(uuid), extra_student_name(uuid), extra_teacher_name(uuid),
  extra_class_status(uuid), extra_classes_stamp(), extra_no_delete(), extra_log(uuid, uuid, text, jsonb),
  extra_classes_log(), extra_class_students_log(), extra_class_problems(uuid, uuid, timestamptz, int, uuid[]),
  extra_lock(uuid, uuid[]), extra_classes_student_left(), extra_can_see(uuid), extra_bump(uuid)
  from public, anon, authenticated;
revoke execute on function extra_start_at(date, time), extra_when(timestamptz, timestamptz),
  extra_class_check(jsonb), save_extra_class(jsonb), cancel_extra_class(uuid, int, text, text),
  restore_extra_class(uuid, int), join_extra_class(uuid), save_extra_register(uuid, jsonb), extra_class_detail(uuid),
  extra_class_list(jsonb), extra_class_history(jsonb), extra_class_attention(), teacher_extra_changes(),
  my_extra_classes()
  from public, anon;
grant execute on function extra_start_at(date, time), extra_when(timestamptz, timestamptz),
  extra_class_check(jsonb), save_extra_class(jsonb), cancel_extra_class(uuid, int, text, text),
  restore_extra_class(uuid, int), join_extra_class(uuid), save_extra_register(uuid, jsonb), extra_class_detail(uuid),
  extra_class_list(jsonb), extra_class_history(jsonb), extra_class_attention(), teacher_extra_changes(),
  my_extra_classes()
  to authenticated, service_role;
