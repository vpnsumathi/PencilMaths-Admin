-- Build with AI: extra practice questions for a worksheet (guide AI-09).
-- From fixtures.sql: Lesson library L1 "Place value" (Maths Y5) has Hw-1 60..01 (PDF drv-1). Tom (teacher1) teaches
-- Maths Y5; Sam is in his batch TB-1.

select tests.as('admin');
create temp table ex (k text primary key, v uuid);
grant all on ex to public;

-- The worksheet's own questions, approved as before.
insert into ex select 'w1', new_worksheet_version('60000000-0000-0000-0000-000000000001');
select save_worksheet_draft((select v from ex where k = 'w1'),
  '[{"label": "1", "text": "What is the 4 worth in 472,586?", "answer_type": "number", "answer": {"value": "400000"}, "skill": "value of a digit", "difficulty": 1},
    {"label": "2", "text": "Partition 3,405.", "answer_type": "short_text", "answer": {"value": "3000 + 400 + 5"}, "skill": "partitioning numbers", "difficulty": 1}]');
select approve_worksheet_version((select v from ex where k = 'w1'), 'drv-1');

-- An extra practice set next to it.
select tests.throws($$select new_worksheet_version('60000000-0000-0000-0000-000000000001', null, 'other')$$, 'Unknown question set',
  'Only the worksheet and extra practice sets exist');
insert into ex select 'e1', new_worksheet_version('60000000-0000-0000-0000-000000000001', 'Build with AI', 'extra');
select tests.eq((select kind || ' ' || version_no || ' ' || status from worksheet_versions where id = (select v from ex where k = 'e1')),
  'extra 1 draft', 'Extra practice gets its own draft, numbered on its own');
insert into ex select 'w2', new_worksheet_version('60000000-0000-0000-0000-000000000001');
select tests.ok((select v from ex where k = 'w2') <> (select v from ex where k = 'e1'),
  'The worksheet can have its own draft at the same time');
select tests.lives($$select discard_worksheet_draft((select v from ex where k = 'w2'))$$, 'which can be discarded on its own');
select tests.eq(new_worksheet_version('60000000-0000-0000-0000-000000000001', null, 'extra'), (select v from ex where k = 'e1'),
  'Asking again returns the same extra draft');
select tests.eq((select count(*) from worksheet_version_questions where worksheet_version_id = (select v from ex where k = 'e1')), 0::bigint,
  'A first extra draft starts empty (it does not copy the worksheet''s questions)');

select tests.lives($$select save_worksheet_draft((select v from ex where k = 'e1'),
  '[{"label": "1", "text": "What is the 7 worth in 375,120?", "answer_type": "number", "answer": {"value": "70000"}, "skill": "value of a digit", "difficulty": 1},
    {"label": "2", "text": "Round 3,450 to the nearest 100.", "answer_type": "number", "answer": {"value": "3,500"}, "skill": "rounding", "extra_skills": ["value of a digit"], "difficulty": 2}]')$$,
  'Extra questions are saved like any draft');
select tests.eq((select string_agg(distinct q.kind, ',') from worksheet_version_questions x join question_versions qv on qv.id = x.question_version_id
                 join questions q on q.id = qv.question_id where x.worksheet_version_id = (select v from ex where k = 'e1')),
  'extra', 'and belong to the extra set');
select tests.throws($$select save_worksheet_draft((select v from ex where k = 'e1'), (
  select jsonb_agg(jsonb_build_object('question_id', qv.question_id, 'label', x.label, 'text', qv.text, 'answer_type', qv.answer_type,
                                      'answer', qv.answer, 'skill', qv.skill))
  from worksheet_version_questions x join question_versions qv on qv.id = x.question_version_id
  where x.worksheet_version_id = (select v from ex where k = 'w1')))$$,
  'different worksheet or question set', 'A worksheet question can''t be moved into extra practice');

select tests.lives($$select approve_worksheet_version((select v from ex where k = 'e1'), 'drv-1')$$, 'Extra practice is approved like a worksheet');
select tests.eq((select approved_version_id = (select v from ex where k = 'w1') and approved_questions = 2 and not pdf_changed
                        and extra_approved_version_id = (select v from ex where k = 'e1') and extra_approved_questions = 2
                        and extra_draft_version_id is null
                 from worksheet_status where lesson_homework_id = '60000000-0000-0000-0000-000000000001'), true,
  'Worksheet status shows both sets; approving extra practice leaves the worksheet''s approved version alone');
select tests.throws($$select approve_worksheet_version((select v from ex where k = 'e1'), 'drv-1')$$, 'already approved',
  'An approved extra version can''t be approved twice');

insert into ex select 'e2', new_worksheet_version('60000000-0000-0000-0000-000000000001', null, 'extra');
select tests.eq((select version_no || ' ' || (select count(*) from worksheet_version_questions where worksheet_version_id = w.id)
                 from worksheet_versions w where w.id = (select v from ex where k = 'e2')),
  '2 2', 'A new extra version starts with the approved extra questions, to add more');
select tests.lives($$select discard_worksheet_draft((select v from ex where k = 'e2'))$$, 'and can be discarded');
select tests.eq((select count(*) from worksheet_version_questions where worksheet_version_id = (select v from ex where k = 'e1')), 2::bigint,
  'Discarding it keeps the approved extra questions');

-- The AI log tells reads and builds apart.
select tests.lives($$select record_worksheet_ai_read(jsonb_build_object('lesson_homework_id', '60000000-0000-0000-0000-000000000001',
  'drive_file_id', 'drv-1', 'model', 'm', 'prompt_version', 'build-similar-v1', 'status', 'ok', 'purpose', 'build'))$$, 'A build is logged');
select tests.lives($$select record_worksheet_ai_read(jsonb_build_object('lesson_homework_id', '60000000-0000-0000-0000-000000000001',
  'drive_file_id', 'drv-1', 'model', 'm', 'prompt_version', 'read-worksheet-v2', 'status', 'ok'))$$, 'A read is logged');
select tests.eq((select string_agg(purpose, ',' order by purpose) from worksheet_ai_reads), 'build,read', 'Each line says which it was');
select tests.throws($$select record_worksheet_ai_read(jsonb_build_object('lesson_homework_id', '60000000-0000-0000-0000-000000000001',
  'drive_file_id', 'drv-1', 'model', 'm', 'prompt_version', 'x', 'status', 'ok', 'purpose', 'mark'))$$, 'violates check constraint',
  'Only read or build');

-- Search and revision packs.
select tests.eq((select string_agg(label, ',' order by label) from search_questions_keyword('worth', 'maths', 5::smallint, null, null, 10)),
  '1,Extra 1', 'Search finds worksheet and extra practice questions, and says which is which');
select tests.as_owner();
insert into homework_sheets (id, batch_id, title, set_on, due_on, max_mark, lesson_homework_id) values
  ('73000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001', 'TY5-A001', current_date - 7, current_date, 10, '60000000-0000-0000-0000-000000000001');
insert into homework_results (sheet_id, student_id, status) values
  ('73000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001', 'pending');
select tests.as('admin');
select tests.eq((select string_agg(source, ', ' order by ord) || ' of ' || min(available)
                 from choose_revision_questions('30000000-0000-0000-0000-000000000001', array['50000000-0000-0000-0000-000000000001']::uuid[])
                 with ordinality t(area_no, lesson_id, lesson_code, lesson_name, available, question_id, question_version_id, source,
                   text, answer_type, answer, accepted_forms, marks, marking_notes, skill, difficulty, ord)),
  'TY5-A001 Extra 1, TY5-A001 Extra 2 of 2',
  'Sam was sent the worksheet, so its own questions are seen, but its extra practice was never printed: a pack can use it');
select tests.eq((select array_to_string(skills, ',') || ' ' || bank_questions from practice_areas('30000000-0000-0000-0000-000000000001')),
  'partitioning numbers,value of a digit 4',
  'Practice areas: the lesson''s skills come from the worksheet only; the bank count includes extra practice');

-- A new PDF for the worksheet: its own questions wait for review, extra practice stays in the bank.
select tests.as_owner();
update lesson_homework set drive_file_id = 'drv-1b' where id = '60000000-0000-0000-0000-000000000001';
select tests.as('admin');
select tests.eq((select pdf_changed from worksheet_status where lesson_homework_id = '60000000-0000-0000-0000-000000000001'), true,
  'The worksheet set shows "PDF changed"');
select tests.eq((select string_agg(label, ',' order by label) from search_questions_keyword('worth', 'maths', 5::smallint, null, null, 10)),
  'Extra 1', 'Search drops the worksheet''s questions until they are checked again, but keeps extra practice');
insert into ex select 'e3', new_worksheet_version('60000000-0000-0000-0000-000000000001', null, 'extra');
select tests.throws($$select approve_worksheet_version((select v from ex where k = 'e3'), 'drv-1')$$, 'PDF has changed',
  'Extra practice made from the old PDF can''t be approved against the new one');

-- Who.
select tests.as('teacher1');
select tests.eq((select extra_approved_questions from worksheet_status where lesson_homework_id = '60000000-0000-0000-0000-000000000001'), 2::bigint,
  'A Year 5 Maths teacher sees the extra practice');
select tests.lives($$select discard_worksheet_draft((select v from ex where k = 'e3'))$$, 'and can work on it');
select tests.as('family');
select tests.throws($$select new_worksheet_version('60000000-0000-0000-0000-000000000001', null, 'extra')$$, 'Not allowed',
  'A family login can''t');
select tests.as(null);
select tests.throws($$select new_worksheet_version('60000000-0000-0000-0000-000000000001', null, 'extra')$$, 'permission denied',
  'Signed-out visitors cannot call it');
