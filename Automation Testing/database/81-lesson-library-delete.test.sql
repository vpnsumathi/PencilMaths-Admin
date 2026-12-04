-- Deleting from the Lesson library (20261125000001_lesson_library_delete.sql, guide 14 section 13): only admins;
-- a lesson, homework code or plan goes only while no class has used it (progress, sent homework, class notes,
-- Lesson Tracker dates, question bank work); a worksheet can always be taken off, and a Drive file is only offered
-- for the bin when nothing else points at it; importing again removes emptied, unsent homework codes and keeps
-- sent codes.
-- Fixtures: TY5-L1 (Maths Y5) with TY5-A001 (drv-1), TY5-A002 (drv-2), TY5-A003 (no file); TY6-L1 (Maths Y6)
-- with TY6-A001 (drv-4). Homework H1 in TB-1 has the file sheet-h1. TB-3 is closed.

select tests.as_owner();
insert into lessons (id, subject_id, year_group, term, module, code, name, position) values
  ('51000000-0000-0000-0000-000000000001', 'maths', 5, 1, 'Del', 'TY5-D1', 'Unused', 11),
  ('51000000-0000-0000-0000-000000000002', 'maths', 5, 1, 'Del', 'TY5-D2', 'Started in TB-1', 12),
  ('51000000-0000-0000-0000-000000000003', 'maths', 5, 1, 'Del', 'TY5-D3', 'Moved back to Not started', 13),
  ('51000000-0000-0000-0000-000000000004', 'maths', 5, 1, 'Del', 'TY5-D4', 'Has a class note', 14),
  ('51000000-0000-0000-0000-000000000005', 'maths', 5, 1, 'Del', 'TY5-D5', 'In a Lesson Tracker', 15),
  ('51000000-0000-0000-0000-000000000006', 'maths', 5, 1, 'Del', 'TY5-D6', 'Homework sent to closed TB-3', 16),
  ('51000000-0000-0000-0000-000000000007', 'maths', 5, 1, 'Del', 'TY5-D7', 'Question bank work', 17),
  ('51000000-0000-0000-0000-000000000071', 'maths', 7, 1, 'Seven', 'TY7-L1', 'Year 7 one', 1),
  ('51000000-0000-0000-0000-000000000072', 'maths', 7, 2, 'Seven', 'TY7-L2', 'Year 7 two', 1);
insert into lesson_homework (id, lesson_id, slot, code, drive_file_id, url, file_name) values
  ('61000000-0000-0000-0000-000000000011', '51000000-0000-0000-0000-000000000001', 1, 'TY5-D101', 'drv-d1', 'https://drive.test/d1', 'TY5-D101.pdf'),
  ('61000000-0000-0000-0000-000000000012', '51000000-0000-0000-0000-000000000001', 2, 'TY5-D102', 'sheet-h1', 'https://drive.test/h1', 'TY5-D102.pdf'),
  ('61000000-0000-0000-0000-000000000061', '51000000-0000-0000-0000-000000000006', 1, 'TY5-D601', 'drv-d6', 'https://drive.test/d6', 'TY5-D601.pdf'),
  ('61000000-0000-0000-0000-000000000071', '51000000-0000-0000-0000-000000000007', 1, 'TY5-D701', null, null, null),
  ('61000000-0000-0000-0000-000000000701', '51000000-0000-0000-0000-000000000071', 1, 'TY7-A001', 'drv-7a', 'https://drive.test/7a', 'TY7-A001.pdf'),
  ('61000000-0000-0000-0000-000000000702', '51000000-0000-0000-0000-000000000072', 1, 'TY7-A002', null, null, null),
  ('61000000-0000-0000-0000-000000000602', '50000000-0000-0000-0000-000000000002', 2, 'TY6-A002', 'drv-6b', 'https://drive.test/6b', null),
  ('61000000-0000-0000-0000-000000000603', '50000000-0000-0000-0000-000000000002', 3, 'TY6-A003', 'drv-6c', 'https://drive.test/6c', null);
insert into batch_lessons (batch_id, lesson_id, status, started_on) values
  ('40000000-0000-0000-0000-000000000001', '51000000-0000-0000-0000-000000000002', 'in_progress', current_date),
  ('40000000-0000-0000-0000-000000000002', '51000000-0000-0000-0000-000000000003', 'not_started', null);
insert into class_notes (batch_id, title, body, lesson_id) values
  ('40000000-0000-0000-0000-000000000001', 'Notes for D4', 'Read page 3.', '51000000-0000-0000-0000-000000000004');
insert into batch_trackers (batch_id, start_on, weekdays, scope) values ('40000000-0000-0000-0000-000000000002', current_date, '{1}', 'whole_year');
insert into batch_class_dates (batch_id, term, class_no, state, planned_on, lesson_ids) values
  ('40000000-0000-0000-0000-000000000002', 1, 9, 'planned', current_date + 7, array['51000000-0000-0000-0000-000000000005'::uuid]);
-- TY5-D601 sent to closed TB-3 (as Mark completed does: the homework links to the same Drive file).
insert into homework_sheets (id, batch_id, title, set_on, lesson_homework_id) values
  ('71000000-0000-0000-0000-000000000006', '40000000-0000-0000-0000-000000000003', 'Del · Hw-1 (TY5-D601)', current_date - 40, '61000000-0000-0000-0000-000000000061'),
  ('71000000-0000-0000-0000-000000000603', '40000000-0000-0000-0000-000000000001', 'Y6 · Hw-3 (TY6-A003)', current_date - 2, '61000000-0000-0000-0000-000000000603');
insert into file_links (owner_type, owner_id, provider, external_id, url, label) values
  ('homework_sheet', '71000000-0000-0000-0000-000000000006', 'google_drive', 'drv-d6', 'https://drive.test/d6', 'TY5-D601.pdf');
-- Question bank work on TY5-D701 (only where the AI scripts have run).
do $$ begin
  if to_regclass('public.worksheet_versions') is not null then
    execute $q$insert into worksheet_versions (lesson_homework_id, version_no, homework_code)
               values ('61000000-0000-0000-0000-000000000071', 1, 'TY5-D701')$q$;
  end if;
end $$;
create temp table r (k text primary key, v jsonb);
grant all on r to public;

-- Who may -----------------------------------------------------------------------------------------------------
select tests.as('office');
select tests.throws($$select delete_lesson('51000000-0000-0000-0000-000000000001')$$, 'Only admins', 'Office staff can''t delete a lesson');
select tests.throws($$select delete_lesson_plan('maths', 7::smallint)$$, 'Only admins', 'Office staff can''t delete a plan');
select tests.throws($$select remove_lesson_worksheet('60000000-0000-0000-0000-000000000001')$$, 'Only admins', 'Office staff can''t remove a worksheet');
select tests.throws($$select * from lesson_usage(array['51000000-0000-0000-0000-000000000001'::uuid])$$, 'Only admins', 'Office staff can''t read lesson usage');
select tests.eq((select lesson_files_unused(array['x-unknown'])), '{}'::text[], 'Files to bin: nothing for someone who isn''t an admin');
select tests.as('teacher1');
select tests.throws($$select delete_lesson_homework('60000000-0000-0000-0000-000000000003')$$, 'Only admins', 'A teacher can''t delete a homework code');
select tests.as(null);
select tests.throws($$select delete_lesson('51000000-0000-0000-0000-000000000001')$$, 'permission denied', 'Someone not signed in can''t call it at all');

-- What uses a lesson --------------------------------------------------------------------------------------------
select tests.as('admin');
create temp table u as select * from lesson_usage(array(select id from lessons where code like 'TY5-D%'));
select tests.eq((select string_agg(l.code, ', ' order by l.code) from u join lessons l on l.id = u.lesson_id where u.used),
  'TY5-D2, TY5-D4, TY5-D5, TY5-D6' || case when to_regclass('public.worksheet_versions') is not null then ', TY5-D7' else '' end,
  'Used: started, class note, Lesson Tracker, sent homework (and question bank work where it exists)');
select tests.eq((select u.progress->0->>'code' || ' ' || (u.progress->0->>'status') from u where lesson_id = '51000000-0000-0000-0000-000000000002'),
  'TB-1 in_progress', 'Progress names the class and its status');
select tests.ok((select not used from u where lesson_id = '51000000-0000-0000-0000-000000000003'),
  'A lesson moved back to Not started has no history and can go');
select tests.eq((select u.homework->0->'sent'->0->>'code' from u where lesson_id = '51000000-0000-0000-0000-000000000006'), 'TB-3',
  'Sent homework counts in a closed class too');
select tests.eq((select u.trackers->0->>'code' from u where lesson_id = '51000000-0000-0000-0000-000000000005'), 'TB-2',
  'A Lesson Tracker''s saved dates count');
select tests.eq((select (u.notes->0->>'notes')::int from u where lesson_id = '51000000-0000-0000-0000-000000000004'), 1,
  'Class notes about the lesson count');
select tests.eq((select jsonb_array_length(u.homework) from u where lesson_id = '51000000-0000-0000-0000-000000000001'), 2,
  'Every homework code of the lesson is listed');

-- Deleting a lesson ---------------------------------------------------------------------------------------------
insert into r select 'd1', delete_lesson('51000000-0000-0000-0000-000000000001');
select tests.ok((select (v->>'deleted')::boolean from r where k = 'd1'), 'An unused lesson is deleted');
select tests.eq((select v->'bin' from r where k = 'd1'), '["drv-d1"]'::jsonb,
  'Its worksheet goes to the bin, but not a file that sent homework still uses (sheet-h1)');
select tests.eq((select count(*) from lesson_homework where lesson_id = '51000000-0000-0000-0000-000000000001'), 0::bigint,
  'Its homework codes go with it');
select tests.ok((select (v->>'missing')::boolean from (select delete_lesson('51000000-0000-0000-0000-000000000001') v) x),
  'Deleting it again says it isn''t there (a second click does no harm)');
insert into r select 'd2', delete_lesson('51000000-0000-0000-0000-000000000002');
select tests.ok((select not (v->>'deleted')::boolean and v->'usage'->'progress'->0->>'code' = 'TB-1' from r where k = 'd2'),
  'A started lesson is refused, with the class that started it');
select tests.eq((select count(*) from lessons where id = '51000000-0000-0000-0000-000000000002'), 1::bigint, 'and it stays');
select tests.ok((select (delete_lesson('51000000-0000-0000-0000-000000000003')->>'deleted')::boolean), 'A Not started lesson is deleted');
select tests.eq((select count(*) from batch_lessons where lesson_id = '51000000-0000-0000-0000-000000000003'), 0::bigint,
  'with its Not started row');
select tests.eq((select string_agg(x, ',') from (select (delete_lesson(id)->>'deleted') x from lessons
                  where code in ('TY5-D4', 'TY5-D5', 'TY5-D6') order by code) y), 'false,false,false',
  'Lessons with a class note, Lesson Tracker dates or sent homework are refused');
select tests.ok(to_regclass('public.worksheet_versions') is null
                or not (delete_lesson('51000000-0000-0000-0000-000000000007')->>'deleted')::boolean,
  'A lesson with question bank work is refused (where the AI scripts have run)');
select tests.eq((select count(*) from homework_sheets where id = '71000000-0000-0000-0000-000000000006' and lesson_homework_id is not null), 1::bigint,
  'Sent homework keeps its link to the library');

-- Homework codes and worksheets ---------------------------------------------------------------------------------
insert into r select 'h3', delete_lesson_homework('60000000-0000-0000-0000-000000000003');
select tests.ok((select (v->>'deleted')::boolean and v->'bin' = '[]'::jsonb from r where k = 'h3'), 'An unsent homework code with no worksheet is deleted');
insert into r select 'h6', delete_lesson_homework('61000000-0000-0000-0000-000000000061');
select tests.ok((select not (v->>'deleted')::boolean and v->'sent' = '["TB-3"]'::jsonb from r where k = 'h6'),
  'A sent homework code is refused, with the classes it went to');
select tests.ok((select (delete_lesson_homework(gen_random_uuid())->>'missing')::boolean), 'An unknown homework code says it isn''t there');

insert into r select 'w1', remove_lesson_worksheet('60000000-0000-0000-0000-000000000001');
select tests.ok((select (v->>'removed')::boolean and v->'bin' = '["drv-1"]'::jsonb from r where k = 'w1'),
  'Removing a worksheet nothing else uses offers its file for the bin');
select tests.eq((select coalesce(drive_file_id, url, file_name) from lesson_homework where id = '60000000-0000-0000-0000-000000000001'), null,
  'and the homework code has no worksheet now');
select tests.ok((select (remove_lesson_worksheet('60000000-0000-0000-0000-000000000001')->>'none')::boolean),
  'Removing it again says there is no worksheet');
insert into r select 'w6', remove_lesson_worksheet('61000000-0000-0000-0000-000000000061');
select tests.ok((select (v->>'removed')::boolean and (v->>'kept_in_drive')::boolean and v->'bin' = '[]'::jsonb from r where k = 'w6'),
  'A sent worksheet can be taken off, but its file stays in Drive for the homework that went out');
select tests.eq((select external_id from file_links where owner_id = '71000000-0000-0000-0000-000000000006'), 'drv-d6',
  'The sent homework still opens its worksheet');
select tests.eq(lesson_files_unused(array['sheet-h1', 'drv-2', 'x-unknown', null]), '{x-unknown}'::text[],
  'Files to bin: never one a homework or the library still uses');

-- A whole plan --------------------------------------------------------------------------------------------------
insert into r select 'p5', delete_lesson_plan('maths', 5::smallint);
select tests.ok((select not (v->>'deleted')::boolean from r where k = 'p5'), 'A plan with used lessons is refused');
select tests.eq((select v->'batches' from r where k = 'p5'), '["TB-1", "TB-2", "TB-3"]'::jsonb, 'and names the classes using it');
select tests.ok((select count(*) from lessons where subject_id = 'maths' and year_group = 5) > 5, 'Nothing in it was deleted');
insert into r select 'p7', delete_lesson_plan('maths', 7::smallint);
select tests.ok((select (v->>'deleted')::boolean and (v->>'lessons')::int = 2 and (v->>'homework')::int = 2 from r where k = 'p7'),
  'An unused plan is deleted, every term');
select tests.eq((select v->'bin' from r where k = 'p7'), '["drv-7a"]'::jsonb, 'Its worksheets are offered for the bin');
select tests.ok((select (delete_lesson_plan('maths', 7::smallint)->>'missing')::boolean), 'Deleting it again says there is nothing to delete');

-- Importing again -----------------------------------------------------------------------------------------------
-- TY6-L1 has Hw-1 TY6-A001 (drv-4), Hw-2 TY6-A002 (drv-6b, never sent) and Hw-3 TY6-A003 (sent to TB-1).
insert into r select 'i1', import_lessons('maths', 6::smallint,
  '[{"term":1,"module":"Algebra","code":"TY6-L1","name":"Algebra basics","position":1,"homework":["TY6-A001","",""]}]');
select tests.eq((select string_agg(code, ',' order by slot) from lesson_homework where lesson_id = '50000000-0000-0000-0000-000000000002'),
  'TY6-A001,TY6-A003', 'An emptied cell removes an unsent code (TY6-A002) and keeps a sent one (TY6-A003)');
select tests.ok((select (v->>'dropped')::int = 1 and v->'bin' = '["drv-6b"]'::jsonb from r where k = 'i1'),
  'The import says one code went, and offers its worksheet for the bin');
select tests.ok((select v->'kept'->>0 like 'TY6-A003%' from r where k = 'i1'), 'and lists the sent code it kept');
select tests.eq((select drive_file_id from lesson_homework where code = 'TY6-A001'), 'drv-4', 'An unchanged code keeps its worksheet');
insert into r select 'i2', import_lessons('maths', 6::smallint,
  '[{"term":1,"module":"Algebra","code":"TY6-L1","name":"Algebra basics","position":1,"homework":["TY6-A050","","TY6-A099"]}]');
select tests.eq((select string_agg(code, ',' order by slot) from lesson_homework where lesson_id = '50000000-0000-0000-0000-000000000002'),
  'TY6-A050,TY6-A003', 'A changed code renames an unsent homework code, but a sent one keeps its code');
select tests.ok((select v->'kept'->>0 like '%TY6-A099%' and v->'bin' = '["drv-4"]'::jsonb from r where k = 'i2'),
  'The import lists the sent code it kept and offers the renamed code''s old worksheet for the bin');
select tests.eq((select drive_file_id from lesson_homework where code = 'TY6-A050'), null, 'A renamed code needs its new worksheet uploading');
