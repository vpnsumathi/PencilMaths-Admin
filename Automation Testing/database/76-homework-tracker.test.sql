-- The Homework Tracker (20261120000001_homework_tracker.sql, guide 26): statuses, rates, "not given",
-- homework set before a student joined, Upcoming from the Lesson Tracker, who can read what, one school year at
-- a time (guide 27), and teachers seeing only their own batches, students and homework (20261124000001, guide 26
-- section 9). The checks before the last section ask for every year (year 0), so they pass on any date, even
-- in early September when some of the fixtures' homework falls in last school year.
-- Fixtures: TB-1 (Tom, Maths Y5) 40..01 with Sam 30..01 and Kim 30..02, H1 "Fractions sheet" (due in 4 days,
-- both Assigned); TB-2 (Tia) 40..02 with Lee. Lesson L1 "Place value" (Maths Y5) 50..01: Hw-1 and Hw-2 have
-- worksheets, Hw-3 has none.

select tests.as_owner();
-- Sam and Kim joined TB-1 60 days ago.
update enrolments set started_on = current_date - 60 where batch_id = '40000000-0000-0000-0000-000000000001';
insert into homework_sheets (id, batch_id, title, set_on, due_on, max_mark, lesson_homework_id) values
  -- H3: due 2 days ago. Sam submitted the day before it was due; Kim didn't (Overdue).
  ('70000000-0000-0000-0000-000000000003', '40000000-0000-0000-0000-000000000001', 'Decimals', current_date - 9, current_date - 2, 10, null),
  -- H4: Sam corrected 8 / 10, submitted 2 days late; Kim excused.
  ('70000000-0000-0000-0000-000000000004', '40000000-0000-0000-0000-000000000001', 'Place value · Hw-1 (TY5-A001)', current_date - 20, current_date - 12, 10, '60000000-0000-0000-0000-000000000001'),
  -- H5: no due date. Sam has it; Kim was never given it (an audit gap).
  ('70000000-0000-0000-0000-000000000005', '40000000-0000-0000-0000-000000000001', 'Puzzle', current_date - 1, null, null, null);
insert into homework_results (sheet_id, student_id, status, mark, received_on, marked_on) values
  ('70000000-0000-0000-0000-000000000003', '30000000-0000-0000-0000-000000000001', 'received', null, current_date - 3, null),
  ('70000000-0000-0000-0000-000000000003', '30000000-0000-0000-0000-000000000002', 'pending', null, null, null),
  ('70000000-0000-0000-0000-000000000004', '30000000-0000-0000-0000-000000000001', 'marked', 8, current_date - 10, current_date - 7),
  ('70000000-0000-0000-0000-000000000004', '30000000-0000-0000-0000-000000000002', 'excused', null, null, null),
  ('70000000-0000-0000-0000-000000000005', '30000000-0000-0000-0000-000000000001', 'pending', null, null, null);
insert into file_links (owner_type, owner_id, student_id, provider, external_id, label) values
  ('homework_submission', '70000000-0000-0000-0000-000000000003', '30000000-0000-0000-0000-000000000001', 'google_drive', 'sam-h3', 'sam-h3.jpg'),
  ('homework_correction', '70000000-0000-0000-0000-000000000004', '30000000-0000-0000-0000-000000000001', 'google_drive', 'sam-h4-marked', 'sam-h4-marked.pdf');
insert into homework_markups (sheet_id, student_id, source_file_id, data, draft_file_id)
values ('70000000-0000-0000-0000-000000000003', '30000000-0000-0000-0000-000000000001', gen_random_uuid(), '{"v":1,"marks":[]}', 'draft-1');
-- Max joins TB-1 today: older homework is "set before joining", not "not given".
update enrolments set batch_id = '40000000-0000-0000-0000-000000000001', started_on = current_date
where student_id = '30000000-0000-0000-0000-000000000004';
-- A Lesson Tracker with Place value (Class 1) planned 5 days ago.
update lessons set class_no = 1 where id = '50000000-0000-0000-0000-000000000001';
insert into batch_trackers (batch_id, start_on, weekdays, scope) values ('40000000-0000-0000-0000-000000000001', current_date - 5, '{1}', 'whole_year');
insert into batch_class_dates (batch_id, term, class_no, state, planned_on, lesson_ids)
values ('40000000-0000-0000-0000-000000000001', 1, 1, 'planned', current_date - 5, array['50000000-0000-0000-0000-000000000001']::uuid[]);

-- The rules ---------------------------------------------------------------------------------------------------
select tests.eq(homework_state('pending', current_date - 1, current_date), 'overdue', 'Assigned and past its due date is Overdue');
select tests.eq(homework_state('pending', current_date, current_date), 'assigned', 'Due today is still Assigned');
select tests.eq(homework_state('pending', null, current_date), 'assigned', 'No due date is never Overdue');
select tests.eq(homework_state('received', current_date - 9, current_date), 'submitted', 'received shows as Submitted');
select tests.eq(homework_state('marked', null, current_date), 'corrected', 'marked shows as Corrected');
select tests.eq(homework_in_on('marked', null, current_date - 1), current_date - 1, 'Paper homework corrected without an upload counts as in on its correction day');

-- Student view: Sam -------------------------------------------------------------------------------------------
select tests.as('office');
create temp table sam as select homework_tracker_student('30000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001', 0::smallint) as v;
select tests.eq((select jsonb_array_length(v->'rows') from sam), 4, 'Sam''s view lists his four homework');
select tests.eq((select string_agg(r->>'state', ',' order by r->>'title') from sam, jsonb_array_elements(v->'rows') r),
  'submitted,assigned,corrected,assigned', 'Each homework has the right status (Decimals, Fractions, Place value, Puzzle)');
select tests.eq((select v->'totals' from sam),
  '{"assigned":2,"overdue":0,"submitted":1,"corrected":1,"excused":0,"not_given":0,"due":2,"done":2,"timed":2,"on_time":1,"mark_pct":80,"correction_days":3.0}'::jsonb,
  'Sam''s totals: 2 done of 2 due, 1 of 2 on time, average mark 80%, corrected after 3 days');
select tests.eq((select r->>'lesson_code' || ' Hw-' || (r->>'slot') from sam, jsonb_array_elements(v->'rows') r where r->>'title' like 'Place%'),
  'TY5-L1 Hw-1', 'Lesson library homework shows its lesson code and Hw slot');
select tests.eq((select (r->'handed'->0->>'label') || ' ' || (r->>'draft') from sam, jsonb_array_elements(v->'rows') r where r->>'title' = 'Decimals'),
  'sam-h3.jpg true', 'A row lists the student''s submitted file and whether a marked sheet waits to be sent');
select tests.eq((select r->'corrected'->0->>'label' from sam, jsonb_array_elements(v->'rows') r where r->>'title' like 'Place%'),
  'sam-h4-marked.pdf', 'A row lists the corrected sheet');
select tests.eq((select r->'sheets'->0->>'label' from sam, jsonb_array_elements(v->'rows') r where r->>'title' = 'Fractions sheet'),
  'fractions.pdf', 'A row lists the worksheet');
select tests.eq((select (v->'classes'->0->>'code') || ' ' || (v->'classes'->0->>'current') from sam), 'TB-1 true', 'Sam''s class is listed as current');

-- Kim: overdue, excused, not given -------------------------------------------------------------------------------
create temp table kim as select homework_tracker_student('30000000-0000-0000-0000-000000000002', null, 0::smallint) as v;
select tests.eq((select string_agg(r->>'state', ',' order by r->>'title') from kim, jsonb_array_elements(v->'rows') r),
  'overdue,assigned,excused,not_given', 'Kim: Decimals Overdue, Fractions Assigned, Place value Excused, Puzzle Not given');
select tests.eq((select (v->'totals'->>'due') || '/' || (v->'totals'->>'done') || '/' || (v->'totals'->>'not_given') from kim), '1/0/1',
  'Excused is left out of the rates; Overdue counts as due and not done');

-- Max joined today ---------------------------------------------------------------------------------------------
create temp table mx as select homework_tracker_student('30000000-0000-0000-0000-000000000004', '40000000-0000-0000-0000-000000000001', 0::smallint) as v;
select tests.eq((select jsonb_array_length(v->'rows') || ' ' || (v->>'before_joining') from mx), '0 4',
  'Homework set before a student joined is not "not given": it is only counted');

-- Upcoming -----------------------------------------------------------------------------------------------------
select tests.eq((select string_agg((u->>'code') || ':' || (u->>'kind') || ':' || (u->>'behind') || ':' || (u->>'no_worksheet'), ',' order by u->>'slot')
  from sam, jsonb_array_elements(v->'upcoming'->'40000000-0000-0000-0000-000000000001') u),
  'TY5-A002:upcoming:true:false,TY5-A003:upcoming:true:true',
  'Upcoming lists Hw-2 and Hw-3 (Hw-1 was sent), behind plan, and Hw-3 has no worksheet');
select tests.eq((select (u->>'planned_on')::date from sam, jsonb_array_elements(v->'upcoming'->'40000000-0000-0000-0000-000000000001') u limit 1),
  current_date - 5, 'Upcoming takes the planned date from the Lesson Tracker');
select tests.as_owner();
insert into batch_lessons (batch_id, lesson_id, status, completed_on) values ('40000000-0000-0000-0000-000000000001', '50000000-0000-0000-0000-000000000001', 'complete', current_date);
select tests.as('office');
select tests.eq((select string_agg(u->>'kind' || ':' || (u->>'behind'), ',') from jsonb_array_elements(homework_tracker_upcoming('40000000-0000-0000-0000-000000000001')) u),
  'not_sent:false,not_sent:false', 'Once the lesson is completed, homework never sent shows as Not sent');
select tests.eq(jsonb_array_length(homework_tracker_upcoming('40000000-0000-0000-0000-000000000002')), 3,
  'A batch without a tracker still lists its plan''s homework, without dates');
select tests.ok((select bool_and(u->'planned_on' = 'null'::jsonb) from jsonb_array_elements(homework_tracker_upcoming('40000000-0000-0000-0000-000000000002')) u),
  'No tracker: no planned dates');

-- Batch view ---------------------------------------------------------------------------------------------------
create temp table tb1 as select homework_tracker_batch('40000000-0000-0000-0000-000000000001', 0::smallint, 0::smallint) as v;
select tests.eq((select string_agg(s->>'first_name', ',' order by o) from tb1, jsonb_array_elements(v->'students') with ordinality x(s, o)),
  'Kim,Max,Sam', 'The batch view lists every member, current ones first');
select tests.eq((select v->'terms' from tb1), '[{"term":1,"sheets":1},{"term":0,"sheets":3}]'::jsonb,
  'Terms: Term 1 has one Lesson library homework; three other homework');
select tests.eq((select jsonb_array_length(v->'sheets') || ' ' || jsonb_array_length(v->'cells') from tb1), '3 6',
  'Other homework: 3 columns, 6 cells: Sam and Kim each have 3 (Kim''s Puzzle is Not given), Max has none');
select tests.ok((select count(*) = 1 from tb1, jsonb_array_elements(v->'cells') c where c->>2 = 'not_given'), 'One Not given cell');
select tests.eq((select (v->'tiles') - 'oldest_submitted' from tb1),
  '{"assigned":3,"overdue":1,"submitted":1,"corrected":1,"not_given":1}'::jsonb, 'Batch tiles count every current member''s homework');
select tests.eq((select s->'totals'->>'mark_pct' from tb1, jsonb_array_elements(v->'students') s where s->>'first_name' = 'Sam'), '80',
  'Each student has totals for the whole year');
select tests.eq((select v->>'term' from homework_tracker_batch('40000000-0000-0000-0000-000000000001', null, 0::smallint) v), '0',
  'With no term chosen, the batch view opens on the term of the newest homework');
select tests.ok((select (v->'batch'->>'tracker')::boolean from tb1), 'The batch view says whether the batch has a Lesson Tracker');

-- Who can read what ----------------------------------------------------------------------------------------------
select tests.as('teacher1');
select tests.eq((select jsonb_array_length(homework_tracker_student('30000000-0000-0000-0000-000000000001', null, 0::smallint)->'rows')), 4,
  'Tom reads the homework of a student in his batch');
select tests.as('teacher2');
select tests.eq((select jsonb_array_length(homework_tracker_student('30000000-0000-0000-0000-000000000001', null, 0::smallint)->'rows')), 0,
  'Tia reads nothing for a student who isn''t in her batches');
select tests.eq((select jsonb_array_length(v->'cells') from homework_tracker_batch('40000000-0000-0000-0000-000000000001', 0::smallint, 0::smallint) v), 0,
  'Tia reads no cells for another teacher''s batch');
select tests.as('lee');
select tests.eq((select jsonb_array_length(homework_tracker_student('30000000-0000-0000-0000-000000000001', null, 0::smallint)->'rows')), 0,
  'A student login reads nobody else''s homework');
select tests.as(null);
select tests.throws($$select homework_tracker_batch('40000000-0000-0000-0000-000000000001')$$, 'permission denied',
  'Someone not signed in can''t call it');

-- One school year at a time (guide 27) ----------------------------------------------------------------------------
-- Y = this school year. Two homework of TB-1 from earlier years, given to Sam only (his result rows make them his):
-- H6 last year (corrected 9 / 10), H7 two years ago (never submitted: Overdue). And one for the closed TB-3.
select tests.as_owner();
create temp table sy as select homework_school_year(current_date) as y;
grant select on sy to public;
insert into homework_sheets (id, batch_id, title, set_on, due_on, max_mark)
select '70000000-0000-0000-0000-000000000006'::uuid, '40000000-0000-0000-0000-000000000001'::uuid, 'Last year', make_date(y - 1, 10, 1), make_date(y - 1, 10, 8), 10 from sy
union all
select '70000000-0000-0000-0000-000000000007', '40000000-0000-0000-0000-000000000001', 'Two years ago', make_date(y - 2, 10, 1), make_date(y - 2, 10, 8), 10 from sy
union all
select '70000000-0000-0000-0000-000000000008', '40000000-0000-0000-0000-000000000003', 'Science two years ago', make_date(y - 2, 11, 1), null, null from sy;
insert into homework_results (sheet_id, student_id, status, mark, received_on, marked_on)
select '70000000-0000-0000-0000-000000000006'::uuid, '30000000-0000-0000-0000-000000000001'::uuid, 'marked'::homework_status, 9, make_date(y - 1, 10, 5), make_date(y - 1, 10, 6) from sy
union all
select '70000000-0000-0000-0000-000000000007', '30000000-0000-0000-0000-000000000001', 'pending', null, null, null from sy;
select tests.as('office');

select tests.eq(homework_school_year('2026-08-31') || ' ' || homework_school_year('2026-09-01') || ' ' || homework_school_year('2027-08-31'),
  '2025 2026 2026', 'A school year runs from 1 September to 31 August');
create temp table sam_now as select homework_tracker_student('30000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001') as v;
select tests.eq((select (v->>'year')::int from sam_now), (select y from sy), 'The Student view opens on this school year while they are in a class');
select tests.ok((select coalesce(bool_and((r->>'set_on')::date >= make_date(y, 9, 1)), true) from sam_now, sy, jsonb_array_elements(v->'rows') r),
  'It lists only this school year''s homework');
select tests.ok((select v->'years' @> jsonb_build_array(jsonb_build_object('year', y - 2, 'homework', 1, 'action', 1)) from sam_now, sy),
  'Each earlier year is offered with its number of homework and how many need action');
create temp table sam_old as select homework_tracker_student('30000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001', (select y - 2 from sy)::smallint) as v;
select tests.eq((select string_agg((r->>'title') || ':' || (r->>'state'), ',') from sam_old, jsonb_array_elements(v->'rows') r),
  'Two years ago:overdue', 'Choosing a school year lists that year''s homework only');
select tests.eq((select (v->'totals'->>'overdue') || ' ' || (v->'upcoming')::text from sam_old), '1 {}',
  'Totals are for that year; Upcoming is only for this school year');
create temp table tb_old as select homework_tracker_batch('40000000-0000-0000-0000-000000000001', null, (select y - 2 from sy)::smallint) as v;
select tests.eq((select v->'terms' from tb_old), '[{"term":0,"sheets":1}]'::jsonb, 'The Batch view for an earlier year has only that year''s homework');
select tests.eq((select string_agg(s->>'first_name', ',') || ' ' || jsonb_array_length(v->'cells') || ' ' || (v->'tiles'->>'overdue') || ' ' || (v->'upcoming')::text
  from tb_old, jsonb_array_elements(v->'students') s group by v),
  'Sam 1 1 []', 'Earlier year: only who had its homework, tiles count them, no Upcoming');
select tests.eq((select (v->>'year')::int from homework_tracker_batch('40000000-0000-0000-0000-000000000001') v), (select y from sy),
  'An open batch opens on this school year');
select tests.eq((select (v->>'year')::int from homework_tracker_batch('40000000-0000-0000-0000-000000000003') v), (select y - 2 from sy),
  'A closed batch opens on the school year of its newest homework');
select tests.eq((select count(*)::int from pg_proc where proname in ('homework_tracker_student', 'homework_tracker_batch')), 2,
  'One function of each name (the version without a school year is removed)');

-- Teachers: only their own batches, students and homework (20261124000001, guide 26 section 9) -----------------
-- Sam also takes Science with Tia (TB-4, with one homework he submitted). Kim has left TB-1. TB-1 has moved up to
-- Year 6, so Tom's rules now show the Year 6 Lesson library (H4 is a Year 5 library homework). Library homework in
-- Tia's TB-2 (H10) and in Tom's closed TB-3 (H11), to check who gets lesson details.
select tests.as_owner();
insert into batches (id, code, subject_id, year_group, teacher_id, capacity, started_on)
values ('40000000-0000-0000-0000-000000000004', 'TB-4', 'science', 5, '10000000-0000-0000-0000-000000000002', 6, current_date - 60);
insert into enrolments (student_id, subject_id, batch_id, started_on)
values ('30000000-0000-0000-0000-000000000001', 'science', '40000000-0000-0000-0000-000000000004', current_date - 60);
insert into homework_sheets (id, batch_id, title, set_on, due_on, max_mark)
values ('70000000-0000-0000-0000-000000000009', '40000000-0000-0000-0000-000000000004', 'Science sheet', current_date - 5, current_date + 2, 10);
insert into homework_results (sheet_id, student_id, status, received_on)
values ('70000000-0000-0000-0000-000000000009', '30000000-0000-0000-0000-000000000001', 'received', current_date - 1);
insert into file_links (owner_type, owner_id, student_id, provider, external_id, label) values
  ('homework_sheet', '70000000-0000-0000-0000-000000000009', null, 'google_drive', 'sci-sheet', 'science.pdf'),
  ('homework_submission', '70000000-0000-0000-0000-000000000009', '30000000-0000-0000-0000-000000000001', 'google_drive', 'sam-sci', 'sam-science.jpg');
update enrolments set ended_on = current_date - 1
where student_id = '30000000-0000-0000-0000-000000000002' and batch_id = '40000000-0000-0000-0000-000000000001';
update batches set year_group = 6 where id = '40000000-0000-0000-0000-000000000001';
insert into homework_sheets (id, batch_id, title, set_on, due_on, max_mark, lesson_homework_id) values
  ('70000000-0000-0000-0000-000000000010', '40000000-0000-0000-0000-000000000002', 'Place value · Hw-2', current_date - 4, current_date + 3, 10, '60000000-0000-0000-0000-000000000002'),
  ('70000000-0000-0000-0000-000000000011', '40000000-0000-0000-0000-000000000003', 'Algebra · Hw-1', current_date - 40, null, 10, '60000000-0000-0000-0000-000000000004');
create temp table hw_ids as select array['70000000-0000-0000-0000-000000000004', '70000000-0000-0000-0000-000000000010',
  '70000000-0000-0000-0000-000000000011']::uuid[] as all3;
grant select on hw_ids to public;

select tests.as('office');
select tests.eq((select string_agg(c->>'code', ',' order by c->>'code') from jsonb_array_elements(
  homework_tracker_student('30000000-0000-0000-0000-000000000001', null, 0::smallint)->'classes') c),
  'TB-1,TB-4', 'Staff see all of Sam''s classes (Tom''s Maths and Tia''s Science)');
select tests.eq((select string_agg(s->>'first_name' || ':' || (s->>'current'), ',' order by s->>'first_name') from jsonb_array_elements(
  homework_tracker_batch('40000000-0000-0000-0000-000000000001', 0::smallint, 0::smallint)->'students') s),
  'Kim:false,Max:true,Sam:true', 'Staff see Kim in TB-1 as someone who left');

select tests.as('teacher1');
create temp table tom_sam as select homework_tracker_student('30000000-0000-0000-0000-000000000001', null, 0::smallint) as v;
select tests.eq((select string_agg(c->>'code', ',') from tom_sam, jsonb_array_elements(v->'classes') c), 'TB-1',
  'Tom: Sam''s "All their classes" lists only Tom''s own batch, not Tia''s Science');
select tests.ok((select count(*) = 0 from tom_sam, jsonb_array_elements(v->'rows') r where r->>'batch_id' = '40000000-0000-0000-0000-000000000004'),
  'Tom: none of Sam''s Science homework (another teacher''s batch) is listed');
select tests.ok((select position('sam-science' in v::text) = 0 and position('science.pdf' in v::text) = 0 from tom_sam),
  'Tom: no worksheet or submitted file from another teacher''s batch');
select tests.eq((select v->'upcoming' ? '40000000-0000-0000-0000-000000000004' from tom_sam), false,
  'Tom: no Upcoming for another teacher''s batch');
select tests.eq((select r->>'lesson_code' || ' T' || (r->>'term') || ' Hw-' || (r->>'slot') from tom_sam, jsonb_array_elements(v->'rows') r where r->>'title' like 'Place%'),
  'TY5-L1 T1 Hw-1', 'Tom: in a batch moved up a year group, last year group''s library homework keeps its lesson and term');
create temp table tom_tb1 as select homework_tracker_batch('40000000-0000-0000-0000-000000000001', 1::smallint, 0::smallint) as v;
select tests.eq((select string_agg(s->>'first_name', ',' order by s->>'first_name') from tom_tb1, jsonb_array_elements(v->'students') s), 'Max,Sam',
  'Tom: the batch view lists only the students in his batch now (Kim, who left, is not shown)');
select tests.eq((select jsonb_array_length(v->'sheets') || ' ' || (v->'sheets'->0->>'lesson_code') from tom_tb1), '1 TY5-L1',
  'Tom: Term 1 still holds the Year 5 library homework (not moved to Other homework)');
select tests.eq((select jsonb_array_length(homework_tracker_student('30000000-0000-0000-0000-000000000002', null, 0::smallint)->'rows')
               + jsonb_array_length(homework_tracker_student('30000000-0000-0000-0000-000000000002', null, 0::smallint)->'classes')), 0,
  'Tom: nothing for Kim once she has left his batch');
select tests.eq((select (v->'batch')::text || ' ' || jsonb_array_length(v->'students') || ' ' || jsonb_array_length(v->'years')
  from homework_tracker_batch('40000000-0000-0000-0000-000000000004', null, 0::smallint) v), 'null 0 0',
  'Tom: another teacher''s batch shows nothing (no batch, students or homework)');
select tests.eq((select (v->'batch')::text || ' ' || jsonb_array_length(v->'years')
  from homework_tracker_batch('40000000-0000-0000-0000-000000000003', null, 0::smallint) v), 'null 0',
  'Tom: his own closed batch shows nothing (teachers see open batches only, as everywhere else)');
select tests.eq(jsonb_array_length(homework_tracker_upcoming('40000000-0000-0000-0000-000000000004')), 0,
  'Tom: no Upcoming list for another teacher''s batch');
select tests.eq((select string_agg(hw_code, ',') from homework_tracker_lessons((select all3 from hw_ids))), 'TY5-A001',
  'Tom: lesson details only for homework of his open batch, not of another teacher''s batch or his closed batch');

select tests.as('teacher2');
select tests.eq((select string_agg(c->>'code', ',') from jsonb_array_elements(
  homework_tracker_student('30000000-0000-0000-0000-000000000001', null, 0::smallint)->'classes') c), 'TB-4',
  'Tia: Sam''s classes are only her Science batch');
select tests.eq((select string_agg(r->>'title', ',') from jsonb_array_elements(
  homework_tracker_student('30000000-0000-0000-0000-000000000001', null, 0::smallint)->'rows') r), 'Science sheet',
  'Tia: Sam''s homework is only her batch''s');
select tests.eq((select string_agg(hw_code, ',') from homework_tracker_lessons((select all3 from hw_ids))), 'TY5-A002',
  'Tia: lesson details only for her own batch''s homework, not Tom''s');
select tests.as('teacher_left');
select tests.eq((select jsonb_array_length(v->'students') from homework_tracker_batch('40000000-0000-0000-0000-000000000001', null, 0::smallint) v), 0,
  'A teacher who has left reads nothing');
select tests.as('lee');
select tests.eq((select count(*)::int from homework_tracker_lessons((select all3 from hw_ids))), 0,
  'A student login gets no lesson details, even for their own batch''s homework');
select tests.as('office');
select tests.eq((select string_agg(hw_code, ',' order by hw_code) from homework_tracker_lessons((select all3 from hw_ids))), 'TY5-A001,TY5-A002,TY6-A001',
  'Staff get lesson details for any homework');
select tests.as(null);
select tests.throws($$select * from homework_tracker_lessons(array['70000000-0000-0000-0000-000000000004']::uuid[])$$, 'permission denied',
  'Someone not signed in can''t ask for lesson details');
