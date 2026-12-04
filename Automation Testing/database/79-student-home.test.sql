-- The student home page (20261123000001_student_home.sql, Help/12 section 3.2): my_home() gives each student, or
-- the child chosen on a family login, only their own homework to do, this week's due dates, extra classes, the next
-- lesson of each class and their newest notes. Everyone else gets nothing.
-- Fixtures: Sam and Kim in TB-1 (family login, Kim shown first), Lee in TB-2 (own login). H1 "Fractions sheet" in
-- TB-1 and H2 "Times tables" in TB-2 are Assigned, set 3 days ago, due in 4 days.

-- Who gets what --------------------------------------------------------------------------------------------------
select tests.as(null);
select tests.throws($$select my_home()$$, 'permission denied', 'Nobody signed out can call it');
select tests.as('office');
select tests.ok(my_home() is null, 'Staff get nothing');
select tests.as('teacher1');
select tests.ok(my_home() is null, 'A teacher gets nothing');
select tests.as('nobody');
select tests.ok(my_home() is null, 'A login with no student gets nothing');

select tests.as('lee');
select tests.eq(my_home()->'to_do'->0->>'title', 'Times tables', 'Lee sees his own homework to do');
select tests.eq((my_home()->>'to_do_total')::int, 1, 'Lee has 1 homework to do');
select tests.eq(my_home()->'to_do'->0->>'subject', 'Maths', 'Each homework says its subject');
select tests.eq((my_home()->'to_do'->0->>'overdue')::boolean, false, 'Homework due in 4 days is not overdue');
select tests.eq((my_home()->'window'->>'before_minutes')::int, 15, 'The check-in times come with it');

select tests.as('family');
select tests.eq((select string_agg(x->>'title', ',') from jsonb_array_elements(my_home()->'to_do') x), 'Fractions sheet',
  'The family login sees the shown child''s homework only');

-- Order, limit and the 90-day rule -------------------------------------------------------------------------------
select tests.as_owner();
insert into homework_sheets (id, batch_id, title, set_on, due_on) values
  ('79000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001', 'Late one', current_date - 9, current_date - 2),
  ('79000000-0000-0000-0000-000000000002', '40000000-0000-0000-0000-000000000001', 'No due date', current_date - 1, null),
  ('79000000-0000-0000-0000-000000000003', '40000000-0000-0000-0000-000000000001', 'Due tomorrow', current_date - 1, current_date + 1),
  ('79000000-0000-0000-0000-000000000004', '40000000-0000-0000-0000-000000000001', 'Very old', current_date - 120, current_date - 100),
  ('79000000-0000-0000-0000-000000000005', '40000000-0000-0000-0000-000000000001', 'Already in', current_date - 2, current_date + 2);
insert into homework_results (sheet_id, student_id, status)
select s, '30000000-0000-0000-0000-000000000002', 'pending'
from unnest(array['79000000-0000-0000-0000-000000000001', '79000000-0000-0000-0000-000000000002',
                  '79000000-0000-0000-0000-000000000003', '79000000-0000-0000-0000-000000000004']::uuid[]) s;
insert into homework_results (sheet_id, student_id, status)
values ('79000000-0000-0000-0000-000000000005', '30000000-0000-0000-0000-000000000002', 'received');

select tests.as('family');   -- Kim
select tests.eq((select string_agg(x->>'title', ',' order by n) from jsonb_array_elements(my_home()->'to_do') with ordinality t(x, n)),
  'Late one,Due tomorrow,Fractions sheet', 'Overdue first, then by due date, at most 3');
select tests.eq((my_home()->'to_do'->0->>'overdue')::boolean, true, 'Homework past its due date is overdue');
select tests.eq((my_home()->>'to_do_total')::int, 4, 'The total counts every Assigned homework of the last 90 days');
select tests.eq((select count(*) from jsonb_array_elements(my_home()->'to_do') x where x->>'title' in ('Very old', 'Already in')),
  0::bigint, 'Homework older than 90 days, or already submitted, is not on the list');
select tests.eq((my_home()->>'to_do_total')::int, (my_dashboard()->'homework'->>'to_do')::int,
  'The total agrees with the number on the rest of the page');

-- This week's due dates (Monday to Sunday) -----------------------------------------------------------------------
select tests.as_owner();
select set_config('t.mon', ((now() at time zone 'Europe/London')::date
  - (extract(isodow from (now() at time zone 'Europe/London')::date)::int - 1))::text, false);
update homework_sheets set due_on = current_setting('t.mon')::date + 6 where id = '79000000-0000-0000-0000-000000000003';
update homework_sheets set due_on = current_setting('t.mon')::date + 7 where id = '70000000-0000-0000-0000-000000000001';
select tests.as('family');
select tests.ok(exists (select 1 from jsonb_array_elements(my_home()->'due_week') x
                        where x->>'title' = 'Due tomorrow' and (x->>'due_on')::date = current_setting('t.mon')::date + 6),
  'Homework due on Sunday is in this week');
select tests.ok(not exists (select 1 from jsonb_array_elements(my_home()->'due_week') x where x->>'title' = 'Fractions sheet'),
  'Homework due next Monday is not');
select tests.ok(not exists (select 1 from jsonb_array_elements(my_home()->'due_week') x where x->>'title' = 'No due date'),
  'Homework with no due date is not');

-- Switching child --------------------------------------------------------------------------------------------------
select switch_student('30000000-0000-0000-0000-000000000001');
select tests.eq((my_home()->>'to_do_total')::int, 1, 'After switching to Sam, the family login sees Sam''s homework');
select switch_student('30000000-0000-0000-0000-000000000002');

-- Extra classes ------------------------------------------------------------------------------------------------------
select tests.as_owner();
insert into extra_classes (id, subject_id, teacher_id, starts_at, length_minutes, ends_at, note, note_for_family) values
  ('79100000-0000-0000-0000-000000000001', 'maths', '10000000-0000-0000-0000-000000000001', now() + interval '1 day', 45, now(), 'Bring your book', true),
  ('79100000-0000-0000-0000-000000000002', 'maths', '10000000-0000-0000-0000-000000000001', now() - interval '5 minutes', 60, now(), 'Office only', false),
  ('79100000-0000-0000-0000-000000000003', 'maths', '10000000-0000-0000-0000-000000000001', now() + interval '2 days', 45, now(), null, false),
  ('79100000-0000-0000-0000-000000000004', 'maths', '10000000-0000-0000-0000-000000000001', now() + interval '10 days', 45, now(), null, false),
  ('79100000-0000-0000-0000-000000000005', 'maths', '10000000-0000-0000-0000-000000000001', now() - interval '3 hours', 60, now(), null, false),
  ('79100000-0000-0000-0000-000000000006', 'maths', '10000000-0000-0000-0000-000000000001', now() + interval '3 days', 45, now(), null, false);
update extra_classes set cancelled_at = now(), cancel_asked_by = 'office' where id = '79100000-0000-0000-0000-000000000003';
insert into extra_class_students (extra_class_id, student_id)
select x, '30000000-0000-0000-0000-000000000002'
from unnest(array['79100000-0000-0000-0000-000000000001', '79100000-0000-0000-0000-000000000002', '79100000-0000-0000-0000-000000000003',
                  '79100000-0000-0000-0000-000000000004', '79100000-0000-0000-0000-000000000005']::uuid[]) x;
insert into extra_class_students (extra_class_id, student_id)
values ('79100000-0000-0000-0000-000000000006', '30000000-0000-0000-0000-000000000003');

select tests.as('family');   -- Kim
select tests.eq((select string_agg(x->>'id', ',' order by n) from jsonb_array_elements(my_home()->'extras') with ordinality t(x, n)),
  '79100000-0000-0000-0000-000000000002,79100000-0000-0000-0000-000000000001',
  'Extra classes on now or in the next 8 days, soonest first; not cancelled, finished, later or other students''');
select tests.eq((my_home()->'extras'->0->>'in_window')::boolean, true, 'A class that started 5 minutes ago is open to join');
select tests.eq((my_home()->'extras'->1->>'in_window')::boolean, false, 'Tomorrow''s class is not open yet');
select tests.eq(my_home()->'extras'->1->>'note', 'Bring your book', 'A note meant for the family is shown');
select tests.eq(my_home()->'extras'->0->>'note', null, 'An office-only note is never shown');
select tests.eq(my_home()->'extras'->0->>'teacher', 'Tom One', 'Each extra class says who teaches it');

-- Next lesson from the lesson plan and the Lesson Tracker ---------------------------------------------------------
select tests.as_owner();
insert into lessons (id, subject_id, year_group, term, module, code, name, position, class_no, active) values
  ('79200000-0000-0000-0000-000000000001', 'maths', 5, 1, 'Number', 'TY5-L2', 'Rounding', 2, 2, true),
  ('79200000-0000-0000-0000-000000000002', 'maths', 5, 1, 'Number', 'TY5-L3', 'Hidden', 3, 3, false),
  ('79200000-0000-0000-0000-000000000003', 'maths', 5, 1, 'Number', 'TY5-L4', 'Adding', 4, 4, true);
select tests.as('family');
select tests.eq(my_home()->'next_lessons'->0->>'name', 'Place value', 'With nothing completed, the next lesson is the first');
select tests.eq(my_home()->'next_lessons'->0->>'planned_on', null, 'No Lesson Tracker means no planned date');
select tests.as_owner();
insert into batch_lessons (batch_id, lesson_id, status, completed_on) values
  ('40000000-0000-0000-0000-000000000001', '50000000-0000-0000-0000-000000000001', 'complete', current_date - 7),
  ('40000000-0000-0000-0000-000000000001', '79200000-0000-0000-0000-000000000001', 'complete', current_date - 3);
insert into batch_trackers (batch_id, start_on, weekdays, scope) values ('40000000-0000-0000-0000-000000000001', current_date - 30, '{1}', 'whole_year');
insert into batch_class_dates (batch_id, term, class_no, state, planned_on, lesson_ids) values
  ('40000000-0000-0000-0000-000000000001', 1, 4, 'planned', current_date + 5, array['79200000-0000-0000-0000-000000000003']::uuid[]);
select tests.as('family');
select tests.eq(my_home()->'next_lessons'->0->>'name', 'Adding', 'Completed and hidden lessons are skipped');
select tests.eq((my_home()->'next_lessons'->0->>'planned_on')::date, current_date + 5, 'The next lesson has its Lesson Tracker date');
select tests.eq((my_home()->'next_lessons'->0->>'class_no')::int, 4, 'And its Class No.');
select tests.eq(my_home()->'next_lessons'->0->>'batch_id', '40000000-0000-0000-0000-000000000001', 'It says which class it is for');
select tests.as('lee');
select tests.eq(my_home()->'next_lessons'->0->>'name', 'Place value', 'Another class keeps its own progress');

-- Notes --------------------------------------------------------------------------------------------------------------
select tests.as_owner();
insert into class_notes (id, batch_id, title, body, created_at) values
  ('79300000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001', 'Older TB-1 note', 'x', now() - interval '3 days'),
  ('79300000-0000-0000-0000-000000000002', '40000000-0000-0000-0000-000000000001', 'Newest TB-1 note', 'x', now() - interval '1 hour'),
  ('79300000-0000-0000-0000-000000000003', '40000000-0000-0000-0000-000000000002', 'TB-2 note', 'x', now()),
  ('79300000-0000-0000-0000-000000000004', '40000000-0000-0000-0000-000000000001', 'Oldest TB-1 note', 'x', now() - interval '9 days');
select tests.as('family');
select tests.eq((select string_agg(x->>'title', ',' order by n) from jsonb_array_elements(my_home()->'notes') with ordinality t(x, n)),
  'Newest TB-1 note,Older TB-1 note', 'The 2 newest notes of the student''s own classes, newest first');
select tests.eq(my_home()->'notes'->0->>'subject', 'Maths', 'Each note says its subject');
select tests.eq((my_home()->'notes'->0->>'for_you')::boolean, false, 'A whole-class note is not marked Just for you');
select tests.as('lee');
select tests.eq(my_home()->'notes'->0->>'title', 'TB-2 note', 'Lee sees only his own class''s notes');

-- A student who has left -------------------------------------------------------------------------------------------
select tests.as_owner();
update students set status = 'left' where id = '30000000-0000-0000-0000-000000000003';
select tests.as('lee');
select tests.ok(my_home() is null, 'A student who has left gets nothing');
