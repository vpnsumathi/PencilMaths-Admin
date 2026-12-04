-- Extra classes (20261115000001_extra_classes.sql, guide 24): booking, clash rules, who can do what, Join class,
-- the register, cancel and restore, a student who leaves, the history and the student / family view.
-- Fixtures: Tom (teacher1) 10..01 teaches TB-1 Mon 16:00 (Sam 30..01, Kim 30..02); Tia (teacher2) 10..02 teaches
-- TB-2 Mon 16:00 + Thu 17:00 (Lee 30..03); Lia 10..03 has left. Max 30..04 studies Maths with no batch.
-- The family login is Sam's and Kim's (Kim is picked first, by name).

select tests.as_owner();
-- A Monday at least 8 days ahead, and a payload builder for save_extra_class.
create function tests.mon() returns date language sql as $$
  select current_date + 8 + ((8 - extract(isodow from current_date + 8)::int) % 7)
$$;
create function tests.xp(d date, t text, len int, teacher text, students text[], extra jsonb default '{}') returns jsonb
language sql as $$
  select jsonb_build_object('subject_id', 'maths', 'teacher_id', teacher, 'class_date', d, 'start_time', t,
    'length_minutes', len, 'kind', 'catch_up',
    'students', (select jsonb_agg(jsonb_build_object('student_id', s)) from unnest(students) s)) || extra
$$;
-- An extra class set up directly (for times around "now", which the booking form refuses).
create function tests.make_class(p_start timestamptz, p_len int, p_teacher text, p_students text[]) returns uuid
language plpgsql as $$
declare cid uuid;
begin
  insert into extra_classes (subject_id, teacher_id, starts_at, length_minutes, kind)
  values ('maths', p_teacher::uuid, p_start, p_len, 'catch_up') returning id into cid;
  insert into extra_class_students (extra_class_id, student_id) select cid, s::uuid from unnest(p_students) s;
  return cid;
end $$;

-- Who can book --------------------------------------------------------------------------------------------------
select tests.as('office');
select tests.lives($$select set_config('t.x1', save_extra_class(tests.xp(tests.mon(), '18:00', 60,
  '10000000-0000-0000-0000-000000000002', array['30000000-0000-0000-0000-000000000004'],
  '{"note": "Fractions", "note_for_family": false}'))->>'id', false)$$, 'Office staff can book an extra class');
select tests.as_owner();
select tests.eq((select code like 'X-%' from extra_classes where id = current_setting('t.x1')::uuid), true, 'It gets a code like X-001');
select tests.eq((select ends_at - starts_at from extra_classes where id = current_setting('t.x1')::uuid), interval '60 minutes',
  'Its end time is the start plus its length');
select tests.eq((select event from extra_class_events where extra_class_id = current_setting('t.x1')::uuid), 'booked',
  'Booking is written to the history');
select tests.eq((select done_by from extra_class_events where extra_class_id = current_setting('t.x1')::uuid),
  'a0000000-0000-0000-0000-000000000002'::uuid, 'The history says who booked it');
select tests.eq(extra_class_status(current_setting('t.x1')::uuid), 'upcoming', 'A class next week is Upcoming');

select tests.as('teacher1');
select tests.throws($$select save_extra_class(tests.xp(tests.mon(), '19:00', 60, '10000000-0000-0000-0000-000000000001',
  array['30000000-0000-0000-0000-000000000001']))$$, 'Only staff', 'A teacher can''t book an extra class');
select tests.as('family');
select tests.throws($$select save_extra_class(tests.xp(tests.mon(), '19:00', 60, '10000000-0000-0000-0000-000000000001',
  array['30000000-0000-0000-0000-000000000001']))$$, 'Only staff', 'A family can''t book an extra class');
select tests.as('former');
select tests.throws($$select save_extra_class(tests.xp(tests.mon(), '19:00', 60, '10000000-0000-0000-0000-000000000001',
  array['30000000-0000-0000-0000-000000000001']))$$, 'Only staff', 'Staff who are no longer active can''t book');

-- What the form checks ---------------------------------------------------------------------------------------
select tests.as('admin');
select tests.throws($$select save_extra_class(tests.xp(current_date - 1, '18:00', 60, '10000000-0000-0000-0000-000000000001',
  array['30000000-0000-0000-0000-000000000001']))$$, 'That time has passed', 'A time in the past is refused');
select tests.throws($$select save_extra_class(tests.xp(tests.mon(), '19:00', 60, '10000000-0000-0000-0000-000000000001',
  array[]::text[]))$$, 'Choose at least one student', 'A class needs a student');
select tests.throws($$select save_extra_class(tests.xp(tests.mon(), '19:00', 60, '10000000-0000-0000-0000-000000000001',
  array['30000000-0000-0000-0000-000000000004'], '{"subject_id": "science"}'))$$, 'isn''t enrolled in',
  'A student must be studying that subject');
select tests.throws($$select save_extra_class(tests.xp(tests.mon(), '19:00', 50, '10000000-0000-0000-0000-000000000003',
  array['30000000-0000-0000-0000-000000000004']))$$, 'has left Pencil Maths', 'A teacher who has left can''t be chosen');
select tests.throws($$select save_extra_class(tests.xp(tests.mon(), '19:00', 7, '10000000-0000-0000-0000-000000000001',
  array['30000000-0000-0000-0000-000000000004']))$$, 'how long', 'The length must be a sensible number of minutes');
select tests.throws($$select save_extra_class(tests.xp(tests.mon(), '19:00', 60, '10000000-0000-0000-0000-000000000001',
  array['30000000-0000-0000-0000-000000000004'], '{"kind": "party"}'))$$, 'type of class', 'The type must be one of the four');

-- Clash rules ----------------------------------------------------------------------------------------------------
select tests.throws($$select save_extra_class(tests.xp(tests.mon(), '16:00', 60, '10000000-0000-0000-0000-000000000001',
  array['30000000-0000-0000-0000-000000000004']))$$, 'Tom One teaches TB-1 every Monday at 16:00',
  'The teacher''s weekly class at the same start time is refused, with the batch named');
select tests.eq((extra_class_check(jsonb_build_object('teacher_id', '10000000-0000-0000-0000-000000000001',
  'class_date', tests.mon(), 'start_time', '16:30', 'length_minutes', 30,
  'students', jsonb_build_array('30000000-0000-0000-0000-000000000004')))->'warnings')->>0,
  'Tom One teaches TB-1 on Mondays at 16:00, which overlaps this class.',
  'A weekly class that overlaps is a warning that names it');
select tests.throws($$select save_extra_class(tests.xp(tests.mon(), '16:30', 30, '10000000-0000-0000-0000-000000000001',
  array['30000000-0000-0000-0000-000000000004']))$$, 'Create anyway', 'A warning stops the booking until "Create anyway" is ticked');
select tests.lives($$select set_config('t.x2', save_extra_class(tests.xp(tests.mon(), '16:30', 30,
  '10000000-0000-0000-0000-000000000001', array['30000000-0000-0000-0000-000000000004'], '{"override": true}'))->>'id', false)$$,
  'With "Create anyway" it is created');
select tests.eq((select detail->'warnings'->>0 from extra_class_events where extra_class_id = current_setting('t.x2')::uuid
                 and event = 'clash_overridden'),
  'Tom One teaches TB-1 on Mondays at 16:00, which overlaps this class.', 'The overridden warning is kept in the history');
select tests.throws($$select save_extra_class(tests.xp(tests.mon(), '18:30', 60, '10000000-0000-0000-0000-000000000002',
  array['30000000-0000-0000-0000-000000000001']))$$, 'Tia Two already has extra class X-',
  'The teacher''s other extra class at an overlapping time is refused');
select tests.throws($$select save_extra_class(tests.xp(tests.mon(), '18:15', 45, '10000000-0000-0000-0000-000000000001',
  array['30000000-0000-0000-0000-000000000004']))$$, 'Max Three already has extra class X-',
  'A student''s other extra class at an overlapping time is refused');
select tests.lives($$select save_extra_class(tests.xp(tests.mon(), '19:00', 60, '10000000-0000-0000-0000-000000000002',
  array['30000000-0000-0000-0000-000000000004']))$$, 'Back to back (18:00–19:00, then 19:00) is fine');
select tests.ok((extra_class_check(jsonb_build_object('teacher_id', '10000000-0000-0000-0000-000000000002',
  'class_date', tests.mon(), 'start_time', '15:30', 'length_minutes', 60,
  'students', jsonb_build_array('30000000-0000-0000-0000-000000000001')))->'warnings')::text
  like '%Sam One has their TB-1 class on Mondays at 16:00.%', 'A student''s own weekly class at that time is a warning');
select tests.eq(jsonb_array_length(extra_class_check(jsonb_build_object('teacher_id', '10000000-0000-0000-0000-000000000002',
  'class_date', tests.mon() + 1, 'start_time', '18:00', 'length_minutes', 60,
  'students', jsonb_build_array('30000000-0000-0000-0000-000000000001')))->'errors'), 0, 'A free time has no problems');
select tests.as_owner();
select tests.eq(extra_start_at('2027-07-05', '16:00'), '2027-07-05 15:00+00'::timestamptz, 'Summer: 16:00 UK is 15:00 UTC');
select tests.eq(extra_start_at('2027-01-04', '16:00'), '2027-01-04 16:00+00'::timestamptz, 'Winter: 16:00 UK is 16:00 UTC');

-- Changing it: version check and reasons ---------------------------------------------------------------------
select tests.as('admin');
select tests.throws($$select save_extra_class(tests.xp(tests.mon(), '18:00', 60, '10000000-0000-0000-0000-000000000002',
  array['30000000-0000-0000-0000-000000000004'], jsonb_build_object('id', current_setting('t.x1'), 'version', 99)))$$,
  'Reload the page', 'A change based on an old version is stopped, so nothing is overwritten');
select tests.throws($$select save_extra_class(tests.xp(tests.mon() + 1, '18:00', 60, '10000000-0000-0000-0000-000000000002',
  array['30000000-0000-0000-0000-000000000004'], jsonb_build_object('id', current_setting('t.x1'), 'version', 1)))$$,
  'Give a reason for moving', 'Moving a class needs a reason');
select tests.lives($$select save_extra_class(tests.xp(tests.mon() + 1, '18:00', 60, '10000000-0000-0000-0000-000000000002',
  array['30000000-0000-0000-0000-000000000004'], jsonb_build_object('id', current_setting('t.x1'), 'version', 1,
  'reason', 'Family asked', 'note', 'Fractions', 'note_for_family', false)))$$, 'With a reason it is moved');
select tests.as_owner();
select tests.eq((select reason from extra_class_events where extra_class_id = current_setting('t.x1')::uuid and event = 'rescheduled'),
  'Family asked', 'The move and its reason are in the history');
select tests.eq((select version from extra_classes where id = current_setting('t.x1')::uuid), 2, 'The version goes up');

-- Who sees what ------------------------------------------------------------------------------------------------
select tests.as('teacher2');
select tests.eq(extra_class_detail(current_setting('t.x1')::uuid)->>'teacher', 'Tia Two', 'The class''s teacher can open it');
select tests.eq((extra_class_detail(current_setting('t.x1')::uuid)->'students'->0->>'parent_phone'), null,
  'A teacher doesn''t get the family''s phone');
select tests.eq((select count(*) from extra_classes), 0::bigint, 'A teacher can''t read the table directly');
select tests.as('teacher1');
select tests.throws($$select extra_class_detail(current_setting('t.x1')::uuid)$$, 'not found', 'Another teacher can''t open it');
select tests.eq((extra_class_list('{}')->>'total')::int, 1, 'A teacher''s list has only their own extra classes');
select tests.as('family');
select tests.throws($$select extra_class_list('{}')$$, 'Not allowed', 'A family can''t list extra classes');
select tests.eq((select count(*) from extra_classes), 0::bigint, 'A family can''t read the table');
select tests.as(null);
select tests.throws($$select count(*) from extra_classes$$, 'permission denied', 'Nobody signed out can read it');
select tests.as('office');
select tests.eq((extra_class_list('{}')->>'total')::int, 3, 'Staff list every extra class');
select tests.eq((extra_class_list(jsonb_build_object('student', '30000000-0000-0000-0000-000000000004', 'teacher',
  '10000000-0000-0000-0000-000000000002'))->>'total')::int, 2, 'The list filters by student and teacher');
select tests.eq((extra_class_list('{}')->'summary'->>'upcoming')::int, 3, 'The totals count the upcoming classes');
select tests.throws($$update extra_classes set note = 'x'$$, 'permission denied', 'Staff can''t change the table directly');
select tests.throws($$insert into extra_class_events (extra_class_id, event) values (current_setting('t.x1')::uuid, 'booked')$$,
  'permission denied', 'Staff can''t write to the history');
select tests.as_owner();
select tests.throws($$delete from extra_classes where id = current_setting('t.x1')::uuid$$, 'can''t be deleted',
  'Extra classes are never deleted, even from the SQL Editor');
select tests.throws($$update extra_class_events set reason = 'x'$$, 'history can''t be changed', 'The history can''t be edited');
select tests.throws($$delete from extra_class_events$$, 'history can''t be changed', 'The history can''t be deleted');

-- Join class and the register -------------------------------------------------------------------------------------
select set_config('t.live', tests.make_class(now() - interval '5 minutes', 60, '10000000-0000-0000-0000-000000000001',
  array['30000000-0000-0000-0000-000000000002'])::text, false);
select set_config('t.late', tests.make_class(now() - interval '20 minutes', 60, '10000000-0000-0000-0000-000000000001',
  array['30000000-0000-0000-0000-000000000003'])::text, false);
select set_config('t.soon', tests.make_class(now() + interval '2 hours', 60, '10000000-0000-0000-0000-000000000001',
  array['30000000-0000-0000-0000-000000000002'])::text, false);
select set_config('t.past', tests.make_class(now() - interval '3 hours', 60, '10000000-0000-0000-0000-000000000001',
  array['30000000-0000-0000-0000-000000000002', '30000000-0000-0000-0000-000000000003'])::text, false);
select tests.eq(extra_class_status(current_setting('t.live')::uuid), 'live', 'A class on now is Live now');
select tests.eq(extra_class_status(current_setting('t.past')::uuid), 'to_mark', 'A finished class with no register is To mark');

select tests.as('family');   -- Kim
select tests.eq(join_extra_class(current_setting('t.live')::uuid)->>'attendance', 'present', 'Joining in time checks in as Present');
select tests.eq(join_extra_class(current_setting('t.live')::uuid)->>'attendance', 'already', 'A second press changes nothing');
select tests.eq(join_extra_class(current_setting('t.soon')::uuid)->>'attendance', 'outside',
  'Two hours early nothing is recorded');
select tests.throws($$select join_extra_class(current_setting('t.late')::uuid)$$, 'not one of your classes',
  'A student can''t join someone else''s extra class');
select tests.eq((my_extra_classes()->'upcoming'->0->>'in_window')::boolean, true, 'My classes shows the class as open now');
select tests.as('lee');
select tests.eq(join_extra_class(current_setting('t.late')::uuid)->>'attendance', 'late', 'Joining after 10 minutes is Late');
select tests.as_owner();
select tests.eq((select mark_source::text || ' ' || mark::text from extra_class_students
                 where extra_class_id = current_setting('t.live')::uuid), 'link present', 'The check-in is saved as a portal check-in');
select tests.eq((select count(*) from extra_class_events where extra_class_id = current_setting('t.live')::uuid and event = 'check_in'),
  1::bigint, 'The check-in is in the history once');

select tests.as('teacher2');
select tests.throws($$select save_extra_register(current_setting('t.live')::uuid,
  '[{"student_id": "30000000-0000-0000-0000-000000000002", "status": "present"}]')$$, 'your own extra classes',
  'Another teacher can''t take the register');
select tests.as('teacher1');
select tests.eq(save_extra_register(current_setting('t.live')::uuid,
  '[{"student_id": "30000000-0000-0000-0000-000000000002", "status": "present"}]'), 1, 'The teacher confirms the check-in');
select tests.throws($$select save_extra_register(current_setting('t.live')::uuid,
  '[{"student_id": "30000000-0000-0000-0000-000000000002", "status": "absent"}]')$$, 'Give a reason for changing Kim One to Absent',
  'Changing a saved mark needs a reason');
select tests.eq(save_extra_register(current_setting('t.live')::uuid,
  '[{"student_id": "30000000-0000-0000-0000-000000000002", "status": "late", "reason": "Came in at 17:20"}]'), 1,
  'With a reason the mark is changed');
select tests.throws($$select save_extra_register(current_setting('t.soon')::uuid,
  '[{"student_id": "30000000-0000-0000-0000-000000000002", "status": "present"}]')$$, 'Attendance opens',
  'The register can''t be taken before the class');
select tests.throws($$select save_extra_register(current_setting('t.live')::uuid,
  '[{"student_id": "30000000-0000-0000-0000-000000000001", "status": "present"}]')$$, 'not on this class',
  'Only students on the class can be marked');
select tests.eq(save_extra_register(current_setting('t.past')::uuid,
  '[{"student_id": "30000000-0000-0000-0000-000000000002", "status": "absent"}, {"student_id": "30000000-0000-0000-0000-000000000003", "status": "absent"}]'),
  2, 'Marking everyone absent');
select tests.as_owner();
select tests.eq(extra_class_status(current_setting('t.past')::uuid), 'no_show', 'Everyone absent makes it a No-show');
select tests.eq((select reason from extra_class_events where extra_class_id = current_setting('t.live')::uuid and event = 'mark'
                 order by id desc limit 1), 'Came in at 17:20', 'The mark change and its reason are in the history');
select tests.eq((select done_by from extra_class_events where extra_class_id = current_setting('t.live')::uuid and event = 'mark'
                 order by id desc limit 1), 'b0000000-0000-0000-0000-000000000001'::uuid, 'The history says the teacher did it');

-- Cancel and restore ------------------------------------------------------------------------------------------
select tests.as('office');
select tests.throws($$select cancel_extra_class(current_setting('t.soon')::uuid, 1, 'family', '')$$, 'Give a reason',
  'Cancelling needs a reason');
select tests.throws($$select cancel_extra_class(current_setting('t.soon')::uuid, 1, 'nobody', 'x')$$, 'who asked',
  'Cancelling needs who asked');
select tests.lives($$select cancel_extra_class(current_setting('t.soon')::uuid, 1, 'family', 'Ill')$$, 'Staff can cancel');
select tests.eq(extra_class_detail(current_setting('t.soon')::uuid)->>'status', 'cancelled', 'It is Cancelled');
select tests.throws($$select cancel_extra_class(current_setting('t.live')::uuid, 1, 'office', 'x')$$, 'Attendance for this class',
  'A class whose register was taken can''t be cancelled');
select tests.throws($$select cancel_extra_class(current_setting('t.past')::uuid, 1, 'office', 'x')$$, 'already finished',
  'A finished class can''t be cancelled');
select tests.as('family');
select tests.throws($$select join_extra_class(current_setting('t.soon')::uuid)$$, 'cancelled', 'A cancelled class can''t be joined');
select tests.eq((select (x->>'cancelled')::boolean from jsonb_array_elements(my_extra_classes()->'upcoming') x
                 where x->>'id' = current_setting('t.soon')), true, 'The family sees it as Cancelled');
select tests.as('teacher1');
select tests.throws($$select restore_extra_class(current_setting('t.soon')::uuid, 2)$$, 'Only staff', 'A teacher can''t restore');
select tests.as('office');
select tests.lives($$select restore_extra_class(current_setting('t.soon')::uuid, 2)$$, 'Staff can restore a class before it starts');
select tests.eq(extra_class_detail(current_setting('t.soon')::uuid)->>'status', 'upcoming', 'It is Upcoming again');
select tests.as_owner();
select tests.eq((select string_agg(event, ',' order by id) from extra_class_events where extra_class_id = current_setting('t.soon')::uuid),
  'booked,cancelled,restored', 'Cancel and restore are in the history');
select tests.eq((select reason from extra_class_events where extra_class_id = current_setting('t.soon')::uuid and event = 'cancelled'),
  'Ill', 'The cancel reason is kept');

-- A catch-up for a missed class ----------------------------------------------------------------------------------
insert into class_sessions (id, batch_id, class_date, start_time)
values ('90000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001', current_date - 7, '16:00');
insert into attendance (session_id, student_id, status) values
  ('90000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001', 'absent'),
  ('90000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000002', 'present');
select tests.as('office');
select tests.throws($$select save_extra_class(tests.xp(tests.mon() + 2, '17:00', 60, '10000000-0000-0000-0000-000000000001',
  array[]::text[], '{"students": [{"student_id": "30000000-0000-0000-0000-000000000002", "missed_session_id": "90000000-0000-0000-0000-000000000001"}]}'))$$,
  'isn''t one of their absences', 'A catch-up must be for a class the student missed');
select tests.lives($$select set_config('t.cu', save_extra_class(tests.xp(tests.mon() + 2, '17:00', 60, '10000000-0000-0000-0000-000000000001',
  array[]::text[], '{"students": [{"student_id": "30000000-0000-0000-0000-000000000001", "missed_session_id": "90000000-0000-0000-0000-000000000001"}]}'))->>'id', false)$$,
  'A catch-up for a missed class is booked');
select tests.eq((extra_class_detail(current_setting('t.cu')::uuid)->'students'->0->>'missed_batch'), 'TB-1',
  'The class shows which batch class it makes up');
select tests.eq((extra_class_detail(current_setting('t.cu')::uuid)->'students'->0->>'parent_phone'), '07000 000001',
  'Staff get the family''s phone for WhatsApp');
select tests.eq((extra_class_list('{"catch_up": true}')->>'total')::int, 1, 'The list can show catch-ups only');

-- A student who leaves --------------------------------------------------------------------------------------------
select tests.lives($$select set_config('t.shared', save_extra_class(tests.xp(tests.mon() + 3, '18:00', 60, '10000000-0000-0000-0000-000000000002',
  array['30000000-0000-0000-0000-000000000004', '30000000-0000-0000-0000-000000000003']))->>'id', false)$$,
  'Two students can be on one extra class');
update students set status = 'left' where id = '30000000-0000-0000-0000-000000000004';   -- Max leaves
select tests.as_owner();
select tests.eq((select cancel_reason from extra_classes where id = current_setting('t.x1')::uuid), 'Student left',
  'A class with only the student who left is cancelled');
select tests.eq((select string_agg(student_id::text, ',') from extra_class_students where extra_class_id = current_setting('t.shared')::uuid),
  '30000000-0000-0000-0000-000000000003', 'On a shared class only the student who left is taken off');
select tests.eq((select reason from extra_class_events where extra_class_id = current_setting('t.shared')::uuid and event = 'student_removed'),
  'Student left', 'Taking them off is in the history, with the reason');
select tests.eq((select cancelled_at from extra_classes where id = current_setting('t.shared')::uuid), null, 'The shared class goes ahead');

-- The student / family view ----------------------------------------------------------------------------------------
select tests.as('family');
select tests.eq((select count(*) from jsonb_array_elements(my_extra_classes()->'taken')), 1::bigint, 'Kim sees the class she has taken');
select tests.eq((my_extra_classes()->>'total')::int, 1, 'Kim''s total counts the marked class');
select tests.eq((select count(*) from jsonb_array_elements(my_extra_classes()->'upcoming') x where x->>'id' = current_setting('t.late')),
  0::bigint, 'Kim doesn''t see Lee''s class');
select tests.as('lee');
select tests.eq((select x->>'note' from jsonb_array_elements(my_extra_classes()->'upcoming') x
                 where x->>'id' = current_setting('t.shared')), null, 'The office note is hidden unless shown to the family');

-- History, attention, teacher changes -------------------------------------------------------------------------
select tests.as('office');
select tests.ok((extra_class_history(jsonb_build_object('code', (select code from extra_classes where id = current_setting('t.x1')::uuid)))->>'total')::int >= 3,
  'The history can be filtered by class code');
select tests.eq((extra_class_history('{"event": "cancelled"}')->>'total')::int, 4,
  'The history can be filtered by event (1 cancelled by staff, 3 when Max left)');
select tests.eq(jsonb_array_length(extra_class_attention()->'to_mark') >= 0, true, 'Staff see what needs attention');
select tests.eq((select count(*) from jsonb_array_elements(extra_class_attention()->'no_shows') x
                 where x->>'id' = current_setting('t.past')), 0::bigint,
  'A no-show drops off Needs attention once its students are booked again');
select tests.as_owner();
delete from extra_class_students where extra_class_id in (current_setting('t.soon')::uuid, current_setting('t.live')::uuid, current_setting('t.shared')::uuid, current_setting('t.late')::uuid)
  and student_id in ('30000000-0000-0000-0000-000000000002', '30000000-0000-0000-0000-000000000003');
select tests.as('office');
select tests.eq((select count(*) from jsonb_array_elements(extra_class_attention()->'no_shows') x
                 where x->>'id' = current_setting('t.past')), 1::bigint, 'A no-show not booked again needs attention');
select tests.as('teacher1');
select tests.eq(extra_class_attention(), null, 'A teacher doesn''t get the office''s attention list');
select tests.ok((extra_class_history('{}')->>'total')::int > 0
  and not exists (select 1 from jsonb_array_elements(extra_class_history('{}')->'rows') x where x->>'teacher' <> 'Tom One'),
  'A teacher''s history has only their own classes');
select tests.as('teacher2');
select tests.ok((select bool_or(x->>'event' = 'booked') from jsonb_array_elements(teacher_extra_changes()) x),
  'The teacher sees what the office booked for them');
select tests.as('office');
select tests.eq(teacher_extra_changes(), '[]'::jsonb, 'Staff get no teacher changes list');

-- Changes from the 15 Nov review ----------------------------------------------------------------------------------
-- The version also covers who is on the class, so an older form can't take off a student added since.
select tests.as_owner();
select tests.eq((select version from extra_classes where id = current_setting('t.past')::uuid), 1,
  'Check-ins and register marks don''t change the version');
with i as (
  insert into extra_classes (subject_id, teacher_id, starts_at, length_minutes, kind, created_at)
  values ('maths', '10000000-0000-0000-0000-000000000002', extra_start_at(tests.mon() + 3, '10:00'), 60, 'catch_up',
          now() - interval '1 day')
  returning id)
select set_config('t.y', id::text, false) from i;
insert into extra_class_students (extra_class_id, student_id) values (current_setting('t.y')::uuid, '30000000-0000-0000-0000-000000000003');
insert into extra_class_students (extra_class_id, student_id) values (current_setting('t.y')::uuid, '30000000-0000-0000-0000-000000000001');
select tests.eq((select version from extra_classes where id = current_setting('t.y')::uuid), 3,
  'Adding a student to a class raises its version');
select tests.as('admin');
select tests.throws($$select save_extra_class(tests.xp(tests.mon() + 3, '10:00', 60, '10000000-0000-0000-0000-000000000002',
  array['30000000-0000-0000-0000-000000000003'], jsonb_build_object('id', current_setting('t.y'), 'version', 2)))$$,
  'Reload the page', 'A form opened before a student was added can''t take them off again');
select tests.as_owner();
delete from extra_class_students where extra_class_id = current_setting('t.y')::uuid and student_id = '30000000-0000-0000-0000-000000000001';
select tests.eq((select version from extra_classes where id = current_setting('t.y')::uuid), 4,
  'Taking a student off raises the version');

-- Batch class times are checked against the teacher's extra classes too.
select set_config('t.z', tests.make_class(extra_start_at(tests.mon() + 2, '11:00'), 60, '10000000-0000-0000-0000-000000000001',
  array['30000000-0000-0000-0000-000000000001'])::text, false);
select tests.throws($$insert into batch_slots (batch_id, weekday, start_time)
  values ('40000000-0000-0000-0000-000000000001', 3, '11:30')$$, 'Tom One has extra class X-',
  'A batch class time that starts during the teacher''s extra class is refused, with the class named');
select tests.lives($$insert into batch_slots (batch_id, weekday, start_time)
  values ('40000000-0000-0000-0000-000000000001', 3, '12:00')$$, 'A batch class time just after the extra class is fine');
update extra_classes set cancelled_at = now(), cancel_asked_by = 'office', cancel_reason = 'Test' where id = current_setting('t.z')::uuid;
select tests.lives($$update batch_slots set start_time = '11:30'
  where batch_id = '40000000-0000-0000-0000-000000000001' and weekday = 3$$, 'A cancelled extra class doesn''t block a batch time');
