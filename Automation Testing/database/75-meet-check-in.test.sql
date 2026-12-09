-- Checked in from Google Meet (20261119000002_meet_check_in.sql, guide 21 section 15): the server saves what Meet
-- saw (save_meet_check), a student's first join decides Present or Late, a Join class press counts only when Meet
-- can't see the class, staff marks always win, and the teacher's join is recorded and can be corrected by staff.
-- Fixtures: TB-1 (Tom, Monday 16:00) with Sam 30..01 and Kim 30..02; TB-2 (Tia, Monday 16:00 and Thursday 17:00)
-- with Lee 30..03. mon1/mon2/mon3 = the Mondays one, two and three weeks ago; thu1 = the Thursday after mon1.

select tests.as_owner();
select (current_date - (extract(isodow from current_date)::int - 1) - 7)::text as mon1 \gset
select (:'mon1'::date - 7)::text as mon2 \gset
select (:'mon1'::date - 14)::text as mon3 \gset
select (:'mon1'::date + 3)::text as thu1 \gset
update enrolments set started_on = :'mon3'::date - 28;
create function pg_temp.uk(d text, t time) returns timestamptz language sql as $$
  select (d::date + t) at time zone 'Europe/London'
$$;
-- What the server sends for one weekly class.
create function pg_temp.batch_check(p_batch text, d text, p_state text, p_final boolean, p_unknown int,
  p_students jsonb, p_teacher jsonb) returns jsonb language sql as $$
  select save_meet_check(jsonb_build_object('kind', 'batch', 'batch_id', p_batch, 'class_date', d, 'state', p_state,
    'final', p_final, 'calls', 1, 'unknown', p_unknown, 'students', p_students, 'teacher', p_teacher))
$$;
create function pg_temp.mark(d text, p_student text) returns text language sql as $$
  select a.status || ' ' || a.source from attendance a join class_sessions cs on cs.id = a.session_id
  where cs.batch_id = '40000000-0000-0000-0000-000000000001' and cs.class_date = d::date and a.student_id = p_student::uuid
$$;
insert into batch_meet_rooms (batch_id, space_name) values ('40000000-0000-0000-0000-000000000001', 'spaces/TB1room');

-- 1. Only the server saves what Meet saw ------------------------------------------------------------------------
select tests.as('admin');
select tests.throws($$select save_meet_check('{"kind":"batch"}'::jsonb)$$, 'permission denied', 'Staff can''t save Meet check-ins directly');
select tests.throws($$select * from meet_checks_due(7, 3)$$, 'permission denied', 'Staff can''t run the catch-up list');
select tests.throws($$insert into meet_checks (batch_id, class_date, state) values ('40000000-0000-0000-0000-000000000001', current_date, 'seen')$$,
  'permission denied', 'Staff can''t write Meet checks');
select tests.throws($$insert into teacher_class_attendance (extra_class_id, teacher_id, starts_at, meet_status, status)
  values (gen_random_uuid(), '10000000-0000-0000-0000-000000000001', now(), 'on_time', 'on_time')$$,
  'permission denied', 'Staff can''t write a teacher''s record directly');
select tests.as('teacher1');
select tests.throws($$select save_meet_check('{"kind":"batch"}'::jsonb)$$, 'permission denied', 'A teacher can''t save Meet check-ins');
select tests.as('family');
select tests.throws($$select save_meet_check('{"kind":"batch"}'::jsonb)$$, 'permission denied', 'A family can''t save Meet check-ins');

-- 2. Meet saw the call and nobody pressed Join class ------------------------------------------------------------
select tests.as_owner();
select pg_temp.batch_check('40000000-0000-0000-0000-000000000001', :'mon1', 'seen', false, 0,
  jsonb_build_array(jsonb_build_object('id', '30000000-0000-0000-0000-000000000001', 'first_join', pg_temp.uk(:'mon1', '15:50'))),
  jsonb_build_object('id', '10000000-0000-0000-0000-000000000001', 'first_join', pg_temp.uk(:'mon1', '16:03')));
select tests.ok(exists (select 1 from class_sessions where batch_id = '40000000-0000-0000-0000-000000000001' and class_date = :'mon1'),
  'A Meet call with no Join class press still makes that day''s attendance');
select tests.eq(pg_temp.mark(:'mon1', '30000000-0000-0000-0000-000000000001'), 'present link',
  'A student who joined the call before the start is checked in as Present');
select tests.eq((select a.meet_joined_at from attendance a join class_sessions cs on cs.id = a.session_id
                 where cs.class_date = :'mon1' and a.student_id = '30000000-0000-0000-0000-000000000001'), pg_temp.uk(:'mon1', '15:50'),
  'Meet''s join time is saved beside the mark');
select tests.eq(pg_temp.mark(:'mon1', '30000000-0000-0000-0000-000000000002'), 'absent auto',
  'A student Meet didn''t see is on the attendance as "has not checked in"');
select tests.eq((select status || ' ' || source from teacher_class_attendance
                 where batch_id = '40000000-0000-0000-0000-000000000001' and class_date = :'mon1'), 'on_time meet',
  'A teacher who joined 3 minutes after the start is on time');

-- 3. Present or Late from the first join --------------------------------------------------------------------------
select pg_temp.batch_check('40000000-0000-0000-0000-000000000001', :'mon1', 'seen', false, 0,
  jsonb_build_array(jsonb_build_object('id', '30000000-0000-0000-0000-000000000002', 'first_join', pg_temp.uk(:'mon1', '16:11'))),
  jsonb_build_object('id', '10000000-0000-0000-0000-000000000001', 'first_join', pg_temp.uk(:'mon1', '16:05')));
select tests.eq(pg_temp.mark(:'mon1', '30000000-0000-0000-0000-000000000002'), 'late link',
  'A student whose first join is 11 minutes after the start is Late');
select tests.eq((select status from teacher_class_attendance where batch_id = '40000000-0000-0000-0000-000000000001' and class_date = :'mon1'),
  'on_time', 'A teacher joining exactly 5 minutes after the start is still on time');
select pg_temp.batch_check('40000000-0000-0000-0000-000000000001', :'mon1', 'seen', false, 0,
  jsonb_build_array(jsonb_build_object('id', '30000000-0000-0000-0000-000000000002', 'first_join', pg_temp.uk(:'mon1', '16:09'))),
  jsonb_build_object('id', '10000000-0000-0000-0000-000000000001', 'first_join', pg_temp.uk(:'mon1', '16:05:01')));
select tests.eq(pg_temp.mark(:'mon1', '30000000-0000-0000-0000-000000000002'), 'present link',
  'An earlier join found later (another call in the same class) makes them Present');
select tests.eq((select status from teacher_class_attendance where batch_id = '40000000-0000-0000-0000-000000000001' and class_date = :'mon1'),
  'late', 'A teacher joining more than 5 minutes after the start is late');
select pg_temp.batch_check('40000000-0000-0000-0000-000000000001', :'mon1', 'seen', false, 0,
  jsonb_build_array(jsonb_build_object('id', '30000000-0000-0000-0000-000000000002', 'first_join', pg_temp.uk(:'mon1', '16:30'))), null);
select tests.eq(pg_temp.mark(:'mon1', '30000000-0000-0000-0000-000000000002'), 'present link',
  'A later join never makes the first one count less');
select tests.eq((select first_join from teacher_class_attendance where batch_id = '40000000-0000-0000-0000-000000000001' and class_date = :'mon1'),
  pg_temp.uk(:'mon1', '16:05:01'), 'Before the class ends, a check that doesn''t see the teacher leaves their record alone');

-- Only the batch's own students and teacher -----------------------------------------------------------------------
select pg_temp.batch_check('40000000-0000-0000-0000-000000000001', :'mon1', 'seen', false, 0,
  jsonb_build_array(jsonb_build_object('id', '30000000-0000-0000-0000-000000000003', 'first_join', pg_temp.uk(:'mon1', '16:00'))), null);
select tests.eq(pg_temp.mark(:'mon1', '30000000-0000-0000-0000-000000000003'), null, 'A student from another batch is ignored');
select tests.throws($$select pg_temp.batch_check('40000000-0000-0000-0000-000000000001', '$$ || :'mon1' || $$', 'seen', false, 0, '[]',
  jsonb_build_object('id', '10000000-0000-0000-0000-000000000002', 'first_join', now()))$$, 'not this class''s teacher',
  'Another teacher can''t be saved as this class''s teacher');
select tests.throws($$select pg_temp.batch_check('40000000-0000-0000-0000-000000000001', '$$ || :'mon1' || $$', 'maybe', false, 0, '[]', null)$$,
  'Unknown Meet state', 'An unknown Meet state is refused');
select tests.throws($$select pg_temp.batch_check('40000000-0000-0000-0000-000000000001', '$$ || :'thu1' || $$', 'seen', false, 0, '[]', null)$$,
  'no class on that day', 'A day the batch has no class is refused');

-- A link taken away: the server asks Google afresh and sends everyone it sees now ("replace"), so an earlier wrong
-- match is forgotten.
select save_meet_check(jsonb_build_object('kind', 'batch', 'batch_id', '40000000-0000-0000-0000-000000000001', 'class_date', :'mon1',
  'state', 'seen', 'final', false, 'replace', true, 'unknown', 0,
  'students', jsonb_build_array(jsonb_build_object('id', '30000000-0000-0000-0000-000000000001', 'first_join', pg_temp.uk(:'mon1', '15:50')))));
select tests.eq(pg_temp.mark(:'mon1', '30000000-0000-0000-0000-000000000002'), 'absent auto',
  'Asked afresh, a student Meet no longer sees (a wrong link taken away) goes back to "has not checked in"');
select tests.eq((select a.meet_joined_at from attendance a join class_sessions cs on cs.id = a.session_id
                 where cs.class_date = :'mon1' and a.student_id = '30000000-0000-0000-0000-000000000002'), null,
  '…and their Meet join time is forgotten');
select tests.eq(pg_temp.mark(:'mon1', '30000000-0000-0000-0000-000000000001'), 'present link', '…while a student Meet still sees stays checked in');

-- 4. A Join class press counts only when Meet can't see the class -------------------------------------------------
select record_class_join('40000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001', pg_temp.uk(:'mon2', '16:01'));
select record_class_join('40000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000002', pg_temp.uk(:'mon2', '16:02'));
select pg_temp.batch_check('40000000-0000-0000-0000-000000000001', :'mon2', 'seen', true, 1,
  jsonb_build_array(jsonb_build_object('id', '30000000-0000-0000-0000-000000000002', 'first_join', pg_temp.uk(:'mon2', '16:03'))), null);
select tests.eq(pg_temp.mark(:'mon2', '30000000-0000-0000-0000-000000000001'), 'present link',
  'A press with no join in Meet still counts while someone in the call is unidentified (it may be them)');
select pg_temp.batch_check('40000000-0000-0000-0000-000000000001', :'mon2', 'seen', true, 0,
  jsonb_build_array(jsonb_build_object('id', '30000000-0000-0000-0000-000000000002', 'first_join', pg_temp.uk(:'mon2', '16:03'))), null);
select tests.eq(pg_temp.mark(:'mon2', '30000000-0000-0000-0000-000000000001'), 'absent auto',
  'Once the class is over and everyone in the call is known, a press with no join in Meet doesn''t count');
select tests.ok((select a.joined_at is not null from attendance a join class_sessions cs on cs.id = a.session_id
                 where cs.class_date = :'mon2' and a.student_id = '30000000-0000-0000-0000-000000000001'),
  'The press time is kept, so staff can still see they pressed');
select tests.eq(pg_temp.mark(:'mon2', '30000000-0000-0000-0000-000000000002'), 'present link',
  'A student who pressed and joined the call stays checked in');
select tests.eq((select final from meet_checks where batch_id = '40000000-0000-0000-0000-000000000001' and class_date = :'mon2'),
  true, 'The class is marked as finally checked');
select tests.eq((select status || ' ' || meet_status from teacher_class_attendance
                 where batch_id = '40000000-0000-0000-0000-000000000001' and class_date = :'mon2'), 'not_seen not_seen',
  'A teacher Meet never saw in a finished class is "not seen"');
select pg_temp.batch_check('40000000-0000-0000-0000-000000000001', :'mon2', 'seen', false, 0, '[]', null);
select tests.eq((select final from meet_checks where batch_id = '40000000-0000-0000-0000-000000000001' and class_date = :'mon2'),
  true, 'A final class stays final');

-- Meet can't see the class: the press counts.
select record_class_join('40000000-0000-0000-0000-000000000002', '30000000-0000-0000-0000-000000000003', pg_temp.uk(:'thu1', '17:02'));
select save_meet_check(jsonb_build_object('kind', 'batch', 'batch_id', '40000000-0000-0000-0000-000000000002', 'class_date', :'thu1',
  'state', 'no_call', 'final', true, 'students', '[]'::jsonb));
select tests.eq((select a.status || ' ' || a.source from attendance a join class_sessions cs on cs.id = a.session_id
                 where cs.batch_id = '40000000-0000-0000-0000-000000000002' and cs.class_date = :'thu1'
                   and a.student_id = '30000000-0000-0000-0000-000000000003'), 'present link',
  'When nobody started the Meet room, the Join class press counts');
select tests.eq((select count(*) from teacher_class_attendance where batch_id = '40000000-0000-0000-0000-000000000002'), 0::bigint,
  'No teacher record is made for a class Meet couldn''t see');
select save_meet_check(jsonb_build_object('kind', 'batch', 'batch_id', '40000000-0000-0000-0000-000000000002', 'class_date', :'mon3',
  'state', 'no_call', 'final', true));
select tests.eq((select count(*) from class_sessions where batch_id = '40000000-0000-0000-0000-000000000002' and class_date = :'mon3'),
  0::bigint, 'A day with no call and no press gets no attendance (holidays never count as absences)');

-- 5. A mark saved by staff or the teacher always wins --------------------------------------------------------------
insert into class_sessions (batch_id, class_date, start_time) values ('40000000-0000-0000-0000-000000000001', :'mon3', '16:00');
insert into attendance (session_id, student_id, status, source)
  select id, '30000000-0000-0000-0000-000000000001', 'absent', 'staff' from class_sessions
  where batch_id = '40000000-0000-0000-0000-000000000001' and class_date = :'mon3';
select pg_temp.batch_check('40000000-0000-0000-0000-000000000001', :'mon3', 'seen', true, 0,
  jsonb_build_array(jsonb_build_object('id', '30000000-0000-0000-0000-000000000001', 'first_join', pg_temp.uk(:'mon3', '16:00'))), null);
select tests.eq(pg_temp.mark(:'mon3', '30000000-0000-0000-0000-000000000001'), 'absent staff', 'Meet never changes a saved mark');
select tests.ok((select a.meet_joined_at is not null from attendance a join class_sessions cs on cs.id = a.session_id
                 where cs.class_date = :'mon3' and a.student_id = '30000000-0000-0000-0000-000000000001'),
  'Meet''s join time is still added beside a saved mark, as evidence');
select tests.eq((select count(*) from attendance_changes c join class_sessions cs on cs.id = c.session_id
                 where cs.batch_id = '40000000-0000-0000-0000-000000000001' and cs.class_date in (:'mon1', :'mon2')), 0::bigint,
  'Meet check-ins are not written as staff changes');

-- 6. Staff correct a teacher's record -----------------------------------------------------------------------------
select id as rec from teacher_class_attendance where batch_id = '40000000-0000-0000-0000-000000000001' and class_date = :'mon2' \gset
select tests.as('teacher1');
select tests.throws('select correct_teacher_attendance(' || :rec || ', ''on_time'', ''Was teaching from the office'')',
  'Only staff', 'A teacher can''t correct their own record');
select tests.as('office');
select tests.throws('select correct_teacher_attendance(' || :rec || ', ''on_time'', ''  '')', 'reason', 'A correction needs a reason');
select tests.throws('select correct_teacher_attendance(' || :rec || ', ''not_seen'', ''x'')', 'On time, Late or Absent',
  'Staff can only choose On time, Late or Absent');
select tests.eq(correct_teacher_attendance(:rec, 'on_time', 'Joined from another Google account'), 1, 'Staff can correct a teacher''s record');
select tests.as_owner();
select tests.eq((select status || ' ' || source || ' ' || meet_status from teacher_class_attendance where id = :rec),
  'on_time staff not_seen', 'The correction is saved, and what Meet said is kept');
select tests.eq((select old_status || '>' || new_status || ' ' || reason from teacher_attendance_changes where record_id = :rec),
  'not_seen>on_time Joined from another Google account', 'The change is in the history with its reason');
select pg_temp.batch_check('40000000-0000-0000-0000-000000000001', :'mon2', 'seen', true, 0, '[]', null);
select tests.eq((select status from teacher_class_attendance where id = :rec), 'on_time', 'A later Meet check doesn''t undo a correction');

-- 7. Who reads what -------------------------------------------------------------------------------------------------
select tests.as('teacher1');
select tests.eq((select count(*) from teacher_class_attendance), 3::bigint, 'Tom reads his own records');
select tests.eq((select count(*) from teacher_attendance_changes), 1::bigint, 'Tom reads the corrections to his records');
select tests.eq((select count(*) from meet_checks where batch_id = '40000000-0000-0000-0000-000000000001'), 3::bigint,
  'Tom reads the Meet checks of his batch');
select tests.eq((teacher_attendance_list(:'mon3'::date, current_date)->>'total')::int, 3, 'Tom''s Teachers list has his own classes');
select tests.as('teacher2');
select tests.eq((select count(*) from teacher_class_attendance), 0::bigint, 'Tia doesn''t read Tom''s records');
select tests.eq((select count(*) from teacher_attendance_changes), 0::bigint, 'Tia doesn''t read the corrections to Tom''s records');
select tests.eq((select count(*) from meet_checks where batch_id = '40000000-0000-0000-0000-000000000001'), 0::bigint,
  'Tia doesn''t read the Meet checks of Tom''s batch');
select tests.eq((teacher_attendance_list(:'mon3'::date, current_date)->>'total')::int, 0, 'Tia''s Teachers list doesn''t show Tom''s classes');
select tests.eq(jsonb_array_length(meet_attention(:'mon3'::date, current_date)), 0, 'Tia isn''t told about Tom''s classes');
select tests.as('admin');
select tests.eq((teacher_attendance_list(:'mon3'::date, current_date, '10000000-0000-0000-0000-000000000001')->>'total')::int, 3,
  'Staff see a chosen teacher''s classes');
select tests.eq((teacher_attendance_list(:'mon3'::date, current_date)->'summary'->>'on_time')::int, 1, 'The Teachers list counts on-time classes');
select tests.as('family');
select tests.eq((select count(*) from teacher_class_attendance), 0::bigint, 'A family reads no teacher records');
select tests.eq((select count(*) from meet_checks), 0::bigint, 'A family reads no Meet checks');
select tests.throws($$select teacher_attendance_list(current_date - 7, current_date)$$, 'Not allowed', 'A family can''t open the Teachers list');
select tests.as('teacher_left');
select tests.eq((select count(*) from teacher_class_attendance), 0::bigint, 'A teacher who has left reads nothing');

-- 8. The catch-up list and Needs attention --------------------------------------------------------------------------
select tests.as_owner();
select tests.ok(not exists (select 1 from meet_checks_due(31, 20) where class_date = :'mon1'),
  'A class checked in the last 10 minutes isn''t asked about again');
update meet_checks set checked_at = now() - interval '11 minutes' where batch_id = '40000000-0000-0000-0000-000000000001' and class_date = :'mon1';
select tests.ok(exists (select 1 from meet_checks_due(31, 20) where batch_id = '40000000-0000-0000-0000-000000000001' and class_date = :'mon1'),
  'A finished class that isn''t final is on the catch-up list');
select tests.ok(not exists (select 1 from meet_checks_due(31, 20) where class_date = :'mon2'), 'A final class is never asked about again');
select tests.ok(not exists (select 1 from meet_checks_due(31, 20) where batch_id = '40000000-0000-0000-0000-000000000002'),
  'A batch without a Meet room made by the app isn''t on the catch-up list');
delete from meet_checks where batch_id = '40000000-0000-0000-0000-000000000001' and class_date = :'mon3';
select tests.ok(exists (select 1 from meet_checks_due(31, 20) where batch_id = '40000000-0000-0000-0000-000000000001'
                        and class_date = :'mon3'),
  'A class nobody has looked at is on the catch-up list');
select tests.as('teacher1');
select tests.ok(meet_attention(:'mon3'::date, current_date)::text like '%' || :'mon1' || '%',
  'Needs attention lists a class Meet hasn''t finally checked');
select tests.ok(meet_attention(:'mon3'::date, current_date)::text not like '%' || :'mon2' || '%',
  'Needs attention leaves out a class Meet confirmed');
select tests.as_owner();
update meet_checks set state = 'error', problem = 'Google Meet didn''t answer in time.'
  where batch_id = '40000000-0000-0000-0000-000000000001' and class_date = :'mon1';
select tests.as('teacher1');
select tests.ok(meet_attention(:'mon3'::date, current_date)::text like '%didn''t answer in time%',
  'Needs attention says when Google Meet couldn''t be asked');
select tests.as_owner();
update attendance set source = 'staff' where session_id = (select id from class_sessions
  where batch_id = '40000000-0000-0000-0000-000000000001' and class_date = :'mon1');
select tests.as('teacher1');
select tests.ok(meet_attention(:'mon3'::date, current_date)::text not like '%' || :'mon1' || '%',
  'Needs attention leaves out a class whose attendance staff or the teacher have saved');

-- 9. Extra classes ---------------------------------------------------------------------------------------------------
select tests.as_owner();
insert into extra_classes (id, subject_id, teacher_id, starts_at, length_minutes, meet_space_name)
  values ('91000000-0000-0000-0000-000000000001', 'maths', '10000000-0000-0000-0000-000000000001',
          pg_temp.uk(:'thu1', '18:00'), 45, 'spaces/X1room');
insert into extra_class_students (extra_class_id, student_id) values
  ('91000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001'),
  ('91000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000002');
update extra_class_students set mark = 'present', mark_source = 'link', joined_at = pg_temp.uk(:'thu1', '17:58')
  where extra_class_id = '91000000-0000-0000-0000-000000000001' and student_id = '30000000-0000-0000-0000-000000000002';
select save_meet_check(jsonb_build_object('kind', 'extra', 'extra_class_id', '91000000-0000-0000-0000-000000000001', 'state', 'seen',
  'final', true, 'unknown', 0,
  'students', jsonb_build_array(jsonb_build_object('id', '30000000-0000-0000-0000-000000000001', 'first_join', pg_temp.uk(:'thu1', '18:12'))),
  'teacher', jsonb_build_object('id', '10000000-0000-0000-0000-000000000001', 'first_join', pg_temp.uk(:'thu1', '17:55'),
             'last_leave', pg_temp.uk(:'thu1', '18:46'), 'minutes', 50, 'drops', 1)));
select tests.eq((select mark || ' ' || mark_source from extra_class_students
                 where extra_class_id = '91000000-0000-0000-0000-000000000001' and student_id = '30000000-0000-0000-0000-000000000001'),
  'late link', 'An extra class student who joined the call 12 minutes after the start is checked in as Late');
select tests.eq((select coalesce(mark::text, 'not marked') from extra_class_students
                 where extra_class_id = '91000000-0000-0000-0000-000000000001' and student_id = '30000000-0000-0000-0000-000000000002'),
  'not marked', 'An extra class press with no join in Meet doesn''t count once the class is over');
select tests.eq((select status || ' ' || minutes || ' ' || drops from teacher_class_attendance
                 where extra_class_id = '91000000-0000-0000-0000-000000000001'), 'on_time 50 1',
  'The teacher''s record for an extra class has their minutes and drop-outs');
update extra_classes set cancelled_at = now(), cancel_asked_by = 'office' where id = '91000000-0000-0000-0000-000000000001';
select tests.throws($$select save_meet_check('{"kind":"extra","extra_class_id":"91000000-0000-0000-0000-000000000001","state":"seen"}'::jsonb)$$,
  'cancelled', 'A cancelled extra class isn''t checked');
