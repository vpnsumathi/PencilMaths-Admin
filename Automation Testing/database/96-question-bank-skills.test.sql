-- Question bank skill list, extra skills and AI read log (AI plan stage 1 step 2, guide AI-03).
-- From fixtures.sql: Lesson library L1 Maths Y5 "Place value" (module Number) with Hw-1 60..01 (PDF drv-1), and
-- L2 Maths Y6 "Algebra basics". Tom (teacher1) and Tia (teacher2) teach Maths Y5; nobody teaches Maths Y6.

-- Before a list exists, any skill text is accepted (as in stage 1 step 1).
select tests.as('admin');
create temp table sk (k text primary key, v uuid);
grant all on sk to public;
insert into sk select 'v1', new_worksheet_version('60000000-0000-0000-0000-000000000001');
select tests.lives($$select save_worksheet_draft((select v from sk where k = 'v1'),
  '[{"label": "1", "text": "Round 349 to the nearest 10.", "answer_type": "number", "answer": {"value": "350"}, "skill": "Rounding"}]')$$,
  'Before a subject and year has a skill list, any skill can be used');

-- Starting the list from the Lesson library.
select tests.eq(start_skill_list('maths', 5::smallint), 1, 'Starting the list adds one skill per lesson name');
select tests.eq((select name || '|' || module from skills where subject_id = 'maths' and year_group = 5), 'place value|Number',
  'Skills are saved in lower case, with the lesson''s module');
select tests.eq(start_skill_list('maths', 5::smallint), 0, 'Starting the list again adds nothing twice');
select tests.ok(add_skill('maths', 5::smallint, '  Rounding   to the NEAREST 10 ', 'Number') is not null, 'An admin can add a skill');
select tests.eq((select count(*) from skills where name = 'rounding to the nearest 10'), 1::bigint,
  'A new skill is tidied: lower case, single spaces');
select tests.throws($$select add_skill('maths', 5::smallint, '   ')$$, 'Type the skill', 'A skill needs a name');

-- Once there is a list, questions must use it.
select tests.throws($$select save_worksheet_draft((select v from sk where k = 'v1'),
  '[{"label": "1", "text": "Round 349 to the nearest 10.", "answer_type": "number", "answer": {"value": "350"}, "skill": "rounding"}]')$$,
  'not on the skill list', 'Once there is a list, a skill that is not on it is refused');
select tests.lives($$select save_worksheet_draft((select v from sk where k = 'v1'),
  '[{"label": "1", "text": "Round 349 to the nearest 10.", "answer_type": "number", "answer": {"value": "350"}, "skill": "Rounding to the nearest 10"}]')$$,
  'A skill from the list is accepted (any capitals)');
select tests.lives($$select save_worksheet_draft((select v from sk where k = 'v1'),
  '[{"label": "1", "text": "Round 349 to the nearest 10.", "answer_type": "number", "answer": {"value": "350"}}]')$$,
  'A question can be left without a skill');
select tests.lives($$select save_worksheet_draft((select v from sk where k = 'v1'),
  '[{"label": "1", "text": "Round 349 to the nearest 10.", "answer_type": "number", "answer": {"value": "350"}, "skill": "rounding to the nearest 10"}]')$$,
  'Saving again with the skill back works');
select tests.eq((select string_agg(name || '=' || questions, ',' order by name) from skill_list('maths', 5::smallint)),
  'place value=0,rounding to the nearest 10=1', 'The skill list shows how many questions use each skill');
select tests.eq((select count(*) from skill_list('maths', 6::smallint)), 0::bigint, 'Another year group has its own (empty) list');

-- Retiring.
select tests.lives($$select approve_worksheet_version((select v from sk where k = 'v1'), 'drv-1')$$, 'The worksheet can be approved');
select tests.lives($$select retire_skill((select id from skills where name = 'rounding to the nearest 10'))$$, 'An admin can retire a skill');
select tests.eq((select count(*) from skill_list('maths', 5::smallint)), 1::bigint, 'A retired skill is no longer offered');
select tests.eq((select count(*) from question_versions where skill = 'rounding to the nearest 10'), 1::bigint,
  'Questions already tagged with a retired skill keep their tag');
insert into sk select 'v2', new_worksheet_version('60000000-0000-0000-0000-000000000001');
select tests.eq((select count(*) from worksheet_version_questions where worksheet_version_id = (select v from sk where k = 'v2')), 1::bigint,
  'A new version still starts with the question that uses the retired skill');
select tests.throws($$select save_worksheet_draft((select v from sk where k = 'v2'), (
  select jsonb_agg(jsonb_build_object('question_id', qv.question_id, 'label', '1', 'text', 'Round 351 to the nearest 10.',
         'answer_type', 'number', 'answer', '{"value": "350"}'::jsonb, 'skill', qv.skill))
  from worksheet_version_questions l join question_versions qv on qv.id = l.question_version_id
  where l.worksheet_version_id = (select v from sk where k = 'v2')))$$, 'not on the skill list',
  'A changed question can''t keep a retired skill');
select tests.ok(add_skill('maths', 5::smallint, 'Rounding to the nearest 10') = (select id from skills where name = 'rounding to the nearest 10'),
  'Adding a retired skill again brings the same skill back');
select tests.eq((select active from skills where name = 'rounding to the nearest 10'), true, 'The skill is active again');


-- Who may change the list.
select tests.as('teacher1');
select tests.eq((select count(*) from skills), 2::bigint, 'A teacher sees the skill list for the subject and year they teach');
select tests.ok(add_skill('maths', 5::smallint, 'Ordering numbers') is not null, 'A teacher of that subject and year can add a skill');
select tests.throws($$select add_skill('maths', 6::smallint, 'Equations')$$, 'Not allowed', 'A teacher can''t add skills to a year they don''t teach');
select tests.throws($$select start_skill_list('maths', 6::smallint)$$, 'Not allowed', 'A teacher can''t start the list for a year they don''t teach');
select tests.throws($$insert into skills (subject_id, year_group, name) values ('maths', 5, 'direct')$$, 'permission denied',
  'Skills can only be added through add_skill');
select tests.as('office');
select tests.eq((select count(*) from skills), 3::bigint, 'Operations staff can read the skill list');
select tests.throws($$select add_skill('maths', 5::smallint, 'Anything')$$, 'Not allowed', 'Operations staff can''t change the skill list');
select tests.as('teacher_left');
select tests.throws($$select add_skill('maths', 5::smallint, 'Anything')$$, 'Not allowed', 'A teacher who has left can''t change the skill list');
select tests.eq((select count(*) from skills), 0::bigint, 'A teacher who has left sees no skills');
select tests.as('family');
select tests.eq((select count(*) from skills), 0::bigint, 'A family login sees no skills');
select tests.as(null);
select tests.throws($$select skill_list('maths', 5::smallint)$$, 'permission denied', 'The skill list needs a login');

-- AI read log.
select tests.as('teacher1');
select tests.ok(record_worksheet_ai_read(jsonb_build_object('lesson_homework_id', '60000000-0000-0000-0000-000000000001',
  'worksheet_version_id', (select v from sk where k = 'v2'), 'drive_file_id', 'drv-1', 'model', 'claude-opus-5-5',
  'prompt_version', 'read-worksheet-v1', 'status', 'ok', 'questions', 1, 'input_tokens', 5000, 'output_tokens', 900,
  'seconds', 21.4, 'raw', '{"questions": []}'::jsonb)) is not null, 'A teacher of that subject and year can log an AI read');
select tests.eq((select created_by from worksheet_ai_reads), 'b0000000-0000-0000-0000-000000000001'::uuid, 'The log records who asked');
select tests.throws($$select record_worksheet_ai_read(jsonb_build_object('lesson_homework_id', '60000000-0000-0000-0000-000000000004',
  'drive_file_id', 'drv-4', 'model', 'm', 'prompt_version', 'p', 'status', 'ok'))$$, 'Not allowed',
  'A teacher can''t log an AI read for a year they don''t teach');
select tests.throws($$select record_worksheet_ai_read(jsonb_build_object('lesson_homework_id', '60000000-0000-0000-0000-000000000001',
  'drive_file_id', 'drv-1', 'model', 'm', 'prompt_version', 'p', 'status', 'maybe'))$$, 'check constraint',
  'Only ok, refused or failed are accepted as the result');
select tests.throws($$insert into worksheet_ai_reads (lesson_homework_id, drive_file_id, model, prompt_version, status)
  values ('60000000-0000-0000-0000-000000000001', 'x', 'm', 'p', 'ok')$$, 'permission denied', 'The log can only be written through its function');
select tests.as('office');
select tests.eq((select count(*) from worksheet_ai_reads), 1::bigint, 'Staff can read the AI read log');
select tests.as('family');
select tests.eq((select count(*) from worksheet_ai_reads), 0::bigint, 'A family login sees no AI reads');

-- Discarding the draft keeps the log line.
select tests.as('teacher1');
select tests.lives($$select discard_worksheet_draft((select v from sk where k = 'v2'))$$, 'The draft can be discarded');
select tests.eq((select worksheet_version_id is null from worksheet_ai_reads), true, 'The AI read log line stays after its draft is discarded');

-- Extra skills (a question can test more than one thing).
select tests.as('admin');
insert into sk select 'v3', new_worksheet_version('60000000-0000-0000-0000-000000000001');
select tests.lives($$select add_skill('maths', 5::smallint, 'Partitioning numbers', 'Number')$$, 'Another skill can be added');
select tests.lives($$select save_worksheet_draft((select v from sk where k = 'v3'),
  '[{"label": "1", "text": "Round 349 to the nearest 10 and partition the answer.", "answer_type": "number", "answer": {"value": "350"},
     "skill": "rounding to the nearest 10", "extra_skills": ["  Partitioning   NUMBERS ", "place value", "rounding to the nearest 10", "place value"]}]')$$,
  'A question can have extra skills from the list');
select tests.eq((select array_to_string(qv.extra_skills, ',') from worksheet_version_questions l join question_versions qv on qv.id = l.question_version_id
  where l.worksheet_version_id = (select v from sk where k = 'v3')), 'partitioning numbers,place value',
  'Extra skills are tidied, in order, without repeats or the main skill');
select tests.throws($$select save_worksheet_draft((select v from sk where k = 'v3'),
  '[{"label": "1", "text": "Round 349.", "answer_type": "number", "answer": {"value": "350"}, "skill": "place value", "extra_skills": ["long division"]}]')$$,
  'not on the skill list', 'An extra skill must be on the list too');
select tests.throws($$select save_worksheet_draft((select v from sk where k = 'v3'),
  '[{"label": "1", "text": "Round 349.", "answer_type": "number", "answer": {"value": "350"}, "extra_skills": ["place value"]}]')$$,
  'main skill', 'Extra skills need a main skill');
select tests.throws($$select save_worksheet_draft((select v from sk where k = 'v3'),
  '[{"label": "1", "text": "Round 349.", "answer_type": "number", "answer": {"value": "350"}, "skill": "place value",
     "extra_skills": ["partitioning numbers", "rounding to the nearest 10", "ordering numbers", "a"]}]')$$,
  'at most 3', 'At most 3 extra skills');
select tests.eq((select questions from skill_list('maths', 5::smallint) where name = 'partitioning numbers'), 1::bigint,
  'The skill list counts a question for its extra skills too');
select tests.eq((select count(*) from question_skills('maths') where skill = 'partitioning numbers'), 1::bigint,
  'Skill suggestions include extra skills');
select tests.lives($$select save_worksheet_draft((select v from sk where k = 'v3'),
  '[{"label": "1", "text": "Round 349 to the nearest 10 and partition the answer.", "answer_type": "number", "answer": {"value": "350"},
     "skill": "rounding to the nearest 10", "extra_skills": ["partitioning numbers", "place value"]}]')$$, 'Saving the same draft again works');
select tests.lives($$select approve_worksheet_version((select v from sk where k = 'v3'), 'drv-1')$$, 'The version with extra skills can be approved');
select tests.eq((select count(*) from search_questions_keyword(null, 'maths', 5::smallint, 'Partitioning numbers')), 1::bigint,
  'Search by skill finds a question where it is an extra skill');
select tests.as_owner();
select tests.throws($$update question_versions set extra_skills = '{}' where 'partitioning numbers' = any(extra_skills)$$, 'approved or retired',
  'Extra skills of an approved question are frozen too');
