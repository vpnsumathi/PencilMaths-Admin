-- My homework: the Lesson library module and lesson of each homework, for the Module and Lesson filters
-- (my_homework_lessons, migration 20261209000002). Sam and Kim share the "family" login (TB-1); Lee is in TB-2.

-- Setting up: TB-1's Fractions sheet comes from lesson TY5-L1 (Place value, module Number). Sam also has a
-- second library homework (TY6-L1), an ordinary homework, and a library homework set 100 days ago.
select tests.as_owner();
update homework_sheets set lesson_homework_id = '60000000-0000-0000-0000-000000000001'
where id = '70000000-0000-0000-0000-000000000001';
insert into homework_sheets (id, batch_id, title, set_on, due_on, lesson_homework_id) values
  ('70000000-0000-0000-0000-000000000861', '40000000-0000-0000-0000-000000000001', 'Algebra Hw-1', current_date - 1, null, '60000000-0000-0000-0000-000000000004'),
  ('70000000-0000-0000-0000-000000000862', '40000000-0000-0000-0000-000000000001', 'Spelling', current_date - 1, null, null),
  ('70000000-0000-0000-0000-000000000863', '40000000-0000-0000-0000-000000000001', 'Old Hw-2', current_date - 100, null, '60000000-0000-0000-0000-000000000002');
insert into homework_results (sheet_id, student_id) values
  ('70000000-0000-0000-0000-000000000861', '30000000-0000-0000-0000-000000000001'),
  ('70000000-0000-0000-0000-000000000862', '30000000-0000-0000-0000-000000000001'),
  ('70000000-0000-0000-0000-000000000863', '30000000-0000-0000-0000-000000000001');

-- The family login starts on Kim: only her homework, with its module and lesson.
select tests.as('family');
select tests.eq(jsonb_array_length(my_homework_lessons()), 1, 'Kim has one Lesson library homework');
select tests.eq(my_homework_lessons() -> 0 ->> 'sheet_id', '70000000-0000-0000-0000-000000000001', 'It is the Fractions sheet');
select tests.eq(my_homework_lessons() -> 0 ->> 'module', 'Number', 'It gives the module');
select tests.eq(my_homework_lessons() -> 0 ->> 'lesson', 'Place value', 'and the lesson');
select tests.eq(my_homework_lessons() -> 0 ->> 'lesson_code', 'TY5-L1', 'and the lesson code');
select tests.eq((my_homework_lessons() -> 0 ->> 'term')::int * 100 + (my_homework_lessons() -> 0 ->> 'position')::int, 101,
  'and the term and position, to put lessons in Lesson library order');
select tests.ok(my_homework_lessons() -> 0 ->> 'subject' is not null, 'and the subject');

-- Switched to Sam: his two library homework, not the ordinary one, not the one from 100 days ago.
select switch_student('30000000-0000-0000-0000-000000000001');
select tests.eq(jsonb_array_length(my_homework_lessons()), 2, 'Sam has two Lesson library homework in the last 90 days');
select tests.eq((select array_agg(e ->> 'lesson_code' order by e ->> 'lesson_code') from jsonb_array_elements(my_homework_lessons()) e),
  array['TY5-L1', 'TY6-L1'], 'Ordinary homework and homework older than 90 days are left out');

-- After Sam leaves TB-1, that class's homework is no longer listed (as on My homework).
select tests.as_owner();
update enrolments set ended_on = current_date where student_id = '30000000-0000-0000-0000-000000000001';
select tests.as('family');
select switch_student('30000000-0000-0000-0000-000000000001');
select tests.eq(my_homework_lessons(), '[]'::jsonb, 'Homework of a class the child has left is not listed');

-- Lee: Times tables is not from the Lesson library, so nothing. Once it is, only Lee sees it.
select tests.as('lee');
select tests.eq(my_homework_lessons(), '[]'::jsonb, 'Lee''s homework is not from the Lesson library: nothing');
select tests.as_owner();
update homework_sheets set lesson_homework_id = '60000000-0000-0000-0000-000000000004'
where id = '70000000-0000-0000-0000-000000000002';
select tests.as('lee');
select tests.eq(my_homework_lessons() -> 0 ->> 'module', 'Algebra', 'Once it is, Lee sees its module');
select tests.as('family');
select switch_student('30000000-0000-0000-0000-000000000002');
select tests.eq(jsonb_array_length(my_homework_lessons()), 1, 'Kim still sees only her own');

-- Staff and teachers are not students: nothing. Not signed in: refused.
select tests.as('admin');
select tests.eq(my_homework_lessons(), '[]'::jsonb, 'Staff get nothing (not a student login)');
select tests.as('teacher1');
select tests.eq(my_homework_lessons(), '[]'::jsonb, 'Teachers get nothing (not a student login)');
select tests.as(null);
select tests.throws($$select my_homework_lessons()$$, 'permission denied for function my_homework_lessons',
  'A phone that is not signed in can''t ask');
