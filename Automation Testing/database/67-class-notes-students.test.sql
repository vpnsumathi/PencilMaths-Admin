-- Class notes for one student or a few chosen students (20261117000001_class_notes_for_students.sql,
-- Help/22-class-notes.md §9).
-- Fixtures: TB-1 Maths Y5 (teacher Tom; Sam 30..01, Kim 30..02), TB-2 (teacher Tia; Lee 30..03), TB-3 closed,
-- Max 30..04 in no batch. The family login has Sam and Kim; Lee has his own login.

select tests.as_owner();
-- A whole batch note made the old way (before this script), to check it still works the same.
select tests.as('admin');
insert into class_notes (id, batch_id, title, body)
  values ('91000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001', 'Whole class note', 'For everyone.');
select tests.eq((select audience from class_notes where id = '91000000-0000-0000-0000-000000000001'), 'batch',
  'A note added without choosing anyone is for the whole batch');

-- Staff: notes for chosen students in a batch, and personal notes.
select tests.lives($$select add_class_note('40000000-0000-0000-0000-000000000001', 'Just for Sam', 'Extra practice.', null, null,
  'google_drive', 'drv-sam-1', null, 'sam.pdf', array['30000000-0000-0000-0000-000000000001']::uuid[])$$,
  'Staff can add a note with a file for one chosen student in a batch');
select id as sam_note from class_notes where title = 'Just for Sam' \gset
select tests.eq((select audience || ' ' || count(r.*) from class_notes n join class_note_students r on r.note_id = n.id
                 where n.id = :'sam_note' group by audience), 'students 1', 'The note is saved together with its one student');
select tests.lives($$select add_class_note('40000000-0000-0000-0000-000000000001', 'For Sam and Kim', 'Catch-up pack.', null, null,
  null, null, null, null, array['30000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000002', '30000000-0000-0000-0000-000000000002']::uuid[])$$,
  'Staff can add a note for several chosen students');
select tests.eq((select count(*) from class_note_students r join class_notes n on n.id = r.note_id where n.title = 'For Sam and Kim'),
  2::bigint, 'A student chosen twice is saved once');
select tests.lives($$select add_class_note(null, 'Progress report', 'Well done this term.', null, null,
  'external_link', null, 'https://example.test/report', null, array['30000000-0000-0000-0000-000000000004']::uuid[])$$,
  'Staff can add a personal note (no class) for a student in no batch');
select id as max_note from class_notes where title = 'Progress report' \gset
select tests.lives($$select add_class_note('40000000-0000-0000-0000-000000000001', 'Batch note by function', 'Hello all.', null, null,
  null, null, null, null, null)$$, 'The same function adds a whole batch note when nobody is chosen');
select tests.throws($$select add_class_note(null, 'Nobody', 'x', null, null, null, null, null, null, '{}'::uuid[])$$,
  'Choose who the note is for', 'A note with no class must be for chosen students');
select tests.throws($$insert into class_notes (title, body) values ('No batch', 'x')$$,
  'class_notes_batch_needed', 'A whole batch note needs a batch');
select tests.throws($$select add_class_note('40000000-0000-0000-0000-000000000001', 'Wrong student', 'x', null, null,
  null, null, null, null, array['30000000-0000-0000-0000-000000000003']::uuid[])$$,
  'not in this batch', 'A student who is not in the batch can''t be chosen');
select tests.eq((select count(*) from class_notes where title = 'Wrong student'), 0::bigint,
  'When a chosen student is refused, the note is not saved either');
select tests.throws(format($$insert into class_note_students (note_id, student_id) values (%L, '30000000-0000-0000-0000-000000000002')$$,
  '91000000-0000-0000-0000-000000000001'), 'whole batch', 'Students can''t be chosen for a whole batch note');
select tests.throws(format($$select add_class_note(null, 'Personal with topic', 'x', %L, null, null, null, null, null, array['30000000-0000-0000-0000-000000000004']::uuid[])$$,
  (select id from batch_topics where batch_id = '40000000-0000-0000-0000-000000000001' limit 1)),
  'not in this batch', 'A personal note can''t have a lesson plan topic');
update class_notes set audience = 'batch' where id = :'sam_note';
select tests.eq((select audience from class_notes where id = :'sam_note'), 'students',
  'Who a note is for never changes after it is saved');

-- Students and families.
select tests.as('lee');
select tests.eq((select count(*) from jsonb_array_elements(my_class_notes()) n where n->>'batch_id' = '40000000-0000-0000-0000-000000000001'),
  0::bigint, 'A student of another batch sees none of these notes');

select tests.as_owner();
insert into login_current_student (user_id, student_id) values ('c0000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000002');
select tests.as('family');
select tests.eq((select string_agg(n->>'title', ', ' order by n->>'title') from jsonb_array_elements(my_class_notes()) n),
  'Batch note by function, For Sam and Kim, Whole class note', 'Kim sees the whole batch notes and the note for her, not Sam''s own note');
select tests.eq(my_class_note_file(:'sam_note'), null, 'Kim can''t open the file of a note only for Sam');
select tests.as_owner();
update login_current_student set student_id = '30000000-0000-0000-0000-000000000001' where user_id = 'c0000000-0000-0000-0000-000000000001';
select tests.as('family');
select tests.eq((select count(*) from jsonb_array_elements(my_class_notes())), 4::bigint, 'Sam sees the batch notes and both notes for him');
select tests.eq((select n->>'for_you' from jsonb_array_elements(my_class_notes()) n where n->>'title' = 'Just for Sam'), 'true',
  'A note for chosen students is marked as just for them');
select tests.eq((select n->>'for_you' from jsonb_array_elements(my_class_notes()) n where n->>'title' = 'Whole class note'), 'false',
  'A whole batch note is not marked as just for them');
select tests.eq(my_class_note_file(:'sam_note')->>'external_id', 'drv-sam-1', 'Sam can open the file of his own note');
select tests.eq(my_class_note_file(:'max_note'), null, 'Sam can''t open another student''s personal note');
select tests.eq((select count(*) from class_note_students), 0::bigint, 'A family login can''t read the chosen students list');

-- Max (no batch, no login): give him a login to check the personal note.
select tests.as_owner();
update students set auth_user_id = 'd0000000-0000-0000-0000-000000000001' where id = '30000000-0000-0000-0000-000000000004';
select tests.as('nobody');
select tests.eq((select string_agg(coalesce(n->>'subject', 'none') || ' ' || (n->>'title'), ', ') from jsonb_array_elements(my_class_notes()) n),
  'none Progress report', 'A personal note shows to its student, with no subject');
select tests.eq(my_class_note_file(:'max_note')->>'url', 'https://example.test/report', 'A student can open the link of their personal note');

-- A chosen student who leaves the batch stops seeing its notes.
select tests.as_owner();
update enrolments set ended_on = current_date where student_id = '30000000-0000-0000-0000-000000000001';
select tests.as('family');
select tests.eq(my_class_notes(), '[]'::jsonb, 'A chosen student who leaves the batch no longer sees its notes');
select tests.as_owner();
update enrolments set ended_on = null where student_id = '30000000-0000-0000-0000-000000000001';

-- The student page list (student_class_notes).
select tests.as('admin');
select tests.eq(jsonb_array_length(student_class_notes('30000000-0000-0000-0000-000000000002')), 3,
  'Staff see the notes Kim can see on her student page');
select tests.eq(jsonb_array_length(student_class_notes('30000000-0000-0000-0000-000000000004')), 1,
  'Staff see a personal note on the student''s page');

-- Teachers.
select tests.as('teacher1');
select tests.eq((select count(*) from class_notes where batch_id is null), 0::bigint, 'A teacher can''t see personal notes (office only)');
select tests.eq(jsonb_array_length(student_class_notes('30000000-0000-0000-0000-000000000004')), 0,
  'A teacher gets nothing for a student who is not in their batches');
select tests.eq(jsonb_array_length(student_class_notes('30000000-0000-0000-0000-000000000001')), 4,
  'A teacher sees their batch''s notes for their own student');
select tests.eq((select count(*) from class_note_students), 3::bigint, 'A teacher sees the chosen students of their own batch''s notes');
select tests.lives($$select add_class_note('40000000-0000-0000-0000-000000000001', 'Teacher note for Kim', 'Well done.', null, null,
  null, null, null, null, array['30000000-0000-0000-0000-000000000002']::uuid[])$$,
  'A teacher can add a note for a chosen student of their own batch');
select tests.throws($$select add_class_note('40000000-0000-0000-0000-000000000002', 'x', 'x', null, null,
  null, null, null, null, array['30000000-0000-0000-0000-000000000003']::uuid[])$$,
  'row-level security', 'A teacher can''t add a note for a student of another teacher''s batch');
select tests.throws($$select add_class_note(null, 'x', 'x', null, null, null, null, null, null, array['30000000-0000-0000-0000-000000000001']::uuid[])$$,
  'row-level security', 'A teacher can''t add a personal note (no class)');
select tests.throws(format($$insert into class_note_students (note_id, student_id) values (%L, '30000000-0000-0000-0000-000000000004')$$, :'sam_note'),
  'not in this batch', 'A teacher can''t add a student from outside the batch to a note');
with gone as (delete from class_note_students where note_id = :'sam_note' returning 1)
select tests.eq((select count(*) from gone), 0::bigint, 'A teacher can''t take a student off a note');
with gone as (delete from class_notes where id = :'sam_note' returning 1)
select tests.eq((select count(*) from gone), 1::bigint, 'A teacher can remove a note for chosen students in their batch');

select tests.as('teacher2');
select tests.eq((select count(*) from class_note_students), 0::bigint, 'Another teacher sees none of these chosen students');

-- Housekeeping.
select tests.as_owner();
select tests.eq((select count(*) from class_note_students where note_id = :'sam_note'), 0::bigint,
  'Removing a note removes its list of students');
select tests.eq((select string_agg(policyname, ', ' order by policyname) from pg_policies
                 where schemaname = 'public' and tablename = 'class_note_students' and policyname like 'notes\_teacher\_%'),
  'notes_teacher_students_add, notes_teacher_students_read', 'Teachers have exactly two rules on the chosen students list (read, add)');
select tests.ok((select bool_and(coalesce(qual, with_check) like '%my_batch_ids()%') from pg_policies
                 where tablename = 'class_note_students' and policyname like 'notes\_teacher\_%'),
  'The teacher rules on the chosen students list use the my_batch_ids() list (guide 18)');
delete from students where id = '30000000-0000-0000-0000-000000000004';
select tests.eq((select count(*) from class_note_students where note_id = :'max_note'), 0::bigint,
  'Deleting a student removes them from notes');
select tests.as(null);
select tests.throws($$select count(*) from class_note_students$$, 'permission denied', 'The chosen students list can''t be read without signing in');
select tests.throws($$select add_class_note(null, 'x', 'x', null, null, null, null, null, null, null)$$, 'permission denied',
  'Notes can''t be added without signing in');
