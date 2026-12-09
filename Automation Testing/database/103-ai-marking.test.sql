-- AI first-pass marking (guide AI-12): AI runs, what the teacher approves, and what students see.
-- From fixtures.sql: Sam and Kim are in TB-1 (Maths Y5, Tom = teacher1) with homework H1 "Fractions sheet" (70..01,
-- out of 10); "family" is one login for both; Lee is in TB-2 (Tia = teacher2) with H2 (70..02) and a hand-in photo.
-- Lesson L1 "Place value" (Maths Y5) has Hw-1 60..01 (code TY5-A001, PDF drv-1).

-- An approved answer key for TY5-A001 (3 questions, 1 + 2 + 1 marks), and H1 sent from the Lesson library as that code.
select tests.as('admin');
create temp table am (k text primary key, v uuid);
grant all on am to public;
insert into am select 'w1', new_worksheet_version('60000000-0000-0000-0000-000000000001');
select save_worksheet_draft((select v from am where k = 'w1'),
  '[{"label": "1", "text": "What is the 4 worth in 472,586?", "answer_type": "number", "answer": {"value": "400,000"}, "accepted_forms": ["400000"], "skill": "value of a digit", "difficulty": 1},
    {"label": "2a", "text": "Round 3,456 to the nearest 100.", "answer_type": "number", "answer": {"value": "3,500"}, "marks": 2, "skill": "rounding", "difficulty": 2},
    {"label": "2b", "text": "Write 3 tenths as a decimal.", "answer_type": "number", "answer": {"value": "0.3"}, "skill": "decimals", "difficulty": 1}]');
select approve_worksheet_version((select v from am where k = 'w1'), 'drv-1');
select tests.as_owner();
update homework_sheets set lesson_homework_id = '60000000-0000-0000-0000-000000000001'
where id = '70000000-0000-0000-0000-000000000001';

create function pg_temp.start(p_auto boolean default false, p_student uuid default '30000000-0000-0000-0000-000000000001')
returns jsonb language sql as $$
  select ai_check_start('70000000-0000-0000-0000-000000000001', p_student, 'mark-handin-v1', 'gemini-test', null, p_auto)
$$;
create function pg_temp.runs() returns text language sql as $$
  select string_agg(run_no || ':' || status, ' ' order by run_no) from homework_ai_checks
  where sheet_id = '70000000-0000-0000-0000-000000000001' and student_id = '30000000-0000-0000-0000-000000000001'
$$;
grant execute on function pg_temp.start(boolean, uuid), pg_temp.runs() to public;

-- 1. Starting a run (the server's full-rights key only) ------------------------------------------------------------
select tests.eq(pg_temp.start() ->> 'status', 'no_files', 'No run before the student has submitted anything');
insert into file_links (id, owner_type, owner_id, student_id, provider, external_id, label, created_at) values
  ('80000000-0000-0000-0000-000000000011', 'homework_submission', '70000000-0000-0000-0000-000000000001',
   '30000000-0000-0000-0000-000000000001', 'google_drive', 'sam-page-1', '2026-12-09 17.00 Sam One fractions (1).pdf', now() - interval '2 minutes'),
  ('80000000-0000-0000-0000-000000000012', 'homework_submission', '70000000-0000-0000-0000-000000000001',
   '30000000-0000-0000-0000-000000000001', 'google_drive', 'sam-page-2', '2026-12-09 17.00 Sam One fractions (2).pdf', now() - interval '1 minute');

select tests.as('admin');
select tests.throws($$select pg_temp.start()$$, 'permission denied for function ai_check_start', 'Even an admin''s own login can''t start a run directly');
select tests.throws($$select ai_check_finish(gen_random_uuid(), '{}')$$, 'permission denied for function ai_check_finish', 'or finish one');
select tests.as_owner();

insert into am select 'r1', (pg_temp.start() ->> 'check_id')::uuid;
select tests.eq(pg_temp.runs(), '1:running', 'A run starts');
select tests.eq((select jsonb_build_object('n', run_no, 'files', file_ids, 'lease', locked_until > now() + interval '3 minutes')
                 from homework_ai_checks where id = (select v from am where k = 'r1')),
  '{"n": 1, "files": ["80000000-0000-0000-0000-000000000011", "80000000-0000-0000-0000-000000000012"], "lease": true}'::jsonb,
  'It records both files, oldest first, and holds a 4-minute lease');
create temp table started as select pg_temp.start() as j;  -- a second press while it is running
select tests.eq((select j ->> 'status' from started), 'busy', 'A second start while it runs does not call the AI again');
select tests.eq((select j ->> 'check_id' from started)::uuid, (select v from am where k = 'r1'), 'and points at the running one');
select tests.eq(pg_temp.start(true) ->> 'status', 'busy', 'The same for a start after a hand-in');

-- What the AI is given: the answer key in order, the homework's details and the Drive ids. No names.
create temp table r1 as
  select ai_check_start('70000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000002',
                        'mark-handin-v1', 'gemini-test') as j;  -- Kim has no files
select tests.eq((select j ->> 'status' from r1), 'no_files', 'Kim, who has submitted nothing, gets no run');
update homework_ai_checks set status = 'failed', finished_at = now(), locked_until = null where id = (select v from am where k = 'r1');
create temp table s2 as select pg_temp.start() as j;
insert into am select 'r2', (j ->> 'check_id')::uuid from s2;
select tests.eq((select jsonb_path_query_array(j, '$.questions[*].label') from s2), '["1", "2a", "2b"]'::jsonb, 'The answer key comes in printed order');
select tests.eq((select (j -> 'questions' -> 1) - 'question_version_id' from s2),
  '{"position": 2, "label": "2a", "text": "Round 3,456 to the nearest 100.", "answer_type": "number", "answer": {"value": "3,500"},
    "accepted_forms": [], "marks": 2, "marking_notes": null, "skill": "rounding"}'::jsonb, 'with each question''s answer, marks and skill');
select tests.eq((select j - 'check_id' - 'questions' from s2),
  '{"status": "started", "run_no": 2, "homework_code": "TY5-A001", "subject": "Maths", "year_group": 5, "max_mark": 10,
    "files": [{"id": "80000000-0000-0000-0000-000000000011", "drive_id": "sam-page-1"},
              {"id": "80000000-0000-0000-0000-000000000012", "drive_id": "sam-page-2"}]}'::jsonb,
  'and the homework code, subject, year, mark out of and Drive ids, but no name, file name or date of birth');

-- 2. Finishing ---------------------------------------------------------------------------------------------------------
create temp table result as select
  '{"lines": [{"position": 1, "label": "1", "verdict": "correct", "marks": 1, "max_marks": 1, "comment": "", "skill": "value of a digit", "question_version_id": null},
              {"position": 2, "label": "2a", "verdict": "partly", "marks": 1, "max_marks": 2, "comment": "Look at the tens digit.", "skill": "rounding", "question_version_id": null},
              {"position": 3, "label": "2b", "verdict": "unsure", "marks": null, "max_marks": 1, "comment": "", "skill": "decimals", "question_version_id": null}],
    "total": 2, "out_of": 4}'::jsonb as j;
select tests.eq(ai_check_finish((select v from am where k = 'r2'), jsonb_build_object('status', 'done', 'result', (select j from result),
  'raw', '{"questions": []}'::jsonb, 'suggested_mark', 5, 'model', 'gemini-3.8-flash', 'input_tokens', 2100, 'output_tokens', 800, 'seconds', 21.4)),
  'done', 'A run that is still the current one finishes as done');
select tests.eq((select status || ' ' || suggested_mark || ' ' || model || ' ' || input_tokens || ' ' || (locked_until is null)
                 from homework_ai_checks where id = (select v from am where k = 'r2')),
  'done 5.00 gemini-3.8-flash 2100 true', 'with its suggested mark, the model that answered and the tokens');
select tests.eq(pg_temp.start(true) ->> 'status', 'exists', 'After a hand-in, the same files are not checked twice');

-- A new hand-in (more pages) starts a new run; the earlier result is no longer shown.
insert into file_links (id, owner_type, owner_id, student_id, provider, external_id, label) values
  ('80000000-0000-0000-0000-000000000013', 'homework_submission', '70000000-0000-0000-0000-000000000001',
   '30000000-0000-0000-0000-000000000001', 'google_drive', 'sam-page-3', 'more.pdf');
insert into am select 'r3', (pg_temp.start(true) ->> 'check_id')::uuid;
select tests.eq(pg_temp.runs(), '1:failed 2:superseded 3:running', 'New files after a hand-in: a new run, and the earlier result is superseded');

-- A run that stopped (lease over) is recorded as an unclear outcome when the next one starts.
update homework_ai_checks set locked_until = now() - interval '1 minute' where id = (select v from am where k = 'r3');
insert into am select 'r4', (pg_temp.start() ->> 'check_id')::uuid;
select tests.eq(pg_temp.runs(), '1:failed 2:superseded 3:failed 4:running', 'A run past its lease is closed as failed when Run AI check is pressed again');
select tests.eq((select error from homework_ai_checks where id = (select v from am where k = 'r3')),
  'Stopped before finishing (unclear outcome: the AI may have been asked).', 'and says the outcome is unclear');
select tests.eq(ai_check_finish((select v from am where k = 'r3'), jsonb_build_object('status', 'done', 'result', (select j from result))),
  'failed', 'If the stopped run answers after all, it stays failed (never shown)');
select tests.ok((select result is not null from homework_ai_checks where id = (select v from am where k = 'r3')), 'but its answer is kept for the audit');
select tests.eq(ai_check_finish((select v from am where k = 'r4'), '{"status": "failed", "error": "The AI is busy."}'),
  'failed', 'A run can fail');
select tests.eq((select error || ' ' || (finished_at is not null) from homework_ai_checks where id = (select v from am where k = 'r4')),
  'The AI is busy. true', 'with its error');
select tests.throws($$select ai_check_finish(gen_random_uuid(), '{"status": "done"}')$$, 'AI check not found', 'Finishing an unknown run is refused');

-- When there is no answer key.
select tests.eq(ai_check_start('70000000-0000-0000-0000-000000000002', '30000000-0000-0000-0000-000000000003', 'mark-handin-v1', 'm') ->> 'status',
  'no_key', 'Homework that is not from the Lesson library has no answer key');
update lesson_homework set drive_file_id = 'drv-1-new' where id = '60000000-0000-0000-0000-000000000001';
select tests.eq(pg_temp.start() ->> 'status', 'no_key', 'Nor does a worksheet whose PDF changed after approval');
update lesson_homework set drive_file_id = 'drv-1' where id = '60000000-0000-0000-0000-000000000001';
select tests.eq(ai_check_start(gen_random_uuid(), '30000000-0000-0000-0000-000000000001', 'v', 'm') ->> 'status', 'not_found', 'Unknown homework');
select tests.eq(ai_check_start('70000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000003', 'v', 'm') ->> 'status',
  'not_found', 'A student the homework was not given to');

-- At most 10 runs per student and homework.
insert into homework_ai_checks (sheet_id, student_id, run_no, file_ids, status, prompt_version, finished_at)
select '70000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001', n, '{}', 'failed', 'old', now()
from generate_series(5, 10) n;
select tests.eq(pg_temp.start() ->> 'status', 'limit', 'The 11th run is refused');
delete from homework_ai_checks where run_no between 5 and 10;
update homework_ai_checks set status = 'done' where id = (select v from am where k = 'r2');

-- 3. Who can read the runs -------------------------------------------------------------------------------------------
select tests.as('teacher1');
select tests.eq((select count(*) from homework_ai_checks)::int, 4, 'Sam''s teacher reads his runs');
select tests.as('teacher2');
select tests.eq((select count(*) from homework_ai_checks)::int, 0, 'Another class''s teacher does not');
select tests.as('office');
select tests.eq((select count(*) from homework_ai_checks)::int, 4, 'Office staff do');
select tests.as('family');
select tests.eq((select count(*) from homework_ai_checks)::int, 0, 'The family login never reads an AI run');
select tests.as('nobody');
select tests.eq((select count(*) from homework_ai_checks)::int, 0, 'Nor does anyone else');
select tests.throws($$insert into homework_ai_checks (sheet_id, student_id, run_no, file_ids, prompt_version) values
  ('70000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001', 50, '{}', 'x')$$,
  'permission denied for table homework_ai_checks', 'Nobody signed in can write a run directly');

-- 4. Saving what the teacher approved -----------------------------------------------------------------------------
create function pg_temp.save(p_lines jsonb, p_check text default 'r2', p_student uuid default '30000000-0000-0000-0000-000000000001')
returns integer language sql as $$
  select save_question_results('70000000-0000-0000-0000-000000000001', p_student, (select v from am where k = p_check), p_lines)
$$;
grant execute on function pg_temp.save(jsonb, text, uuid) to public;

select tests.as('teacher1');
select tests.throws($$select pg_temp.save('[{"position": 3, "verdict": "unsure", "shown": true}]')$$,
  'Decide question 2b (the AI was unsure) or hide it', 'A ? line can''t go to the student undecided');
select tests.throws($$select pg_temp.save('[{"position": 2, "verdict": "partly", "marks": 3}]')$$,
  'Question 2a is out of 2', 'Marks can''t be more than the question is worth');
select tests.throws($$select pg_temp.save('[{"position": 9, "verdict": "correct"}]')$$,
  'Question 9 is not in this AI check', 'Only the run''s own questions');
select tests.throws($$select pg_temp.save('[{"position": 1, "verdict": "great"}]')$$,
  'Choose ✓, ✗, part marks or not answered for question 1', 'Only the known verdicts');
select tests.throws($$select pg_temp.save('[{"position": 1, "verdict": "correct"}, {"position": 1, "verdict": "correct"}]')$$,
  'Question 1 is in the list twice', 'Each question once');
select tests.throws($$select pg_temp.save('[{"position": 1, "verdict": "correct"}]', 'r4')$$,
  'AI check not found', 'A run that failed has nothing to approve');
select tests.throws($$select pg_temp.save('[{"position": 1, "verdict": "correct"}]', 'r2', '30000000-0000-0000-0000-000000000002')$$,
  'AI check not found', 'Sam''s run can''t be saved as Kim''s');

select tests.eq(pg_temp.save('[{"position": 1, "verdict": "correct", "marks": 1, "comment": ""},
                               {"position": 2, "verdict": "partly", "marks": 1, "comment": "  Look at the   tens digit again. "},
                               {"position": 3, "verdict": "unsure", "marks": null, "shown": false}]'),
  2, 'Sam''s teacher saves two lines for him and hides the ? one');
select tests.eq((select string_agg(label || ' ' || verdict || ' ' || coalesce(marks::text, '-') || '/' || max_marks || ' ' || source || ' ' || shown
                                   || ' ' || coalesce(skill, '-') || ' [' || comment || ']', '; ' order by position)
                 from homework_question_results),
  '1 correct 1.0/1 ai true value of a digit []; 2a partly 1.0/2 ai_edited true rounding [Look at the tens digit again.]; 2b unsure -/1 ai false decimals []',
  'Lines unchanged from the AI say "ai", a changed comment says "ai_edited"; label, skill and marks out of come from the run');
select tests.eq((select count(*) from homework_question_results where released_at is null)::int, 3, 'Nothing is released before the sheet is sent');

select tests.as('teacher2');
select tests.throws($$select pg_temp.save('[]')$$, 'Not allowed', 'Another class''s teacher can''t save lines for Sam');
select tests.as('family');
select tests.throws($$select pg_temp.save('[]')$$, 'Not allowed', 'Nor can a family login');
select tests.eq((select count(*) from homework_question_results)::int, 0, 'and it can''t read the saved lines directly');

-- 5. What the student sees ------------------------------------------------------------------------------------------
select switch_student('30000000-0000-0000-0000-000000000001');
select tests.eq(my_homework_feedback(), '[]'::jsonb, 'Sam sees nothing before the marked sheet is sent');
select tests.as_owner();
update homework_results set status = 'marked', mark = 7, marked_on = current_date
where sheet_id = '70000000-0000-0000-0000-000000000001' and student_id = '30000000-0000-0000-0000-000000000001';
select tests.as('family');
select tests.eq(my_homework_feedback(), '[]'::jsonb, 'nor once a mark is typed, until a corrected sheet is sent');
select tests.as_owner();
insert into file_links (owner_type, owner_id, student_id, provider, external_id, label) values
  ('homework_correction', '70000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001', 'google_drive', 'sam-marked', 'corrected.pdf');
select tests.eq((select count(*) from homework_question_results where released_at is not null)::int, 3, 'Sending the corrected sheet releases the lines');
select tests.as('family');
select tests.eq(my_homework_feedback(),
  '[{"sheet_id": "70000000-0000-0000-0000-000000000001",
     "lines": [{"label": "1", "verdict": "correct", "marks": 1.0, "max_marks": 1, "comment": ""},
               {"label": "2a", "verdict": "partly", "marks": 1.0, "max_marks": 2, "comment": "Look at the tens digit again."}],
     "practise": ["rounding"]}]'::jsonb,
  'Sam sees the shown lines only, and what to practise (the skill he got part right)');
select switch_student('30000000-0000-0000-0000-000000000002');
select tests.eq(my_homework_feedback(), '[]'::jsonb, 'Kim (same family login) sees nothing of Sam''s');
select tests.as('lee');
select tests.eq(my_homework_feedback(), '[]'::jsonb, 'Nor does another student');
select tests.as(null);
select tests.throws($$select my_homework_feedback()$$, 'permission denied for function my_homework_feedback', 'Nor a phone that is not signed in');

-- Changing the lines after sending: the new ones are shown at the next send, and an empty list removes them.
select tests.as('teacher1');
select tests.eq(pg_temp.save('[{"position": 1, "verdict": "correct", "marks": 1}]'), 1, 'The teacher saves new lines');
select tests.as('family');
select switch_student('30000000-0000-0000-0000-000000000001');
select tests.eq(my_homework_feedback(), '[]'::jsonb, 'They wait for the next send');
select tests.as_owner();
insert into file_links (owner_type, owner_id, student_id, provider, external_id, label) values
  ('homework_correction', '70000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001', 'google_drive', 'sam-marked-2', 'corrected 2.pdf');
select tests.as('family');
select tests.eq(jsonb_array_length(my_homework_feedback() -> 0 -> 'lines'), 1, 'and are shown once it is sent');
select tests.as('admin');
select tests.eq(pg_temp.save('[]'), 0, 'An empty list removes the lines');
select tests.eq((select count(*) from homework_question_results)::int, 0, 'so none are left');

-- A homework file for another homework or a hand-in releases nothing.
select pg_temp.save('[{"position": 1, "verdict": "correct", "marks": 1}]');
select tests.as_owner();
insert into file_links (owner_type, owner_id, student_id, provider, external_id, label) values
  ('homework_submission', '70000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001', 'google_drive', 'sam-page-4', 'late.pdf'),
  ('homework_correction', '70000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000002', 'google_drive', 'kim-marked', 'kim.pdf');
select tests.eq((select count(*) from homework_question_results where released_at is null)::int, 1,
  'A new hand-in, or Kim''s corrected sheet, does not release Sam''s lines');

-- 6. Deleting the homework removes its runs and lines.
delete from homework_sheets where id = '70000000-0000-0000-0000-000000000001';
select tests.eq((select count(*) from homework_ai_checks)::int + (select count(*) from homework_question_results)::int, 0,
  'Deleting the homework removes its AI runs and lines');
