-- Report a problem with a question (guide AI-11).
-- From fixtures.sql: Sam and Kim are in TB-1 (Maths Y5, Tom = teacher1); "family" is one login for both; Lee is in TB-2.
-- Nobody teaches Maths Year 6. Lesson L1 "Place value" (Maths Y5) has Hw-1 60..01 (PDF drv-1); L2 is Maths Y6 (60..04).

select tests.as('admin');
create temp table qr (k text primary key, v uuid);
grant all on qr to public;
insert into qr select 'w1', new_worksheet_version('60000000-0000-0000-0000-000000000001');
select save_worksheet_draft((select v from qr where k = 'w1'),
  '[{"label": "1", "text": "What is the 4 worth in 472,586?", "answer_type": "number", "answer": {"value": "40000"}, "skill": "value of a digit", "difficulty": 1},
    {"label": "2", "text": "Write 3 tenths as a decimal.", "answer_type": "number", "answer": {"value": "0.3"}, "skill": "value of a digit", "difficulty": 1},
    {"label": "3", "text": "Which digit is in the hundreds place on the place value chart?", "answer_type": "number", "answer": {"value": "5"}, "skill": "value of a digit", "difficulty": 1}]');
select approve_worksheet_version((select v from qr where k = 'w1'), 'drv-1');
insert into qr select 'q' || x.label, qv.question_id
from worksheet_version_questions x join question_versions qv on qv.id = x.question_version_id
where x.worksheet_version_id = (select v from qr where k = 'w1');
insert into qr select 'y6w', new_worksheet_version('60000000-0000-0000-0000-000000000004');
select save_worksheet_draft((select v from qr where k = 'y6w'),
  '[{"label": "1", "text": "What is the 3 worth in 3,000,000?", "answer_type": "number", "answer": {"value": "3000000"}, "skill": "value of a digit"}]');
select approve_worksheet_version((select v from qr where k = 'y6w'), 'drv-4');
insert into qr select 'y6q', q.id from questions q where q.lesson_homework_id = '60000000-0000-0000-0000-000000000004';
-- Sam's pack: question 1 = Q2, question 2 = Q3.
insert into qr select 'pack', save_revision_pack('30000000-0000-0000-0000-000000000001', 'Place value practice', (
  select jsonb_agg(jsonb_build_object('lesson_id', '50000000-0000-0000-0000-000000000001', 'question_version_id', x.question_version_id) order by x.position)
  from worksheet_version_questions x where x.worksheet_version_id = (select v from qr where k = 'w1') and x.position > 1));

create function pg_temp.kim_choice() returns text language sql as $$
  select string_agg(source, ', ' order by ord) || ' of ' || coalesce(min(available), 0)
  from choose_revision_questions('30000000-0000-0000-0000-000000000002', array['50000000-0000-0000-0000-000000000001']::uuid[])
       with ordinality t(area_no, lesson_id, lesson_code, lesson_name, available, question_id, question_version_id, source,
         text, answer_type, answer, accepted_forms, marks, marking_notes, skill, difficulty, ord)
  where question_id is not null
$$;
grant execute on function pg_temp.kim_choice() to public;
select tests.eq(pg_temp.kim_choice(), 'TY5-A001 Q1, TY5-A001 Q2, TY5-A001 Q3 of 3', 'Before any report, all three questions can go in a pack');

-- Staff report a question in the bank.
select tests.lives($$select report_question((select v from qr where k = 'q1'), 'wrong_answer', ' The   answer should be 400,000. ')$$,
  'Staff can report an approved question');
select tests.eq((select reason || '|' || note || '|' || reporter || '|' || status from question_reports),
  'wrong_answer|The answer should be 400,000.|staff|open', 'The report is saved open, with the note tidied');
select tests.eq((select question_version_id from question_reports),
  (select x.question_version_id from worksheet_version_questions x join question_versions qv on qv.id = x.question_version_id
   where x.worksheet_version_id = (select v from qr where k = 'w1') and qv.question_id = (select v from qr where k = 'q1')),
  'It records the approved wording that was seen');
select report_question((select v from qr where k = 'q1'), 'unclear', 'Also unclear.');
select tests.eq((select count(*) || ' ' || min(reason) from question_reports), '1 unclear', 'Reporting the same question again updates the open report');
select tests.throws($$select report_question((select v from qr where k = 'q2'), 'other')$$,
  'Say what is wrong with the question.', '"Something else" needs a note');
select tests.throws($$select report_question((select v from qr where k = 'q2'), 'too hard')$$,
  'Choose what is wrong with the question.', 'Only the four reasons are accepted');
select tests.eq(pg_temp.kim_choice(), 'TY5-A001 Q2, TY5-A001 Q3 of 2', 'A reported question is left out of new packs');

-- A draft question can't be reported: it is changed directly.
insert into qr select 'w2', new_worksheet_version('60000000-0000-0000-0000-000000000001');
select save_worksheet_draft((select v from qr where k = 'w2'), (
  select jsonb_agg(jsonb_build_object('question_id', qv.question_id, 'label', x.label, 'text', qv.text, 'answer_type', qv.answer_type,
                                      'answer', qv.answer, 'skill', qv.skill, 'difficulty', qv.difficulty) order by x.position)
  from worksheet_version_questions x join question_versions qv on qv.id = x.question_version_id
  where x.worksheet_version_id = (select v from qr where k = 'w1'))
  || '[{"label": "4", "text": "Round 35 to the nearest 10.", "answer_type": "number", "answer": {"value": "40"}, "skill": "rounding"}]'::jsonb);
select tests.throws($$select report_question((select q.id from questions q where q.lesson_homework_id = '60000000-0000-0000-0000-000000000001'
                                               and q.id not in (select v from qr where k like 'q_')), 'unclear')$$,
  'Only approved questions can be reported', 'A question only in a draft can''t be reported');

-- Teachers: of that subject and year yes; of another year, no. Other signed-in people, no.
select tests.as('teacher1');
select tests.lives($$select report_question((select v from qr where k = 'q2'), 'unclear', 'Tenths or tens?')$$,
  'Sam''s teacher can report a Year 5 question');
select tests.eq((select reporter from question_reports where question_id = (select v from qr where k = 'q2')), 'teacher', 'and it says a teacher reported it');
select tests.throws($$select report_question((select v from qr where k = 'y6q'), 'unclear')$$, 'Not allowed', 'but not a Year 6 question they don''t teach');
select tests.as('nobody');
select tests.throws($$select report_question((select v from qr where k = 'q2'), 'unclear')$$, 'Not allowed', 'Someone who isn''t staff or a teacher can''t');

-- Students report by question number, on their own pack only.
select tests.as('family');
select switch_student('30000000-0000-0000-0000-000000000001');
select tests.lives($$select report_my_pack_question((select v from qr where k = 'pack'), 2, 'needs_picture', 'Which chart?')$$,
  'Sam can report question 2 of his pack');
select tests.eq((select jsonb_agg(e - 'created_at') from jsonb_array_elements(my_question_reports()) e),
  jsonb_build_array(jsonb_build_object('pack_id', (select v from qr where k = 'pack'), 'position', 2, 'reason', 'needs_picture', 'status', 'open')),
  'and sees his report on the page');
select tests.throws($$select report_my_pack_question((select v from qr where k = 'pack'), 9, 'unclear')$$,
  'This pack has no question 9.', 'A question number not in the pack is refused');
select tests.eq((select count(*) from question_reports), 0::bigint, 'Students can''t read the reports table');
select tests.eq((select count(*) from question_report_list), 0::bigint, 'or the report list');
select tests.throws($$select save_question_report((select v from qr where k = 'q1'), null, null, null, 'unclear', null, 'staff', null)$$,
  'permission denied', 'and can''t save a report any other way');
select switch_student('30000000-0000-0000-0000-000000000002');
select tests.throws($$select report_my_pack_question((select v from qr where k = 'pack'), 1, 'unclear')$$,
  'Not your revision pack.', 'Kim can''t report on Sam''s pack');
select tests.eq(my_question_reports(), '[]'::jsonb, 'and doesn''t see Sam''s reports');
select tests.as('lee');
select tests.throws($$select report_my_pack_question((select v from qr where k = 'pack'), 1, 'unclear')$$,
  'Not your revision pack.', 'Nor can another student');

-- Staff report from the pack page: it records the pack and the question's number in it.
select tests.as('admin');
select report_question((select v from qr where k = 'q3'), 'wrong_answer', 'Answer missing the chart.', (select v from qr where k = 'pack'));
select tests.eq((select pack_position || ' ' || reporter from question_reports where question_id = (select v from qr where k = 'q3') and student_id is null),
  '2 staff', 'A report from a pack page records its number in the pack');
select tests.eq((select count(*) from question_reports where question_id = (select v from qr where k = 'q3') and status = 'open'),
  2::bigint, 'and is a separate report from the student''s');
select tests.throws($$select report_question((select v from qr where k = 'q1'), 'unclear', null, (select v from qr where k = 'pack'))$$,
  'That question is not in this pack.', 'The question must be in that pack');
select tests.eq((select label || ' ' || homework_code || ' ' || (pack_student_id = '30000000-0000-0000-0000-000000000001')
                 from question_report_list where question_id = (select v from qr where k = 'q3') and reporter = 'student'),
  '3 TY5-A001 true', 'The report list gives the label, worksheet and whose pack it came from');
select tests.as('teacher2');
select tests.throws($$select report_question((select v from qr where k = 'q3'), 'unclear', null, (select v from qr where k = 'pack'))$$,
  'Not allowed', 'A teacher who doesn''t teach Sam can''t report from his pack');

-- Reading: whoever can see the question.
select tests.as('admin');
select report_question((select v from qr where k = 'y6q'), 'unclear', 'Too many zeros to read.');
select tests.as('teacher1');
select tests.eq((select count(*) from question_reports), 4::bigint, 'Tom sees the Year 5 reports');
select tests.eq((select count(*) from question_reports where question_id = (select v from qr where k = 'y6q')), 0::bigint, 'but not the Year 6 one');

-- Dealing with reports: admins and teachers of that subject and year.
select tests.as('office');
select tests.throws($$select resolve_question_reports((select v from qr where k = 'q2'), 'dismissed')$$, 'Not allowed',
  'Office staff can read but not close reports');
select tests.as('teacher1');
select tests.eq(resolve_question_reports((select v from qr where k = 'q2'), 'dismissed', 'Tenths is right.'), 1, 'Tom marks Q2 Not a problem');
select tests.eq((select status || '|' || resolve_note from question_reports where question_id = (select v from qr where k = 'q2')),
  'dismissed|Tenths is right.', 'The report is closed with his note');
select tests.as('admin');
select tests.eq(resolve_question_reports((select v from qr where k = 'q3'), 'kept_out'), 2, 'Keep out of packs closes both open reports on Q3');
select tests.throws($$select resolve_question_reports((select v from qr where k = 'q3'), 'fixed')$$,
  'Choose Not a problem, Keep out of packs or Put back in packs.', '"Fixed" only comes from approving a change');
select tests.eq(pg_temp.kim_choice(), 'TY5-A001 Q2 of 1', 'Q2 is back in packs; Q1 (open) and Q3 (kept out) are not');
select tests.as('family');
select switch_student('30000000-0000-0000-0000-000000000001');
select tests.eq((select e->>'status' from jsonb_array_elements(my_question_reports()) e), 'kept_out', 'Sam sees that his report was acted on');
select tests.as('admin');
select report_question((select v from qr where k = 'q3'), 'wrong_answer', 'Is 5 right?');
select tests.eq(resolve_question_reports((select v from qr where k = 'q3'), 'dismissed'), 1,
  'Not a problem on a new report closes only that one');
select tests.eq(pg_temp.kim_choice(), 'TY5-A001 Q2 of 1', 'so Q3 is still kept out');
select tests.eq(resolve_question_reports((select v from qr where k = 'q3'), 'put_back'), 2, 'Put back in packs');
select tests.eq((select count(*) from question_reports where question_id = (select v from qr where k = 'q3') and resolve_note = 'Put back in packs'),
  2::bigint, 'and the reports say so');
select tests.eq(pg_temp.kim_choice(), 'TY5-A001 Q2, TY5-A001 Q3 of 2', 'and Q3 can go into packs again');

-- Fixing: approving a version that changes or removes a question closes its open reports; untouched ones stay open.
insert into qr select 'e1', new_worksheet_version('60000000-0000-0000-0000-000000000001', null, 'extra');
select save_worksheet_draft((select v from qr where k = 'e1'),
  '[{"label": "1", "text": "What is the 9 worth in 9,040?", "answer_type": "number", "answer": {"value": "9000"}, "skill": "value of a digit"}]');
select approve_worksheet_version((select v from qr where k = 'e1'), 'drv-1');
select report_question((select q.id from questions q where q.lesson_homework_id = '60000000-0000-0000-0000-000000000001' and q.kind = 'extra'), 'unclear', 'Comma?');
select report_question((select v from qr where k = 'q3'), 'unclear', 'Still unclear.');
select save_worksheet_draft((select v from qr where k = 'w2'), (
  select jsonb_agg(jsonb_build_object('question_id', qv.question_id, 'label', x.label,
                                      'text', qv.text, 'answer_type', qv.answer_type,
                                      'answer', case when x.label = '1' then '{"value": "400000"}'::jsonb else qv.answer end,
                                      'skill', qv.skill, 'difficulty', qv.difficulty) order by x.position)
  from worksheet_version_questions x join question_versions qv on qv.id = x.question_version_id
  where x.worksheet_version_id = (select v from qr where k = 'w1')));
select approve_worksheet_version((select v from qr where k = 'w2'), 'drv-1');
select tests.eq((select status || '|' || resolve_note from question_reports where question_id = (select v from qr where k = 'q1')),
  'fixed|Changed in version 2', 'Approving a changed Q1 closes its report as fixed');
select tests.eq((select status from question_reports where question_id = (select v from qr where k = 'q3') and status = 'open'),
  'open', 'Q3 was not changed, so its report stays open');
select tests.eq((select r.status from question_reports r join questions q on q.id = r.question_id where q.kind = 'extra'),
  'open', 'and approving the worksheet leaves Extra practice reports alone');
select tests.eq(pg_temp.kim_choice(), 'TY5-A001 Q1, TY5-A001 Q2 of 2', 'The fixed Q1 is back in packs');
insert into qr select 'w3', new_worksheet_version('60000000-0000-0000-0000-000000000001');
select save_worksheet_draft((select v from qr where k = 'w3'), (
  select jsonb_agg(jsonb_build_object('question_id', qv.question_id, 'label', x.label, 'text', qv.text, 'answer_type', qv.answer_type,
                                      'answer', qv.answer, 'skill', qv.skill, 'difficulty', qv.difficulty) order by x.position)
  from worksheet_version_questions x join question_versions qv on qv.id = x.question_version_id
  where x.worksheet_version_id = (select v from qr where k = 'w2') and x.label <> '3'));
select approve_worksheet_version((select v from qr where k = 'w3'), 'drv-1');
select tests.eq((select status || '|' || resolve_note from question_reports
                 where question_id = (select v from qr where k = 'q3') and resolve_note like 'Removed%'),
  'fixed|Removed in version 3', 'Removing a question closes its report as fixed');

-- Deleting the pack keeps the reports (they are about the question) but takes them off the student's page.
select delete_revision_pack((select v from qr where k = 'pack'));
select tests.eq((select count(*) from question_reports where reporter = 'student' and pack_id is null), 1::bigint,
  'Deleting a pack keeps the student''s report');
select tests.as('family');
select switch_student('30000000-0000-0000-0000-000000000001');
select tests.eq(my_question_reports(), '[]'::jsonb, 'but it is no longer listed for the student');

select tests.as(null);
select tests.throws($$select my_question_reports()$$, 'permission denied', 'Signed-out visitors cannot call it');
select tests.throws($$select report_question(gen_random_uuid(), 'unclear')$$, 'permission denied', 'or report a question');
