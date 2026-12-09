-- Possible areas to practise (AI plan Part 3 step 1, guide AI-07).
-- From fixtures.sql: Sam and Kim are in TB-1 (Maths Y5, taught by Tom = teacher1); Lee is in TB-2 (Tia = teacher2).
-- Lesson library L1 "Place value" (Maths Y5) has Hw-1 60..01 (PDF drv-1), Hw-2 60..02 and Hw-3 60..03.

-- Set up homework from the Lesson library, as the database owner.
select tests.as_owner();
insert into homework_sheets (id, batch_id, title, set_on, due_on, max_mark, lesson_homework_id) values
  ('71000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001', 'TY5-A001', current_date - 20, current_date - 13, 10, '60000000-0000-0000-0000-000000000001'),
  ('71000000-0000-0000-0000-000000000002', '40000000-0000-0000-0000-000000000001', 'TY5-A002', current_date - 13, current_date - 6, 10, '60000000-0000-0000-0000-000000000002'),
  ('71000000-0000-0000-0000-000000000003', '40000000-0000-0000-0000-000000000001', 'TY5-A003', current_date - 6, current_date + 1, 10, '60000000-0000-0000-0000-000000000003'),
  ('71000000-0000-0000-0000-000000000004', '40000000-0000-0000-0000-000000000001', 'TY6-A001', current_date - 70, current_date - 63, 10, '60000000-0000-0000-0000-000000000004');
insert into homework_results (sheet_id, student_id, status, mark) values
  -- Sam: 3/10 and 4/10 marked, Hw-3 not handed in yet, and an old 0/10 from 10 weeks ago (another lesson).
  ('71000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001', 'marked', 3),
  ('71000000-0000-0000-0000-000000000002', '30000000-0000-0000-0000-000000000001', 'marked', 4),
  ('71000000-0000-0000-0000-000000000003', '30000000-0000-0000-0000-000000000001', 'pending', null),
  ('71000000-0000-0000-0000-000000000004', '30000000-0000-0000-0000-000000000001', 'marked', 0),
  -- Kim: one 9/10, one excused, one handed in but not marked yet.
  ('71000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000002', 'marked', 9),
  ('71000000-0000-0000-0000-000000000002', '30000000-0000-0000-0000-000000000002', 'excused', null),
  ('71000000-0000-0000-0000-000000000003', '30000000-0000-0000-0000-000000000002', 'received', null);

select tests.as('admin');
select tests.eq((select suggestion || ' ' || marked || ' ' || got || '/' || out_of || ' ' || percent || '% not counted ' || not_counted
                 from practice_areas('30000000-0000-0000-0000-000000000001')),
  'practise 2 7.00/20.00 35% not counted 1',
  'Sam: two marked homeworks at 35% are a possible area to practise; the one not handed in is not counted');
select tests.eq((select jsonb_array_length(evidence) from practice_areas('30000000-0000-0000-0000-000000000001')), 3,
  'The evidence lists every homework behind it');
select tests.eq((select count(*) from practice_areas('30000000-0000-0000-0000-000000000001')), 1::bigint,
  'Homework from 10 weeks ago is outside the 6 weeks');
select tests.eq((select string_agg(lesson_code || ' ' || suggestion, ', ') from practice_areas('30000000-0000-0000-0000-000000000001', 12)),
  'TY5-L1 practise, TY6-L1 not_enough_evidence', 'A longer window takes in the old homework, after the areas to practise');
select tests.eq((select suggestion || ' ' || marked || ' not counted ' || not_counted from practice_areas('30000000-0000-0000-0000-000000000002')),
  'not_enough_evidence 1 not counted 2',
  'Kim: one marked homework is not enough evidence; excused and unmarked homework never count as a weakness');
select tests.eq((select suggestion from practice_areas('30000000-0000-0000-0000-000000000001', 6, 30)), 'ok',
  'With a lower threshold the same marks are OK');
select tests.eq((select count(*) from practice_areas('30000000-0000-0000-0000-000000000004')), 0::bigint,
  'A student with no Lesson library homework has no rows');

-- Skills and bank questions come from the lesson's approved worksheets.
select tests.eq((select cardinality(skills) || ' ' || bank_questions from practice_areas('30000000-0000-0000-0000-000000000001')), '0 0',
  'Before any worksheet is approved there are no skills to practise yet');
create temp table pa (k text primary key, v uuid);
grant all on pa to public;
insert into pa select 'v', new_worksheet_version('60000000-0000-0000-0000-000000000001');
select tests.lives($$select save_worksheet_draft((select v from pa where k = 'v'),
  '[{"label": "1", "text": "What is the value of the 4 in 472,586?", "answer_type": "number", "answer": {"value": "400,000"}, "skill": "value of a digit"},
    {"label": "2", "text": "Partition 3,405.", "answer_type": "short_text", "answer": {"value": "3000 + 400 + 5"}, "skill": "partitioning numbers", "extra_skills": ["value of a digit"]}]')$$,
  'A worksheet for the lesson is saved');
select tests.lives($$select approve_worksheet_version((select v from pa where k = 'v'), 'drv-1')$$, 'and approved');
select tests.eq((select array_to_string(skills, ',') || ' ' || bank_questions from practice_areas('30000000-0000-0000-0000-000000000001')),
  'partitioning numbers,value of a digit 2',
  'Then the area lists the lesson''s skills and how many approved questions practise them');

-- Who can see it.
select tests.as('teacher1');
select tests.eq((select suggestion from practice_areas('30000000-0000-0000-0000-000000000001')), 'practise',
  'Sam''s teacher sees his areas to practise');
select tests.as('teacher2');
select tests.eq((select count(*) from practice_areas('30000000-0000-0000-0000-000000000001')), 0::bigint,
  'Another batch''s teacher sees nothing for Sam');
select tests.as('office');
select tests.eq((select count(*) from practice_areas('30000000-0000-0000-0000-000000000001')), 1::bigint, 'Office staff can see it');
select tests.as('family');
select tests.eq((select count(*) from practice_areas('30000000-0000-0000-0000-000000000001')), 0::bigint,
  'A family login gets nothing (it is a staff screen)');
select tests.as(null);
select tests.throws($$select * from practice_areas('30000000-0000-0000-0000-000000000001')$$, 'permission denied',
  'Signed-out visitors cannot call it');
