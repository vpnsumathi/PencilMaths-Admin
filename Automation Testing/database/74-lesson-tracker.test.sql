-- The Lesson Tracker (20261119000001_lesson_tracker.sql, guide 14 section 9): holiday rules, who may set, read and
-- remove a tracker, every check set_lesson_tracker makes before it saves, and re-importing a plan.
-- Fixtures: TB-1 (Tom, Maths Y5, open) 40..01; TB-2 (Tia, Maths Y5) 40..02; TB-3 (closed) 40..03.
-- Maths Y5 plan used here: Term 1 Class 1 = TY5-L1 + TY5-L2, Term 1 Class 2 = TY5-L3, TY5-L4 has no Class No.,
-- Term 2 Class 1 = TY5-L5. TB-1 gets class times on Mon, Wed and Thu; TB-4 has none. Dates are fixed so the results never depend on the day the tests run.

select tests.as_owner();
update lessons set class_no = 1 where id = '50000000-0000-0000-0000-000000000001';
insert into lessons (id, subject_id, year_group, term, module, code, name, position, class_no) values
  ('50000000-0000-0000-0000-000000000011', 'maths', 5, 1, 'Number', 'TY5-L2', 'Rounding', 2, 1),
  ('50000000-0000-0000-0000-000000000012', 'maths', 5, 1, 'Number', 'TY5-L3', 'Adding', 3, 2),
  ('50000000-0000-0000-0000-000000000013', 'maths', 5, 1, 'Number', 'TY5-L4', 'Revision', 4, null),
  ('50000000-0000-0000-0000-000000000014', 'maths', 5, 2, 'Shape', 'TY5-L5', 'Angles', 1, 1);
insert into batch_slots (batch_id, weekday, start_time) values
  ('40000000-0000-0000-0000-000000000001', 3, '16:00'), ('40000000-0000-0000-0000-000000000001', 4, '16:00');
insert into batches (id, code, subject_id, year_group, teacher_id, capacity, started_on) values
  ('40000000-0000-0000-0000-000000000004', 'TB-4', 'maths', 5, '10000000-0000-0000-0000-000000000001', 4, current_date);

create temp table good (v jsonb);
grant select on good to authenticated;
-- Mon/Thu from Mon 16 Nov 2026: Class 1 → 16 Nov, Class 2 → 19 Nov, Term 2 Class 1 → 23 Nov.
insert into good values ('[{"term":1,"class_no":1,"state":"planned","planned_on":"2026-11-16"},
  {"term":1,"class_no":2,"state":"planned","planned_on":"2026-11-19"},
  {"term":2,"class_no":1,"state":"planned","planned_on":"2026-11-23"}]');

-- Holiday rules ---------------------------------------------------------------------------------------------
select tests.eq(easter_sunday(2026), '2026-04-05'::date, 'Easter Sunday 2026 is 5 April');
select tests.eq(easter_sunday(2027), '2027-03-28'::date, 'Easter Sunday 2027 is 28 March');
select tests.eq((select string_agg(day::text, ',' order by n) from lesson_tracker_days('2026-12-17', '{1,4}') where n <= 3),
  '2026-12-17,2027-01-04,2027-01-07', 'Christmas (21 Dec to 1 Jan) is skipped and classes go on in January');
select tests.eq((select string_agg(day::text, ',' order by n) from lesson_tracker_days('2027-03-18', '{4}') where n <= 2),
  '2027-03-18,2027-04-01', 'Maundy Thursday (25 Mar 2027) is skipped');
select tests.eq((select string_agg(day::text, ',' order by n) from lesson_tracker_days('2027-03-22', '{1,5,7}') where n <= 4),
  '2027-03-22,2027-03-29,2027-04-02,2027-04-04', 'Good Friday and Easter Sunday 2027 are skipped, the Friday and Sunday after are not');
select tests.eq((select string_agg(day::text, ',' order by n) from lesson_tracker_days('2027-07-15', '{1,4}')),
  '2027-07-15,2027-07-19', 'Nothing is planned from 21 July');
select tests.eq((select min(day) from lesson_tracker_days('2026-11-17', '{1,4}')), '2026-11-19'::date,
  'The first class is the first teaching day on or after the start date');

-- An admin sets a tracker -----------------------------------------------------------------------------------
select tests.as('admin');
select tests.eq(set_lesson_tracker('40000000-0000-0000-0000-000000000001', '2026-11-16', '{4,1}', 'whole_year', (select v from good)),
  '{"planned":3,"unplaced":0,"done_before":0,"first":"2026-11-16","last":"2026-11-23"}'::jsonb,
  'An admin sets the tracker and gets back how many classes were planned, and the first and last date');
select tests.eq((select weekdays::text || ' ' || scope || ' ' || (set_by = 'a0000000-0000-0000-0000-000000000001')::text
  from batch_trackers where batch_id = '40000000-0000-0000-0000-000000000001'), '{1,4} whole_year true',
  'The tracker keeps the teaching days in order, the plan and who set it');
select tests.eq((select lesson_ids from batch_class_dates where batch_id = '40000000-0000-0000-0000-000000000001' and term = 1 and class_no = 1),
  array['50000000-0000-0000-0000-000000000001', '50000000-0000-0000-0000-000000000011']::uuid[],
  'Lessons with the same Class No. share one class, in plan order (the snapshot comes from the database, not the caller)');
select tests.eq((select count(*) from batch_class_dates where batch_id = '40000000-0000-0000-0000-000000000001'), 3::bigint,
  'A lesson without a Class No. uses no class');

-- Who can read and change it ----------------------------------------------------------------------------------
select tests.as('office');
select tests.eq((select count(*) from batch_class_dates), 3::bigint, 'Office staff can read the tracker');
select tests.throws($$select set_lesson_tracker('40000000-0000-0000-0000-000000000002', '2026-11-16', '{1,4}', 'whole_year', (select v from good))$$,
  'Only an admin', 'Office staff can''t set a tracker');
select tests.as('teacher1');
select tests.eq((select count(*) from batch_class_dates), 3::bigint, 'Tom reads the tracker of his own batch');
select tests.throws($$select set_lesson_tracker('40000000-0000-0000-0000-000000000001', '2026-11-16', '{1,4}', 'whole_year', (select v from good))$$,
  'Only an admin', 'A teacher can''t set a tracker, even for their own batch');
select tests.throws($$select clear_lesson_tracker('40000000-0000-0000-0000-000000000001')$$, 'Only an admin', 'A teacher can''t remove a tracker');
select tests.throws($$update batch_class_dates set planned_on = '2026-11-17'$$, 'permission denied', 'A teacher can''t change a date directly');
select tests.throws($$delete from batch_trackers$$, 'permission denied', 'A teacher can''t delete a tracker directly');
select tests.as('teacher2');
select tests.eq((select count(*) from batch_trackers), 0::bigint, 'Tia can''t read the tracker of Tom''s batch');

-- Every check before saving -------------------------------------------------------------------------------------
select tests.as('admin');
select tests.throws($$select set_lesson_tracker('40000000-0000-0000-0000-000000000001', '2026-11-16', '{1,4}', 'whole_year',
  '[{"term":1,"class_no":1,"state":"planned","planned_on":"2026-11-16"},{"term":1,"class_no":2,"state":"planned","planned_on":"2026-11-19"}]')$$,
  'lesson plan changed', 'A class missing from the list is refused');
select tests.throws($$select set_lesson_tracker('40000000-0000-0000-0000-000000000001', '2026-11-16', '{1,4}', 'whole_year',
  (select v || '[{"term":3,"class_no":1,"state":"planned","planned_on":"2026-11-26"}]' from good))$$,
  'lesson plan changed', 'A class that isn''t in the plan is refused');
select tests.throws($$select set_lesson_tracker('40000000-0000-0000-0000-000000000001', '2026-11-16', '{1,4}', 'whole_year',
  (select v || '[{"term":1,"class_no":1,"state":"planned","planned_on":"2026-11-16"}]' from good))$$,
  'listed twice', 'The same class twice is refused');
select tests.throws($$select set_lesson_tracker('40000000-0000-0000-0000-000000000001', '2026-11-16', '{1,4}', 'whole_year',
  '[{"term":1,"class_no":1,"state":"planned","planned_on":"2026-11-17"},{"term":1,"class_no":2,"state":"planned","planned_on":"2026-11-19"},
    {"term":2,"class_no":1,"state":"planned","planned_on":"2026-11-23"}]')$$,
  'not a teaching day', 'A class on a weekday that isn''t ticked is refused');
select tests.throws($$select set_lesson_tracker('40000000-0000-0000-0000-000000000001', '2026-12-21', '{1,4}', 'whole_year',
  '[{"term":1,"class_no":1,"state":"planned","planned_on":"2026-12-24"},{"term":1,"class_no":2,"state":"planned","planned_on":"2027-01-04"},
    {"term":2,"class_no":1,"state":"planned","planned_on":"2027-01-07"}]')$$,
  'not a teaching day', 'A class in the Christmas holiday (Thu 24 Dec) is refused');
select tests.throws($$select set_lesson_tracker('40000000-0000-0000-0000-000000000001', '2026-11-16', '{1,5}', 'whole_year', (select v from good))$$,
  'days the batch has a weekly class time', 'A teaching day without a weekly class time (Friday) is refused');
select tests.throws($$select set_lesson_tracker('40000000-0000-0000-0000-000000000004', '2026-11-16', '{1,4}', 'whole_year', (select v from good))$$,
  'weekly class times first', 'A batch without weekly class times can''t have a tracker');
select tests.throws($$select set_lesson_tracker('40000000-0000-0000-0000-000000000001', '2027-03-22', '{4}', 'whole_year',
  '[{"term":1,"class_no":1,"state":"planned","planned_on":"2027-03-25"},{"term":1,"class_no":2,"state":"planned","planned_on":"2027-04-01"},
    {"term":2,"class_no":1,"state":"planned","planned_on":"2027-04-08"}]')$$,
  'not a teaching day', 'A class on Maundy Thursday is refused');
select tests.throws($$select set_lesson_tracker('40000000-0000-0000-0000-000000000001', '2027-07-19', '{1,3}', 'whole_year',
  '[{"term":1,"class_no":1,"state":"planned","planned_on":"2027-07-19"},{"term":1,"class_no":2,"state":"planned","planned_on":"2027-07-21"},
    {"term":2,"class_no":1,"state":"unplaced","planned_on":null}]')$$,
  'not a teaching day', 'A class on 21 July is refused');
select tests.throws($$select set_lesson_tracker('40000000-0000-0000-0000-000000000001', '2026-11-16', '{1,4}', 'whole_year',
  '[{"term":1,"class_no":1,"state":"planned","planned_on":"2026-11-19"},{"term":1,"class_no":2,"state":"planned","planned_on":"2026-11-16"},
    {"term":2,"class_no":1,"state":"planned","planned_on":"2026-11-23"}]')$$,
  'wrong date', 'Classes out of order are refused');
select tests.throws($$select set_lesson_tracker('40000000-0000-0000-0000-000000000001', '2026-11-16', '{1,4}', 'whole_year',
  '[{"term":1,"class_no":1,"state":"planned","planned_on":"2026-11-16"},{"term":1,"class_no":2,"state":"planned","planned_on":"2026-11-23"},
    {"term":2,"class_no":1,"state":"planned","planned_on":"2026-11-26"}]')$$,
  'wrong date', 'A skipped teaching day is refused');
select tests.throws($$select set_lesson_tracker('40000000-0000-0000-0000-000000000001', '2026-11-16', '{1,4}', 'whole_year',
  '[{"term":1,"class_no":1,"state":"planned","planned_on":"2026-11-16"},{"term":1,"class_no":2,"state":"planned","planned_on":"2026-11-19"},
    {"term":2,"class_no":1,"state":"unplaced","planned_on":null}]')$$,
  'still a teaching day', 'A class left without a date while there is still a teaching day is refused');
select tests.throws($$select set_lesson_tracker('40000000-0000-0000-0000-000000000001', '2026-11-16', '{1,4}', 'whole_year',
  '[{"term":1,"class_no":1,"state":"planned","planned_on":null},{"term":1,"class_no":2,"state":"planned","planned_on":"2026-11-16"},
    {"term":2,"class_no":1,"state":"planned","planned_on":"2026-11-19"}]')$$,
  'needs a date', 'A planned class without a date is refused');
select tests.throws($$select set_lesson_tracker('40000000-0000-0000-0000-000000000001', '2026-11-16', '{1,4}', 'remaining',
  '[{"term":1,"class_no":1,"state":"done_before","planned_on":null},{"term":1,"class_no":2,"state":"planned","planned_on":"2026-11-16"},
    {"term":2,"class_no":1,"state":"planned","planned_on":"2026-11-19"}]')$$,
  'Only classes already completed', 'A class not yet completed can''t be left out');
select tests.throws($$select set_lesson_tracker('40000000-0000-0000-0000-000000000001', '2026-11-16', '{0,8}', 'whole_year', (select v from good))$$,
  'Tick at least one teaching day', 'Weekdays must be 1 (Monday) to 7 (Sunday)');
select tests.throws($$select set_lesson_tracker('40000000-0000-0000-0000-000000000003', '2026-11-16', '{1,4}', 'whole_year', (select v from good))$$,
  'closed', 'A closed batch''s tracker can''t be set');
select tests.eq((select start_on::text || ' ' || (select count(*) from batch_class_dates where batch_id = '40000000-0000-0000-0000-000000000001')
  from batch_trackers where batch_id = '40000000-0000-0000-0000-000000000001'), '2026-11-16 3',
  'After all those refusals the tracker is exactly as it was');

-- Classes already done -----------------------------------------------------------------------------------------------
select tests.as_owner();
insert into batch_lessons (batch_id, lesson_id, status, started_on, completed_on) values
  ('40000000-0000-0000-0000-000000000001', '50000000-0000-0000-0000-000000000001', 'complete', '2026-11-10', '2026-11-12'),
  ('40000000-0000-0000-0000-000000000001', '50000000-0000-0000-0000-000000000011', 'complete', '2026-11-12', '2026-11-12');
select tests.as('admin');
select tests.throws($$select set_lesson_tracker('40000000-0000-0000-0000-000000000001', '2026-11-16', '{1,4}', 'whole_year',
  '[{"term":1,"class_no":1,"state":"done_before","planned_on":null},{"term":1,"class_no":2,"state":"planned","planned_on":"2026-11-16"},
    {"term":2,"class_no":1,"state":"planned","planned_on":"2026-11-19"}]')$$,
  'Only classes already completed', 'Done classes are only left out when planning the classes not yet done');
select tests.eq(set_lesson_tracker('40000000-0000-0000-0000-000000000001', '2026-11-16', '{1,4}', 'remaining',
  '[{"term":1,"class_no":1,"state":"done_before","planned_on":null},{"term":1,"class_no":2,"state":"planned","planned_on":"2026-11-16"},
    {"term":2,"class_no":1,"state":"planned","planned_on":"2026-11-19"}]')->>'done_before', '1',
  'Planning only the classes not yet done leaves the completed class out and starts the rest on the start date');
select tests.eq((select count(*) from batch_trackers where batch_id = '40000000-0000-0000-0000-000000000001'), 1::bigint,
  'Reset replaces the tracker, it doesn''t add a second one');

-- The student's Lesson Plan tab (my_lesson_plan) ---------------------------------------------------------------
select tests.as('family');
select tests.eq((select jsonb_array_length(my_lesson_plan())), 1, 'A student gets the one class they are in');
select tests.eq((select p->>'batch_id' || ' ' || (p->>'tracker') || ' ' || jsonb_array_length(p->'lessons') || ' '
  || jsonb_array_length(p->'progress') || ' ' || jsonb_array_length(p->'classes') from jsonb_array_elements(my_lesson_plan()) p),
  '40000000-0000-0000-0000-000000000001 true 5 2 3', 'It holds the class''s whole plan, its progress and the tracker''s dates');
select tests.eq((select string_agg(k, ',' order by k) from jsonb_object_keys(my_lesson_plan()->0->'lessons'->0) k),
  'active,class_no,code,id,module,name,term', 'Lessons carry only what the tab shows: no homework codes or Drive files');
select tests.eq((select d->>'planned_on' from jsonb_array_elements(my_lesson_plan()->0->'classes') d where d->>'class_no' = '2' and d->>'term' = '1'),
  '2026-11-16', 'The student sees the planned date the admin set');
select tests.as('lee');
select tests.eq((select p->>'batch_id' || ' ' || (p->>'tracker') || ' ' || jsonb_array_length(p->'progress') || ' ' || jsonb_array_length(p->'classes')
  from jsonb_array_elements(my_lesson_plan()) p), '40000000-0000-0000-0000-000000000002 false 0 0',
  'Lee sees only his own class (TB-2, no tracker yet), never TB-1''s progress or dates');
select tests.as('nobody');
select tests.eq(my_lesson_plan(), '[]'::jsonb, 'A login that isn''t a student gets nothing');
select tests.as('teacher1');
select tests.eq(my_lesson_plan(), '[]'::jsonb, 'A teacher gets nothing from the student function');
select tests.as('admin');
select tests.eq(my_lesson_plan(), '[]'::jsonb, 'Staff get nothing from the student function');
select tests.as(null);
select tests.throws($$select my_lesson_plan()$$, 'permission denied', 'Someone not signed in can''t call it');
select tests.as_owner();
update enrolments set ended_on = current_date where student_id = '30000000-0000-0000-0000-000000000003';
select tests.as('lee');
select tests.eq(my_lesson_plan(), '[]'::jsonb, 'A student who has left the class no longer sees its plan');
select tests.as('admin');

-- Removing a tracker --------------------------------------------------------------------------------------------------
select tests.eq(clear_lesson_tracker('40000000-0000-0000-0000-000000000001'), true, 'An admin removes the tracker');
select tests.eq((select count(*) from batch_class_dates where batch_id = '40000000-0000-0000-0000-000000000001'), 0::bigint,
  'Removing the tracker deletes its dates');
select tests.eq((select count(*) from batch_lessons where batch_id = '40000000-0000-0000-0000-000000000001' and status = 'complete'), 2::bigint,
  'Removing the tracker leaves what the class completed');

-- Re-importing the plan ---------------------------------------------------------------------------------------------
select tests.eq(import_lessons('maths', 5::smallint, '[
  {"term":1,"module":"Number","code":"TY5-L1","name":"Place value","position":1,"class_no":2,"homework":["TY5-A001","TY5-A002","TY5-A003"]},
  {"term":1,"module":"Number","code":"TY5-L2","name":"Rounding","position":2,"class_no":"","homework":[]},
  {"term":1,"module":"Number","code":"TY5-L3","name":"Adding","position":3,"class_no":1,"homework":[]},
  {"term":1,"module":"Number","code":"TY5-L4","name":"Revision","position":4,"homework":[]}]')->>'removed', '1',
  'A lesson no longer in the spreadsheet is counted as removed');
select tests.eq((select string_agg(code || '=' || coalesce(class_no::text, '-') || (case when active then '' else ' removed' end), ', ' order by code)
  from lessons where subject_id = 'maths' and year_group = 5),
  'TY5-L1=2, TY5-L2=-, TY5-L3=1, TY5-L4=-, TY5-L5=1 removed',
  'Re-import saves each Class No. (empty = none) and marks the missing lesson removed instead of deleting it');
select tests.eq((select count(*) from lessons where subject_id = 'maths' and year_group = 6 and active), 1::bigint,
  'Re-importing Year 5 doesn''t touch Year 6');
