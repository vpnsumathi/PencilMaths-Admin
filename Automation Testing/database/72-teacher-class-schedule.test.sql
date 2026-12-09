-- The teacher's Class Schedule (guide 21, section 13): a teacher sees only their own classes, and the database
-- (not just the page) makes sure of it. Everything the teacher page reads is checked here as each kind of login.
-- No new script: this checks rules that 20261027000004_teacher_login, 20261114000001_meet_rooms and
-- 20261115000001_extra_classes already set up, so a later change can't quietly widen what teachers see.
-- Fixtures: Tom (teacher1) 10..01 teaches TB-1 Mon 16:00 and closed TB-3; Tia (teacher2) 10..02 teaches TB-2
-- Mon 16:00 + Thu 17:00; Lia (teacher_left) has left. "spare" becomes Ted, a new teacher with no classes yet.

select tests.as_owner();
-- A Monday at least 8 days ahead, for extra classes that clash with nothing.
create function tests.sched_mon() returns date language sql as $$
  select current_date + 8 + ((8 - extract(isodow from current_date + 8)::int) % 7)
$$;
insert into teachers (id, first_name, last_name, status, auth_user_id) values
  ('10000000-0000-0000-0000-000000000004', 'Ted', 'Four', 'active', 'a0000000-0000-0000-0000-000000000009');
insert into tests.people (name, user_id) values ('ted', 'a0000000-0000-0000-0000-000000000009');

-- Meet rooms for all three batches, today's class for TB-1 and TB-2, and one extra class each for Tom and Tia.
insert into batch_meet_rooms (batch_id, space_name) values
  ('40000000-0000-0000-0000-000000000001', 'spaces/RoomOne'),
  ('40000000-0000-0000-0000-000000000002', 'spaces/RoomTwo'),
  ('40000000-0000-0000-0000-000000000003', 'spaces/RoomThree');
insert into class_sessions (batch_id, class_date) values
  ('40000000-0000-0000-0000-000000000001', current_date), ('40000000-0000-0000-0000-000000000002', current_date);
insert into attendance (session_id, student_id, status)
  select id, '30000000-0000-0000-0000-000000000001', 'present' from class_sessions
  where batch_id = '40000000-0000-0000-0000-000000000001' and class_date = current_date;
insert into attendance (session_id, student_id, status)
  select id, '30000000-0000-0000-0000-000000000003', 'present' from class_sessions
  where batch_id = '40000000-0000-0000-0000-000000000002' and class_date = current_date;
insert into google_people (google_user_id, teacher_id, matched_by) values ('900000000000000000001', '10000000-0000-0000-0000-000000000001', 'staff');
insert into extra_classes (id, subject_id, teacher_id, starts_at, length_minutes, kind) values
  ('e0000000-0000-0000-0000-000000000001', 'maths', '10000000-0000-0000-0000-000000000001',
   extra_start_at(tests.sched_mon(), '19:00'), 60, 'catch_up'),
  ('e0000000-0000-0000-0000-000000000002', 'maths', '10000000-0000-0000-0000-000000000002',
   extra_start_at(tests.sched_mon(), '20:00'), 60, 'extra_practice');
insert into extra_class_students (extra_class_id, student_id) values
  ('e0000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000004'),
  ('e0000000-0000-0000-0000-000000000002', '30000000-0000-0000-0000-000000000003');
create function tests.extra_ids() returns text language sql as $$
  select coalesce(string_agg(r->>'id', ',' order by r->>'id'), '')
  from jsonb_array_elements(extra_class_list('{"order": "soonest"}'::jsonb)->'rows') r
$$;

-- Staff see every open batch's classes ------------------------------------------------------------------------
select tests.as('admin');
select tests.eq((select count(*) from batches where closed_on is null), 2::bigint, 'An admin''s Class Schedule has every open batch');
select tests.eq(tests.extra_ids(), 'e0000000-0000-0000-0000-000000000001,e0000000-0000-0000-0000-000000000002',
  'An admin sees every teacher''s extra classes');

-- Tom sees only his own open batch --------------------------------------------------------------------------
select tests.as('teacher1');
select tests.eq((select string_agg(code, ',' order by code) from batches), 'TB-1',
  'Tom''s Class Schedule has his open batch only (not Tia''s TB-2, not his closed TB-3)');
select tests.eq((select string_agg(batch_id::text || ' ' || weekday || ' ' || start_time, ',') from batch_slots),
  '40000000-0000-0000-0000-000000000001 1 16:00:00', 'Tom sees only his own batch''s class times');
select tests.eq((select string_agg(batch_id::text, ',') from batch_meet_rooms), '40000000-0000-0000-0000-000000000001',
  'Tom sees only his own open batch''s Meet room');
select tests.eq((select string_agg(batch_id::text, ',') from class_sessions where class_date = current_date),
  '40000000-0000-0000-0000-000000000001', 'Tom sees today''s class for his own batch only');
select tests.eq((select string_agg(student_id::text, ',') from attendance), '30000000-0000-0000-0000-000000000001',
  'Tom sees attendance for his own batch only');
select tests.eq(tests.extra_ids(), 'e0000000-0000-0000-0000-000000000001', 'Tom sees his own extra class, not Tia''s');
select tests.eq((select count(*) from batches where id = '40000000-0000-0000-0000-000000000002'), 0::bigint,
  'Asking for Tia''s batch by its id gives Tom nothing (a typed-in ?class= link shows nothing)');
select tests.eq((select string_agg(google_user_id, ',') from google_people), '900000000000000000001',
  'A teacher sees only the Google account links for themselves and their own students');
select tests.eq((select count(*) from guardians), 0::bigint, 'A teacher sees no parents'' phone numbers or emails');
select tests.eq((select count(*) from teachers), 0::bigint, 'A teacher can''t read the teachers list');
select tests.throws($$insert into google_people (google_user_id, student_id, matched_by)
  values ('900000000000000000002', '30000000-0000-0000-0000-000000000001', 'staff')$$, 'permission denied',
  'A teacher can''t link a Google account ("This is…" is staff only)');
update batch_slots set start_time = '17:30';
select tests.as_owner();
select tests.eq((select count(*) from batch_slots where start_time = '17:30'), 0::bigint, 'A teacher can''t change class times (nothing changes)');
select tests.as('teacher1');
select tests.throws($$update batch_meet_rooms set access_type = 'OPEN'$$, 'permission denied', 'A teacher can''t change a Meet room');

select tests.as('teacher2');
select tests.eq((select string_agg(code, ',' order by code) from batches), 'TB-2', 'Tia sees only her own batch');
select tests.eq((select count(*) from batch_slots), 2::bigint, 'Tia sees both of her batch''s class times');
select tests.eq(tests.extra_ids(), 'e0000000-0000-0000-0000-000000000002', 'Tia sees only her own extra class');

-- A new teacher with no classes gets an empty schedule, not an error -----------------------------------------
select tests.as('ted');
select tests.eq((select count(*) from batches) + (select count(*) from batch_slots) + (select count(*) from batch_meet_rooms),
  0::bigint, 'Ted (no batches yet) sees no batches, class times or Meet rooms');
select tests.eq(tests.extra_ids(), '', 'Ted''s extra classes list is empty, not an error');

-- When the office moves a batch or an extra class to another teacher, the schedules follow --------------------
select tests.as('admin');
select tests.throws($$update batches set teacher_id = '10000000-0000-0000-0000-000000000002' where id = '40000000-0000-0000-0000-000000000001'$$,
  'Tia', 'TB-1 can''t move to Tia: she already teaches Monday 16:00 (no clash on her schedule)');
select tests.as_owner();
update batches set teacher_id = '10000000-0000-0000-0000-000000000004' where id = '40000000-0000-0000-0000-000000000001';
update extra_classes set teacher_id = '10000000-0000-0000-0000-000000000004' where id = 'e0000000-0000-0000-0000-000000000001';
select tests.as('ted');
select tests.eq((select string_agg(code, ',') from batches), 'TB-1', 'After TB-1 moves to Ted, it is on Ted''s schedule');
select tests.eq((select count(*) from batch_meet_rooms), 1::bigint, 'Ted now sees TB-1''s Meet room');
select tests.eq(tests.extra_ids(), 'e0000000-0000-0000-0000-000000000001', 'The extra class moved to Ted is on Ted''s schedule');
select tests.as('teacher1');
select tests.eq((select count(*) from batches) + (select count(*) from batch_slots) + (select count(*) from batch_meet_rooms)
  + (select count(*) from class_sessions) + (select count(*) from attendance), 0::bigint,
  'Tom no longer sees TB-1, its times, room, classes or attendance');
select tests.eq(tests.extra_ids(), '', 'Tom no longer sees the extra class that moved to Ted');

-- A closed batch drops off ------------------------------------------------------------------------------------
select tests.as_owner();
update batches set closed_on = current_date where id = '40000000-0000-0000-0000-000000000002';
select tests.as('teacher2');
select tests.eq((select count(*) from batches) + (select count(*) from batch_slots) + (select count(*) from batch_meet_rooms),
  0::bigint, 'When Tia''s batch closes, it leaves her schedule');

-- A teacher who has left, and other logins, get nothing -------------------------------------------------------
select tests.as('teacher_left');
select tests.eq((select count(*) from batches), 0::bigint, 'A teacher who has left sees no batches');
select tests.throws($$select extra_class_list('{}'::jsonb)$$, 'Not allowed', 'A teacher who has left can''t list extra classes');
select tests.as('family');
select tests.throws($$select extra_class_list('{}'::jsonb)$$, 'Not allowed', 'A family login can''t use the staff/teacher extra classes list');
select tests.eq((select count(*) from batch_meet_rooms), 0::bigint, 'A family login sees no Meet rooms');
select tests.as('nobody');
select tests.eq((select count(*) from batches) + (select count(*) from batch_slots), 0::bigint,
  'A login that is neither staff nor teacher sees no classes');
select tests.as(null);
select tests.eq((select count(*) from batches) + (select count(*) from batch_slots), 0::bigint, 'Someone not signed in sees no classes');
