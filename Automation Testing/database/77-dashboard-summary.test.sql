-- The Dashboard (20261121000001_dashboard_summary.sql, guide 28): the tiles, the Needs you groups, At a glance and
-- the Today band, that the counts match the pages they link to, and that a teacher sees only their own batches.
-- Fixtures: TB-1 (Tom, Maths Y5, Mon 16:00) with Sam and Kim; TB-2 (Tia, Mon 16:00 and Thu 17:00) with Lee;
-- TB-3 closed; Max has a maths enrolment with no batch. The checks work on any day of the week.

select tests.as_owner();
create temp table dd as select
  current_date as d,
  date_trunc('week', current_date)::date as ws,                         -- this Monday
  make_date(homework_school_year(current_date), 9, 1) as sy_start;
grant select on dd to public;

-- Attendance in TB-1 on this Monday and the three Mondays before it: Sam absent every time (a streak of 4),
-- Kim present, late, present, present.
insert into class_sessions (id, batch_id, class_date, start_time)
select ('90000000-0000-0000-0000-00000000000' || k)::uuid, '40000000-0000-0000-0000-000000000001', (select ws from dd) - 7 * k, '16:00'
from generate_series(0, 3) k;
insert into attendance (session_id, student_id, status)
select ('90000000-0000-0000-0000-00000000000' || k)::uuid, '30000000-0000-0000-0000-000000000001', 'absent' from generate_series(0, 3) k;
insert into attendance (session_id, student_id, status)
select ('90000000-0000-0000-0000-00000000000' || k)::uuid, '30000000-0000-0000-0000-000000000002',
       case when k = 2 then 'late' else 'present' end::attendance_status from generate_series(0, 3) k;

-- Homework set and due yesterday in TB-1: Sam submitted both (one saved with Save & close, not sent yet),
-- Kim neither (2 overdue: falling behind).
insert into homework_sheets (id, batch_id, title, set_on, due_on, max_mark) values
  ('70000000-0000-0000-0000-000000000003', '40000000-0000-0000-0000-000000000001', 'Decimals', current_date - 1, current_date - 1, 10),
  ('70000000-0000-0000-0000-000000000006', '40000000-0000-0000-0000-000000000001', 'Ratio', current_date - 1, current_date - 1, 10);
insert into homework_results (sheet_id, student_id, status, received_on) values
  ('70000000-0000-0000-0000-000000000003', '30000000-0000-0000-0000-000000000001', 'received', current_date - 1),
  ('70000000-0000-0000-0000-000000000003', '30000000-0000-0000-0000-000000000002', 'pending', null),
  ('70000000-0000-0000-0000-000000000006', '30000000-0000-0000-0000-000000000001', 'received', current_date - 1),
  ('70000000-0000-0000-0000-000000000006', '30000000-0000-0000-0000-000000000002', 'pending', null);
insert into homework_markups (sheet_id, student_id, source_file_id, data, draft_file_id, draft_saved_at)
values ('70000000-0000-0000-0000-000000000006', '30000000-0000-0000-0000-000000000001', gen_random_uuid(), '{"v":1,"marks":[]}', 'draft-1', now());

-- Tia was late or not in the call twice in the last 7 days; Tom once.
insert into teacher_class_attendance (batch_id, class_date, teacher_id, starts_at, meet_status, status) values
  ('40000000-0000-0000-0000-000000000002', current_date - 1, '10000000-0000-0000-0000-000000000002', now() - interval '1 day', 'late', 'late'),
  ('40000000-0000-0000-0000-000000000002', current_date - 2, '10000000-0000-0000-0000-000000000002', now() - interval '2 days', 'not_seen', 'not_seen'),
  ('40000000-0000-0000-0000-000000000001', current_date - 3, '10000000-0000-0000-0000-000000000001', now() - interval '3 days', 'late', 'late');

-- TB-2's last finished class has a Meet room and a check with an unknown guest.
insert into batch_meet_rooms (batch_id, space_name) values ('40000000-0000-0000-0000-000000000002', 'spaces/tb2');
insert into meet_checks (batch_id, class_date, state, calls, unknown_guests, final, checked_at)
select '40000000-0000-0000-0000-000000000002', max(class_date), 'seen', 1, 1, true, now() - interval '8 days'
from expected_classes(current_date - 6, current_date)
where batch_id = '40000000-0000-0000-0000-000000000002' and class_date + start_time + interval '60 minutes' < now() at time zone 'Europe/London';

-- TB-1's Lesson Tracker: Place value was planned 5 days ago and isn't completed.
insert into batch_trackers (batch_id, start_on, weekdays, scope) values ('40000000-0000-0000-0000-000000000001', current_date - 5, '{1}', 'whole_year');
insert into batch_class_dates (batch_id, term, class_no, state, planned_on, lesson_ids)
values ('40000000-0000-0000-0000-000000000001', 1, 1, 'planned', current_date - 5, array['50000000-0000-0000-0000-000000000001']::uuid[]);

-- Zed has no enrolment at all (the old dashboard missed this); Max's enrolment has no batch.
insert into students (id, family_id, first_name, last_name, year_group, status)
values ('30000000-0000-0000-0000-000000000009', '20000000-0000-0000-0000-000000000003', 'Zed', 'Nine', 6, 'active');

-- The enquiry hasn't moved for 9 days. TB-1 is full (2 places).
update enquiries set stage_changed_at = now() - interval '9 days';
update batches set capacity = 2 where id = '40000000-0000-0000-0000-000000000001';

-- TB-9 (Tia, Science) has a class today at 00:01 with Sam: Meet saw Tia, and Sam checked in.
insert into batches (id, code, subject_id, year_group, teacher_id, capacity, started_on)
values ('40000000-0000-0000-0000-000000000009', 'TB-9', 'science', 5, '10000000-0000-0000-0000-000000000002', 6, current_date - 10);
insert into batch_slots (batch_id, weekday, start_time) values ('40000000-0000-0000-0000-000000000009', extract(isodow from current_date), '00:01');
insert into enrolments (student_id, subject_id, batch_id, started_on) values
  ('30000000-0000-0000-0000-000000000001', 'science', '40000000-0000-0000-0000-000000000009', current_date - 10);
insert into class_sessions (id, batch_id, class_date, start_time)
values ('90000000-0000-0000-0000-000000000009', '40000000-0000-0000-0000-000000000009', current_date, '00:01');
insert into attendance (session_id, student_id, status, source, joined_at)
values ('90000000-0000-0000-0000-000000000009', '30000000-0000-0000-0000-000000000001', 'present', 'link', now());
insert into meet_checks (batch_id, class_date, state, calls, final, checked_at)
values ('40000000-0000-0000-0000-000000000009', current_date, 'seen', 1, false, now());
insert into teacher_class_attendance (batch_id, class_date, teacher_id, starts_at, first_join, meet_status, status)
values ('40000000-0000-0000-0000-000000000009', current_date, '10000000-0000-0000-0000-000000000002',
        (current_date + time '00:01') at time zone 'Europe/London', (current_date + time '00:02') at time zone 'Europe/London', 'on_time', 'on_time');

-- Finished classes of the last 7 days with no Attendance, worked out here the Attendance page's way.
create temp table missing as select distinct ec.batch_id, ec.class_date
from expected_classes(current_date - 6, current_date) ec
where ec.session_id is null and ec.class_date + ec.start_time + interval '60 minutes' < now() at time zone 'Europe/London';
grant select on missing to public;

-- Who may ask ---------------------------------------------------------------------------------------------------
select tests.as(null);
select tests.throws($$select dashboard_summary()$$, 'permission denied', 'Someone not signed in can''t ask for the dashboard');
select tests.throws($$select dashboard_today()$$, 'permission denied', 'Someone not signed in can''t ask for Today');
select tests.as('family');
select tests.throws($$select dashboard_summary()$$, 'Not allowed', 'A family login can''t ask for the dashboard');
select tests.as('former');
select tests.throws($$select dashboard_today()$$, 'Not allowed', 'Staff who are no longer active can''t ask for Today');
select tests.as('teacher_left');
select tests.throws($$select dashboard_summary()$$, 'Not allowed', 'A teacher who has left can''t ask for the dashboard');

-- Staff ---------------------------------------------------------------------------------------------------------
select tests.as('office');
create temp table s as select dashboard_summary() as v;
select tests.eq((select v->>'role' from s), 'staff', 'Staff get the staff dashboard');
select tests.eq((select (v->'tiles'->'students'->>'current')::int from s), 5, 'Students tile: every current student');
select tests.eq((select jsonb_array_length(v->'tiles'->'students'->'trend') from s), 6, 'Each trend has the 6 complete weeks');

-- Attendance: this week so far is TB-1's Monday (Sam absent, Kim present) and TB-9 today (Sam checked in).
select tests.eq((select v->'tiles'->'attendance'->>'marks' from s), '3', 'Attendance this week counts the recorded marks');
select tests.eq((select v->'tiles'->'attendance'->>'here' from s), '2', 'Present and late count as here');
select tests.eq((select v->'tiles'->'attendance'->'trend' from s), '[null, null, null, 50, 50, 50]'::jsonb,
  'Attendance trend: 50% in each of the last 3 complete weeks (late counts as here), nothing before');
select tests.eq((select (v->'tiles'->'attendance'->>'expected')::int from s),
  (select count(*)::int from expected_classes((select ws from dd), current_date) ec
   where ec.class_date + ec.start_time + interval '60 minutes' < now() at time zone 'Europe/London'),
  'Attendance coverage counts every finished expected class this week');

-- Needs you: each count matches the page it links to.
select tests.eq((select (v->'needs'->'attendance_missing'->>'total')::int from s),
  (select count(*)::int from missing),
  'Attendance not taken matches the Attendance page (last 7 days)');
select tests.ok((select v->'needs'->'attendance_missing'->'items'->0->>'code' = 'TB-2' from s),
  'Attendance not taken lists TB-2 (TB-1''s classes all have Attendance)');
select tests.eq((select (v->'needs'->'to_mark'->>'total')::int from s), 1, 'To mark: Sam''s Decimals (Ratio is saved, not sent)');
select tests.eq((select v->'needs'->'to_mark'->'items'->0->>'title' from s), 'Decimals', 'To mark names the homework');
select tests.eq((select (v->'needs'->'not_sent'->>'total')::int from s), 1, 'Corrected, not sent: Sam''s Ratio');
select tests.eq((select (v->'needs'->'falling_behind'->>'total')::int from s),
  case when current_date - 1 >= (select sy_start from dd) then 1 else 0 end, 'Falling behind: Kim, with 2 overdue');
select tests.ok(current_date - 1 < (select sy_start from dd) or (select v->'needs'->'falling_behind'->'items'->0->>'phone' = '07000 000001'
  and v->'needs'->'falling_behind'->'items'->0->>'overdue' = '2' from s), 'Falling behind gives staff the parent''s phone for the WhatsApp nudge');
select tests.eq((select (v->'needs'->'absence_streak'->'items'->0->>'absences')::int from s), 4, 'Absence streak: Sam, 4 in a row in TB-1');
select tests.eq((select (v->'needs'->'teacher_late'->>'total')::int from s), 1, 'Teacher late: only Tia (2 in a week); Tom''s one late class isn''t listed');
select tests.eq((select (v->'needs'->'meet_review'->>'total')::int from s), 1, 'Meet check to review: TB-2''s unknown guest');
select tests.eq((select v->'needs'->'lesson_behind'->'items'->0->>'code' from s), 'TB-1', 'Lesson Tracker behind: TB-1');
select tests.eq((select (v->'needs'->'student_setup'->>'total')::int from s), 2, 'Student setup: Max (no batch) and Zed (no class at all)');
select tests.eq((select string_agg(i->>'what', ',' order by i->>'what') from s, jsonb_array_elements(v->'needs'->'student_setup'->'items') i),
  'no_batch,no_class', 'Student setup says what is missing');
select tests.eq((select (v->'needs'->'enquiry_waiting'->'items'->0->>'days')::int from s), 9, 'Enquiry waiting: no stage change for 9 days');
select tests.eq((select v->'needs'->'batch_full'->'items'->0->>'code' from s), 'TB-1', 'Batch full: TB-1');
select tests.ok((select not (v->'needs' ? 'extra_classes') from s), 'A group with nothing in it is left out');
select tests.eq((select (v->'tiles'->'enquiries'->>'open')::int from s), 1, 'Enquiries tile: open enquiries');
select tests.eq((select (v->'glance'->'places'->>'batches')::int from s), 3, 'At a glance: places across the open batches');

-- Today (staff): every class on today's timetable, with the saved Meet records.
create temp table t as select dashboard_today() as v;
select tests.ok((select exists (select 1 from jsonb_array_elements(v->'classes') c where c->>'code' = 'TB-9') from t), 'Today lists TB-9''s class');
select tests.eq((select c->>'checked_in' from t, jsonb_array_elements(v->'classes') c where c->>'code' = 'TB-9'), '1', 'Today: how many checked in');
select tests.ok((select c->'teacher_meet'->>'first_join' is not null and c->'meet'->>'state' = 'seen'
  from t, jsonb_array_elements(v->'classes') c where c->>'code' = 'TB-9'), 'Today: the teacher is in the call, from the saved Meet records');
select tests.ok((select not exists (select 1 from jsonb_array_elements(v->'missing') m where m->>'code' = 'TB-9') from t),
  'A class with Attendance isn''t listed as not taken');

-- A teacher sees only their own -----------------------------------------------------------------------------------
select tests.as('teacher1');
create temp table t1 as select dashboard_summary() as v;
select tests.eq((select v->>'role' from t1), 'teacher', 'A teacher gets the teacher dashboard');
select tests.eq((select (v->'tiles'->'students'->>'current')::int from t1), 2, 'Tom''s students: Sam and Kim');
select tests.eq((select v->'tiles'->'attendance'->>'marks' from t1), '2', 'Tom''s attendance counts only TB-1');
select tests.ok((select not (v->'needs' ? 'attendance_missing') from t1), 'Tom has no Attendance to take (TB-2 is Tia''s)');
select tests.ok((select v->'needs'->'falling_behind'->'items'->0->>'phone' is null from t1), 'A teacher gets no parent phone numbers');
select tests.ok((select not (v->'needs' ?| array['enquiry_waiting', 'student_setup', 'batch_full', 'teacher_late', 'meet_review', 'absence_streak']) from t1),
  'A teacher sees no enquiries, student setup, batch places, other teachers or Meet reviews');
select tests.ok((select v->'tiles'->'enquiries' = 'null'::jsonb and v->'glance'->'places' = 'null'::jsonb from t1), 'No enquiries tile or batch places for a teacher');
create temp table tt1 as select dashboard_today() as v;
select tests.ok((select not exists (select 1 from jsonb_array_elements(v->'classes') c where c->>'code' in ('TB-2', 'TB-9')) from tt1),
  'Tom''s Today has none of Tia''s classes');

select tests.as('teacher2');
create temp table t2 as select dashboard_summary() as v;
select tests.eq((select (v->'needs'->'attendance_missing'->>'total')::int from t2),
  (select count(*)::int from missing where batch_id = '40000000-0000-0000-0000-000000000002'),
  'Tia''s Attendance to take is TB-2''s');
select tests.ok((select not (v->'needs' ? 'to_mark') from t2), 'Tia has nothing to mark (the homework is in Tom''s batch)');
create temp table tt2 as select dashboard_today() as v;
select tests.ok((select exists (select 1 from jsonb_array_elements(v->'classes') c where c->>'code' = 'TB-9') from tt2), 'Tia''s Today has her TB-9 class');

-- A new teacher with no batches or students yet (and so an empty database too) gets 6 zeros, not null: the page
-- reads the last week of every trend.
select tests.as_owner();
insert into teachers (id, first_name, last_name, status, auth_user_id) values
  ('10000000-0000-0000-0000-000000000004', 'Ted', 'Four', 'active', 'a0000000-0000-0000-0000-000000000009');
insert into tests.people (name, user_id) values ('ted', 'a0000000-0000-0000-0000-000000000009');
select tests.as('ted');
create temp table t4 as select dashboard_summary() as v;
select tests.eq((select v->'tiles'->'students'->'trend' from t4), '[0, 0, 0, 0, 0, 0]'::jsonb,
  'A teacher with no students yet gets a Students trend of 6 zeros');
select tests.eq((select jsonb_array_length(v->'tiles'->'attendance'->'trend') + jsonb_array_length(v->'tiles'->'homework'->'trend') from t4), 12,
  'and 6 weeks for Attendance and Homework too');
