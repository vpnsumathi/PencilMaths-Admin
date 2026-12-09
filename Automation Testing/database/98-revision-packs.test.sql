-- Make revision pack (AI plan Part 3 step 2, guide AI-08).
-- From fixtures.sql: Sam is in TB-1 (Maths Y5, taught by Tom = teacher1); Lee is in TB-2 (Tia = teacher2).
-- Lesson library L1 "Place value" (Maths Y5) has Hw-1 60..01 (PDF drv-1) and Hw-2 60..02 (drv-2); L2 is Maths Y6.

-- Two more Maths Y5 lessons, as the database owner: "Rounding" with one worksheet, and "Fractions" with none.
select tests.as_owner();
insert into lessons (id, subject_id, year_group, term, module, code, name, position) values
  ('50000000-0000-0000-0000-000000000003', 'maths', 5, 1, 'Number', 'TY5-L2', 'Rounding', 2),
  ('50000000-0000-0000-0000-000000000004', 'maths', 5, 1, 'Number', 'TY5-L3', 'Fractions', 3);
insert into lesson_homework (id, lesson_id, slot, code, drive_file_id, url, file_name) values
  ('60000000-0000-0000-0000-000000000005', '50000000-0000-0000-0000-000000000003', 1, 'TY5-B001', 'drv-5', 'https://drive.test/5', null);
-- Sam was sent L1 Hw-1 as homework (not submitted yet: still counts as seen).
insert into homework_sheets (id, batch_id, title, set_on, due_on, max_mark, lesson_homework_id) values
  ('72000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001', 'TY5-A001', current_date - 7, current_date, 10, '60000000-0000-0000-0000-000000000001');
insert into homework_results (sheet_id, student_id, status) values
  ('72000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001', 'pending');

-- Approve worksheets with skills and difficulty (1 Recall, 2 Apply, 3 Reason).
select tests.as('admin');
create temp table rp (k text primary key, v uuid);
grant all on rp to public;
insert into rp select 'a1', new_worksheet_version('60000000-0000-0000-0000-000000000001');
insert into rp select 'a2', new_worksheet_version('60000000-0000-0000-0000-000000000002');
insert into rp select 'b1', new_worksheet_version('60000000-0000-0000-0000-000000000005');
insert into rp select 'y6', new_worksheet_version('60000000-0000-0000-0000-000000000004');
select save_worksheet_draft((select v from rp where k = 'a1'),
  '[{"label": "1", "text": "What is the 4 worth in 472,586?", "answer_type": "number", "answer": {"value": "400000"}, "skill": "value of a digit", "difficulty": 2},
    {"label": "2", "text": "Partition 3,405.", "answer_type": "short_text", "answer": {"value": "3000 + 400 + 5"}, "skill": "partitioning numbers", "difficulty": 1}]');
select save_worksheet_draft((select v from rp where k = 'a2'),
  '[{"label": "1", "text": "What is the 7 worth in 17,000?", "answer_type": "number", "answer": {"value": "7000"}, "skill": "value of a digit", "difficulty": 1}]');
select save_worksheet_draft((select v from rp where k = 'b1'),
  '[{"label": "1", "text": "Round 4,682 to the nearest 100 and say what the 6 is worth.", "answer_type": "short_text", "answer": {"value": "4,700; 600"}, "marks": 2, "skill": "rounding", "extra_skills": ["value of a digit"], "difficulty": 1},
    {"label": "2", "text": "Explain why 0.5 is bigger than 0.45.", "answer_type": "working", "marking_notes": "Compares tenths.", "skill": "value of a digit", "difficulty": 3},
    {"label": "3", "text": "Round 35 to the nearest 10.", "answer_type": "number", "answer": {"value": "40"}, "skill": "rounding", "difficulty": 1},
    {"label": "4", "text": "Partition 56,201.", "answer_type": "short_text", "answer": {"value": "50000 + 6000 + 200 + 1"}, "skill": "partitioning numbers", "difficulty": 1}]');
select save_worksheet_draft((select v from rp where k = 'y6'),
  '[{"label": "1", "text": "What is the 3 worth in 3,000,000?", "answer_type": "number", "answer": {"value": "3000000"}, "skill": "value of a digit", "difficulty": 1}]');
select approve_worksheet_version((select v from rp where k = 'a1'), 'drv-1');
select approve_worksheet_version((select v from rp where k = 'a2'), 'drv-2');
select approve_worksheet_version((select v from rp where k = 'b1'), 'drv-5');
select approve_worksheet_version((select v from rp where k = 'y6'), 'drv-4');

-- Choosing.
select tests.eq((select string_agg(source, ', ' order by ord) || ' of ' || min(available)
                 from choose_revision_questions('30000000-0000-0000-0000-000000000001', array['50000000-0000-0000-0000-000000000001']::uuid[])
                 with ordinality t(area_no, lesson_id, lesson_code, lesson_name, available, question_id, question_version_id, source,
                   text, answer_type, answer, accepted_forms, marks, marking_notes, skill, difficulty, ord)),
  'TY5-A002 Q1, TY5-B001 Q4, TY5-B001 Q1, TY5-B001 Q2 of 4',
  'Place value: unseen questions on its skills, from any Year 5 lesson, easiest first; the homework Sam was sent is left out, and so are other skills and Year 6');
select tests.eq((select count(*)::text || ' ' || min(available)
                 from choose_revision_questions('30000000-0000-0000-0000-000000000001', array['50000000-0000-0000-0000-000000000001']::uuid[], 2)),
  '2 4', 'It takes the number asked for and says how many there were');
select tests.eq((select string_agg(area_no || ':' || source, ', ' order by area_no, ord)
                 from choose_revision_questions('30000000-0000-0000-0000-000000000001',
                   array['50000000-0000-0000-0000-000000000001', '50000000-0000-0000-0000-000000000003']::uuid[], 2)
                 with ordinality t(area_no, lesson_id, lesson_code, lesson_name, available, question_id, question_version_id, source,
                   text, answer_type, answer, accepted_forms, marks, marking_notes, skill, difficulty, ord)),
  '1:TY5-A002 Q1, 1:TY5-B001 Q4, 2:TY5-B001 Q3, 2:TY5-B001 Q1',
  'With two areas, a question picked for the first is not used again for the second');
select tests.eq((select count(*)::text || ' ' || min(available) || ' ' || count(question_version_id)
                 from choose_revision_questions('30000000-0000-0000-0000-000000000001', array['50000000-0000-0000-0000-000000000004']::uuid[])),
  '1 0 0', 'A lesson with no approved worksheets comes back as one empty area');
select tests.eq((select count(*) from choose_revision_questions('30000000-0000-0000-0000-000000000001', '{}')), 0::bigint,
  'No areas ticked: nothing');

-- Saving.
select tests.throws($$select save_revision_pack('30000000-0000-0000-0000-000000000001', 'Pack', '[]')$$, 'at least one',
  'A pack needs a question');
select tests.throws($$select save_revision_pack('30000000-0000-0000-0000-000000000001', 'Pack', (
  select jsonb_agg(jsonb_build_object('lesson_id', '50000000-0000-0000-0000-000000000001', 'question_version_id', x.question_version_id))
  from worksheet_version_questions x, generate_series(1, 2) where x.worksheet_version_id = (select v from rp where k = 'a2')))$$,
  'twice', 'The same question can''t be in a pack twice');
select tests.throws($$select save_revision_pack('30000000-0000-0000-0000-000000000001', 'Pack', jsonb_build_array(
  jsonb_build_object('lesson_id', '50000000-0000-0000-0000-000000000002', 'question_version_id',
    (select question_version_id from worksheet_version_questions where worksheet_version_id = (select v from rp where k = 'y6'))),
  jsonb_build_object('lesson_id', '50000000-0000-0000-0000-000000000001', 'question_version_id',
    (select question_version_id from worksheet_version_questions where worksheet_version_id = (select v from rp where k = 'a2')))))$$,
  'one subject and year', 'A pack is for one subject and year group');
select tests.throws($$select save_revision_pack('30000000-0000-0000-0000-000000000001', 'Pack', jsonb_build_array(
  jsonb_build_object('lesson_id', '50000000-0000-0000-0000-000000000001', 'question_version_id', gen_random_uuid())))$$,
  'no longer approved', 'Only approved questions can go in a pack');

select tests.as('teacher1');
insert into rp select 'pack', save_revision_pack('30000000-0000-0000-0000-000000000001', '  Place value practice ', (
  select jsonb_agg(jsonb_build_object('lesson_id', lesson_id, 'question_version_id', question_version_id))
  from choose_revision_questions('30000000-0000-0000-0000-000000000001', array['50000000-0000-0000-0000-000000000001']::uuid[], 2)));
select tests.eq((select title || ' ' || subject_id || ' ' || year_group || ' ' || cardinality(lesson_ids) from revision_packs where id = (select v from rp where k = 'pack')),
  'Place value practice maths 5 1', 'Sam''s teacher can make a pack; it records the subject, year and areas');
select tests.eq((select string_agg(position || ' ' || area_no || ' ' || area_name || ' ' || source || ' ' || marks, ', ' order by position)
                 from revision_pack_questions where pack_id = (select v from rp where k = 'pack')),
  '1 1 Place value TY5-A002 Q1 1, 2 1 Place value TY5-B001 Q4 1', 'It keeps a copy of each question in order');
select tests.eq((select string_agg(source, ', ' order by ord)
                 from choose_revision_questions('30000000-0000-0000-0000-000000000001', array['50000000-0000-0000-0000-000000000001']::uuid[], 2)
                 with ordinality t(area_no, lesson_id, lesson_code, lesson_name, available, question_id, question_version_id, source,
                   text, answer_type, answer, accepted_forms, marks, marking_notes, skill, difficulty, ord)),
  'TY5-B001 Q1, TY5-B001 Q2', 'The next pack skips the questions already given in the first');
select tests.lives($$select set_revision_pack_file((select v from rp where k = 'pack'), 'drv-pack', 'https://drive.test/pack')$$,
  'The teacher can record the PDF saved in Drive');
select tests.eq((select drive_file_id from revision_packs where id = (select v from rp where k = 'pack')), 'drv-pack', 'The Drive file is kept');
select tests.throws($$insert into revision_packs (student_id, subject_id, year_group, title, lesson_ids)
  values ('30000000-0000-0000-0000-000000000001', 'maths', 5, 'x', '{}')$$, 'permission denied',
  'Packs can only be made through save_revision_pack');

-- Who else.
select tests.as('teacher2');
select tests.throws($$select * from choose_revision_questions('30000000-0000-0000-0000-000000000001', array['50000000-0000-0000-0000-000000000001']::uuid[])$$,
  'Not allowed', 'Another batch''s teacher can''t choose questions for Sam');
select tests.throws($$select save_revision_pack('30000000-0000-0000-0000-000000000001', 'x', '[]')$$, 'Not allowed',
  'or make him a pack');
select tests.throws($$select set_revision_pack_file((select v from rp where k = 'pack'), 'x', null)$$, 'Not allowed',
  'or change his pack');
select tests.eq((select count(*) from revision_packs), 0::bigint, 'and doesn''t see his packs');
select tests.eq((select count(*) from revision_pack_questions), 0::bigint, 'or their questions');
select tests.as('office');
select tests.eq((select count(*) from revision_pack_questions), 2::bigint, 'Office staff see the pack');
select tests.as('family');
select tests.throws($$select * from choose_revision_questions('30000000-0000-0000-0000-000000000001', array['50000000-0000-0000-0000-000000000001']::uuid[])$$,
  'Not allowed', 'A family login can''t use it');
select tests.eq((select count(*) from revision_packs), 0::bigint, 'and sees no packs');
select tests.as(null);
select tests.throws($$select save_revision_pack('30000000-0000-0000-0000-000000000001', 'x', '[]')$$, 'permission denied',
  'Signed-out visitors cannot call it');

-- The copy stays when the bank changes: the worksheet is re-read and approved again.
select tests.as('admin');
insert into rp select 'a2v2', new_worksheet_version('60000000-0000-0000-0000-000000000002');
select save_worksheet_draft((select v from rp where k = 'a2v2'),
  '[{"label": "1", "text": "What is the 9 worth in 19,000?", "answer_type": "number", "answer": {"value": "9000"}, "skill": "value of a digit", "difficulty": 1}]');
select approve_worksheet_version((select v from rp where k = 'a2v2'), 'drv-2');
select tests.eq((select text from revision_pack_questions where pack_id = (select v from rp where k = 'pack') and position = 1),
  'What is the 7 worth in 17,000?', 'A pack keeps the question as it was printed');
