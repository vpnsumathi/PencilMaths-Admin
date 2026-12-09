-- Question bank (AI plan stage 1): worksheet versions, approval rules, who sees what, and keyword search.
-- Lesson library from fixtures.sql: L1 Maths Y5 "Place value" has Hw-1 (60..01, PDF drv-1), Hw-2 (60..02, PDF drv-2)
-- and Hw-3 (60..03, no PDF yet). L2 Maths Y6 has Hw-1 (60..04). Tom (teacher1) and Tia (teacher2) both teach
-- Maths Y5, so both may review L1's worksheets; nobody teaches Y6.

create temp table qb (k text primary key, v uuid);
grant all on qb to public;

-- A draft, made by an admin.
select tests.as('admin');
insert into qb select 'v1', new_worksheet_version('60000000-0000-0000-0000-000000000001', 'First version');
select tests.eq((select version_no from worksheet_versions where id = (select v from qb where k = 'v1')), 1,
  'An admin can start the first version of a worksheet');
select tests.eq(new_worksheet_version('60000000-0000-0000-0000-000000000001'), (select v from qb where k = 'v1'),
  'Starting a version while a draft is open returns that same draft');
select tests.eq((save_worksheet_draft((select v from qb where k = 'v1'), $$[
  {"label": "1", "text": "Write 3/4 as a decimal.", "answer_type": "fraction", "answer": {"value": "0.75"},
   "accepted_forms": ["0.75", " .75 "], "skill": "  Fractions to Decimals ", "difficulty": 1},
  {"label": "2a", "text": "Round 3,456 to the nearest hundred.", "answer_type": "number", "answer": {"value": "3500"},
   "skill": "rounding", "difficulty": 2, "marks": 2},
  {"label": "2b", "text": "Explain why 0.5 and 1/2 are equal.", "answer_type": "working",
   "marking_notes": "1 mark for dividing 1 by 2, 1 mark for the conclusion.", "skill": "fractions to decimals", "marks": 2}
]$$))->>'total_marks', '5', 'Saving a draft keeps all its questions and adds up the marks');
select tests.eq((select string_agg(distinct skill, ',') from question_versions), 'fractions to decimals,rounding',
  'Skills are saved in lower case without extra spaces, so the same skill is spelt one way');
select tests.eq((select accepted_forms from question_versions where text like 'Write 3/4%'), array['0.75', '.75'],
  'Accepted answers are saved without extra spaces');
select tests.eq((select count(*) from search_questions_keyword('decimal')), 0::bigint,
  'Questions in a draft are not found by search');

-- Checks on what can be saved.
select tests.throws($$select save_worksheet_draft((select v from qb where k = 'v1'),
  '[{"label": "1", "text": "Show that x = 2.", "answer_type": "working"}]')$$, 'check constraint',
  'A "show that" question needs a mark scheme');
select tests.throws($$select save_worksheet_draft((select v from qb where k = 'v1'),
  '[{"label": "1", "text": "What is 2 + 2?", "answer_type": "number", "answer": {}}]')$$, 'check constraint',
  'A question needs an answer');
select tests.throws($$select save_worksheet_draft((select v from qb where k = 'v1'),
  '[{"label": "1", "text": "A", "answer_type": "number", "answer": {"value": "1"}},
    {"label": "1", "text": "B", "answer_type": "number", "answer": {"value": "2"}}]')$$, 'same label',
  'Two questions can''t have the same label');
select tests.throws($$select save_worksheet_draft((select v from qb where k = 'v1'),
  '[{"label": "1", "text": "A", "answer_type": "essay", "answer": {"value": "1"}}]')$$, 'check constraint',
  'Only the known answer types are accepted');
select tests.eq((select count(*) from worksheet_version_questions where worksheet_version_id = (select v from qb where k = 'v1')), 3::bigint,
  'A refused save changes nothing (the draft still has its 3 questions)');

-- Nobody writes to the tables directly.
select tests.throws($$insert into questions (lesson_homework_id) values ('60000000-0000-0000-0000-000000000001')$$,
  'permission denied', 'Even an admin can''t add questions directly (only through the save function)');
select tests.throws($$update worksheet_versions set status = 'approved'$$, 'permission denied',
  'Even an admin can''t approve by changing the table directly');

-- Who may approve.
select tests.as('office');
select tests.eq((select count(*) from worksheet_versions), 1::bigint, 'Operations staff can see worksheet versions');
select tests.throws($$select approve_worksheet_version((select v from qb where k = 'v1'), 'drv-1')$$, 'Not allowed',
  'Operations staff can''t approve');
select tests.throws($$select new_worksheet_version('60000000-0000-0000-0000-000000000002')$$, 'Not allowed',
  'Operations staff can''t start a version');

select tests.as('teacher1');
select tests.eq((select count(*) from question_versions), 3::bigint, 'A teacher sees questions for the subject and year they teach');
select tests.throws($$select new_worksheet_version('60000000-0000-0000-0000-000000000004')$$, 'Not allowed',
  'A teacher can''t start a version for a year group they don''t teach');
select tests.eq((select count(*) from worksheet_status where year_group = 6), 0::bigint,
  'A teacher doesn''t see worksheets for a year group they don''t teach');
select tests.throws($$select approve_worksheet_version((select v from qb where k = 'v1'), 'old-pdf')$$, 'PDF has changed',
  'Approval is refused if the reviewer was looking at a different PDF');
select tests.lives($$select approve_worksheet_version((select v from qb where k = 'v1'), 'drv-1', 'Checked against the sheet')$$,
  'A teacher of that subject and year group can approve');
select tests.eq((select status || '|' || drive_file_id || '|' || homework_code from worksheet_versions where id = (select v from qb where k = 'v1')),
  'approved|drv-1|TY5-A001', 'The approved version records the exact PDF and worksheet code');
select tests.eq((select approved_by from worksheet_versions where id = (select v from qb where k = 'v1')),
  'b0000000-0000-0000-0000-000000000001'::uuid, 'The approval records who approved it');
select tests.throws($$select save_worksheet_draft((select v from qb where k = 'v1'), '[]')$$, 'Only a draft',
  'An approved version can''t be changed');

-- Search.
select tests.eq((select string_agg(label, ',' order by label) from search_questions_keyword('decimals')), '1,2b',
  'Search finds approved questions by word (decimals also finds decimal)');
select tests.eq((select label from search_questions_keyword('decimal') limit 1), '1',
  'Questions with the word in their skill come first');
select tests.eq((select count(*) from search_questions_keyword('place value')), 3::bigint,
  'Search also matches the lesson name');
select tests.eq((select count(*) from search_questions_keyword('decimal -explain')), 1::bigint,
  'Search understands "-word" to leave a word out');
select tests.eq((select count(*) from search_questions_keyword(null, 'maths', 5::smallint, 'rounding')), 1::bigint,
  'An empty search lists by the filters (subject, year, skill)');
select tests.eq((select count(*) from search_questions_keyword('', p_difficulty => 1::smallint)), 1::bigint,
  'Search can filter by difficulty');
select tests.eq((select count(*) from search_questions_keyword('decimal', 'science')), 0::bigint,
  'Search filters by subject');
select tests.eq((select string_agg(skill || '=' || questions, ',' order by skill) from question_skills('maths')),
  'fractions to decimals=2,rounding=1', 'The skills list shows each skill once, with how many questions use it');

select tests.as('teacher2');
select tests.eq((select count(*) from search_questions_keyword('decimal')), 2::bigint,
  'Another teacher of the same subject and year finds the same questions');

-- Version 2: a teacher changes one question and removes another.
insert into qb select 'v2', new_worksheet_version('60000000-0000-0000-0000-000000000001', 'Fix question 2a');
select tests.eq((select count(*) from worksheet_version_questions where worksheet_version_id = (select v from qb where k = 'v2')), 3::bigint,
  'A new version starts with the questions of the previous version');
select save_worksheet_draft((select v from qb where k = 'v2'), (
  select jsonb_agg(jsonb_build_object('question_id', qv.question_id, 'label', l.label, 'text',
           case when l.label = '2a' then 'Round 3,456 to the nearest ten.' else qv.text end,
           'answer_type', qv.answer_type, 'answer', case when l.label = '2a' then '{"value": "3460"}'::jsonb else qv.answer end,
           'accepted_forms', to_jsonb(qv.accepted_forms), 'marks', qv.marks, 'marking_notes', qv.marking_notes,
           'skill', qv.skill, 'difficulty', qv.difficulty) order by l.position)
  from worksheet_version_questions l join question_versions qv on qv.id = l.question_version_id
  where l.worksheet_version_id = (select v from qb where k = 'v2') and l.label <> '2b'));
select tests.eq((select string_agg(l.label || ':v' || qv.version_no, ',' order by l.position)
                 from worksheet_version_questions l join question_versions qv on qv.id = l.question_version_id
                 where l.worksheet_version_id = (select v from qb where k = 'v2')), '1:v1,2a:v2',
  'An unchanged question keeps its version; a changed one gets a new version');
select tests.eq((select count(*) from worksheet_version_questions l join question_versions qv on qv.id = l.question_version_id
                 where l.worksheet_version_id = (select v from qb where k = 'v1') and qv.version_no = 1), 3::bigint,
  'The approved version 1 is untouched (still 3 original questions)');
select tests.eq((select count(*) from questions), 3::bigint,
  'A question removed in the draft keeps its id, because version 1 still uses it');
select save_worksheet_draft((select v from qb where k = 'v2'), (
  select jsonb_agg(jsonb_build_object('question_id', qv.question_id, 'label', l.label,
           'text', case when l.label = '2a' then 'Round 3,456 to the nearest 10.' else qv.text end,
           'answer_type', qv.answer_type, 'answer', qv.answer, 'accepted_forms', to_jsonb(qv.accepted_forms),
           'marks', qv.marks, 'skill', qv.skill, 'difficulty', qv.difficulty) order by l.position)
  from worksheet_version_questions l join question_versions qv on qv.id = l.question_version_id
  where l.worksheet_version_id = (select v from qb where k = 'v2')));
select tests.eq((select max(version_no) from question_versions where text like 'Round%'), 2,
  'Saving a draft again doesn''t pile up versions (the draft''s own new version is updated)');
select tests.lives($$select approve_worksheet_version((select v from qb where k = 'v2'), 'drv-1')$$, 'Version 2 can be approved');
select tests.eq((select string_agg(version_no || ':' || status, ',' order by version_no) from worksheet_versions),
  '1:retired,2:approved', 'Approving version 2 retires version 1 (only one approved version at a time)');
select tests.eq((select string_agg(label, ',') from search_questions_keyword('round')), '2a',
  'Search uses only the current approved version');
select tests.eq((select string_agg(action || ':' || version_no, ',' order by id) from worksheet_events),
  'created:1,saved:1,approved:1,created:2,saved:2,saved:2,retired:1,approved:2', 'Every step is in the log');

-- Frozen means frozen, even in the SQL editor.
select tests.as_owner();
select tests.throws($$update question_versions set text = 'Changed' where version_no = 1 and text like 'Write%'$$,
  'can''t change', 'A question used by an approved or retired version can''t be edited, even directly');
select tests.throws($$insert into worksheet_version_questions values ((select v from qb where k = 'v2'),
  (select id from question_versions where text like 'Explain%'), 9, '9')$$, 'can''t change',
  'Questions can''t be added to an approved version, even directly');
select tests.throws($$update worksheet_versions set status = 'approved' where version_no = 1$$, 'can''t change',
  'A retired version can''t be brought back, even directly');

-- If the PDF is replaced, the approved version is flagged and search stops using it.
update lesson_homework set drive_file_id = 'drv-1-new' where id = '60000000-0000-0000-0000-000000000001';
select tests.as('teacher1');
select tests.eq((select pdf_changed from worksheet_status where lesson_homework_id = '60000000-0000-0000-0000-000000000001'), true,
  'A worksheet whose PDF was replaced after approval shows "PDF changed"');
select tests.eq((select count(*) from search_questions_keyword('round')), 0::bigint,
  'Search ignores questions approved for an older PDF');

-- Discarding a draft.
insert into qb select 'd', new_worksheet_version('60000000-0000-0000-0000-000000000002');
select save_worksheet_draft((select v from qb where k = 'd'),
  '[{"label": "1", "text": "What is 7 x 8?", "answer_type": "number", "answer": {"value": "56"}}]');
select tests.throws($$select approve_worksheet_version((select v from qb where k = 'd'), 'drv-2', null)
                     from (select save_worksheet_draft((select v from qb where k = 'd'), '[]')) s$$, 'at least one question',
  'A version with no questions can''t be approved');
select tests.lives($$select discard_worksheet_draft((select v from qb where k = 'd'))$$, 'A teacher can discard a draft');
select tests.eq((select count(*) from questions where lesson_homework_id = '60000000-0000-0000-0000-000000000002'), 0::bigint,
  'Discarding a draft removes its new questions');
select tests.eq((select worksheet_version_id is null from worksheet_events where action = 'discarded'), true,
  'The log keeps a line for the discarded draft');
select tests.throws($$select save_worksheet_draft((select v from qb where k = 'v2'),
  ('[{"question_id": "' || (select id from questions limit 1) || '", "label": "1", "text": "x", "answer_type": "number", "answer": {"value": "1"}}]')::jsonb)$$,
  'Only a draft', 'An approved version can''t be saved over');
insert into qb select 'h3', new_worksheet_version('60000000-0000-0000-0000-000000000003');
select tests.throws($$select save_worksheet_draft((select v from qb where k = 'h3'),
  ('[{"question_id": "' || (select id from questions limit 1) || '", "label": "1", "text": "x", "answer_type": "number", "answer": {"value": "1"}}]')::jsonb)$$,
  'different worksheet', 'A question can''t be moved to another worksheet');
select save_worksheet_draft((select v from qb where k = 'h3'), '[{"label": "1", "text": "x", "answer_type": "number", "answer": {"value": "1"}}]');
select tests.throws($$select approve_worksheet_version((select v from qb where k = 'h3'), null)$$, 'Upload the worksheet PDF',
  'Questions can''t be approved before the worksheet has a PDF');

-- Students, families and others.
select tests.as('family');
select tests.eq((select count(*) from question_versions) + (select count(*) from worksheet_versions) + (select count(*) from worksheet_status), 0::bigint,
  'A family login sees no questions, answers or worksheet versions');
select tests.eq((select count(*) from search_questions_keyword('')), 0::bigint, 'A family login finds nothing by search');
select tests.throws($$select new_worksheet_version('60000000-0000-0000-0000-000000000001')$$, 'Not allowed',
  'A family login can''t start a version');
select tests.as('lee');
select tests.eq((select count(*) from question_versions), 0::bigint, 'A student sees no questions or answers');
select tests.as('teacher_left');
select tests.throws($$select new_worksheet_version('60000000-0000-0000-0000-000000000001')$$, 'Not allowed',
  'A teacher who has left can''t start a version');
select tests.eq((select count(*) from question_versions), 0::bigint, 'A teacher who has left sees no questions');
select tests.as(null);
select tests.throws($$select search_questions_keyword('round')$$, 'permission denied', 'Search needs a login');

-- Deleting a lesson (as the GCSE change did) still works and removes its questions.
select tests.as_owner();
select tests.lives($$delete from lessons where id = '50000000-0000-0000-0000-000000000001'$$,
  'A Lesson library lesson with approved questions can still be deleted');
select tests.eq((select count(*) from question_versions), 0::bigint, 'Deleting the lesson removes its questions too');
