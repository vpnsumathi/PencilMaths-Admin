-- Teachers can only attach Drive files the app uploaded or checked for them (20261126000001_teacher_files_checked.sql,
-- Help/32-engineering-audit-full-app.md finding R1). Fixtures: Tom (teacher1) teaches TB-1 (Sam, Kim), homework H1 70..01;
-- Tia (teacher2) teaches TB-2 (Lee). Lee's hand-in photo is the Drive file 'lee-photo'.

-- Receipts the app's server writes after an upload or folder check.
select tests.as_owner();
insert into drive_file_receipts (file_id, user_id, student_id) values
  ('drv-tom-note-0001', 'b0000000-0000-0000-0000-000000000001', null),
  ('drv-kim-marked-01', 'b0000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000002'),
  ('drv-tia-note-0001', 'b0000000-0000-0000-0000-000000000002', null);

select tests.as('teacher1');
-- The attacks from the audit (R1) are refused.
select tests.throws($$insert into file_links (owner_type, owner_id, student_id, provider, external_id, label)
  values ('homework_correction', '70000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001', 'google_drive', 'lee-photo', 'x')$$,
  'not uploaded through the app', 'A teacher can''t make another family''s hand-in photo their student''s corrected sheet');
select tests.throws($$insert into file_links (owner_type, owner_id, student_id, provider, url, label)
  values ('homework_correction', '70000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001', 'external_link', 'https://evil.example/login', 'Corrected')$$,
  'must be a file uploaded', 'A teacher can''t make a web link a corrected sheet');
select tests.throws($$insert into class_notes (batch_id, title, provider, external_id) values ('40000000-0000-0000-0000-000000000001', 'n', 'google_drive', 'lee-photo')$$,
  'not uploaded through the app', 'A teacher can''t add a class note that points at another family''s file');
select tests.throws($$insert into file_links (owner_type, owner_id, provider, external_id, label)
  values ('homework_sheet', '70000000-0000-0000-0000-000000000001', 'google_drive', 'lee-photo', 'sheet.pdf')$$,
  'not uploaded through the app', 'A teacher can''t add a homework sheet that points at another family''s file');

-- What the app does for them still works.
select tests.lives($$insert into class_notes (id, batch_id, title, provider, external_id, url, file_name)
  values ('90000000-0000-0000-0000-000000000082', '40000000-0000-0000-0000-000000000001', 'My notes', 'google_drive', 'drv-tom-note-0001', 'https://evil.example/', 'notes.pdf')$$,
  'A teacher can add a class note with a file the app uploaded for them');
select tests.eq((select url from class_notes where id = '90000000-0000-0000-0000-000000000082'),
  'https://drive.google.com/file/d/drv-tom-note-0001/view', 'The note''s web address comes from the Drive file, not from what was sent');
select tests.lives($$insert into file_links (owner_type, owner_id, provider, external_id, url, label)
  values ('homework_sheet', '70000000-0000-0000-0000-000000000001', 'google_drive', 'drv-tom-note-0001', 'https://evil.example/', 'sheet.pdf')$$,
  'A teacher can add a homework sheet the app uploaded for them');
select tests.lives($$insert into file_links (owner_type, owner_id, student_id, provider, external_id, label)
  values ('homework_correction', '70000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000002', 'google_drive', 'drv-kim-marked-01', 'kim.pdf')$$,
  'A teacher can send a corrected sheet the app checked for that student');
select tests.throws($$insert into file_links (owner_type, owner_id, student_id, provider, external_id, label)
  values ('homework_correction', '70000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001', 'google_drive', 'drv-kim-marked-01', 'kim.pdf')$$,
  'not uploaded through the app', 'A corrected sheet checked for one student can''t be sent to another');
select tests.throws($$insert into class_notes (batch_id, title, provider, external_id) values ('40000000-0000-0000-0000-000000000001', 'n', 'google_drive', 'drv-tia-note-0001')$$,
  'not uploaded through the app', 'Another teacher''s receipt doesn''t count');
select tests.lives($$insert into class_notes (batch_id, title, provider, url) values ('40000000-0000-0000-0000-000000000001', 'Video', 'external_link', 'https://example.test/video')$$,
  'A teacher can still add a link to a class note (shown as a link)');
select tests.lives($$insert into file_links (owner_type, owner_id, provider, url, label)
  values ('homework_sheet', '70000000-0000-0000-0000-000000000001', 'external_link', 'https://example.test/sheet', 'Homework link')$$,
  'A teacher can still add a homework link');

-- Receipts are for the server only.
select tests.throws($$select * from drive_file_receipts$$, 'permission denied', 'A teacher can''t read receipts');
select tests.throws($$insert into drive_file_receipts (file_id, user_id) values ('lee-photo-xxxx', 'b0000000-0000-0000-0000-000000000001')$$,
  'permission denied', 'A teacher can''t write their own receipt');
select tests.as('lee');
select tests.throws($$select * from drive_file_receipts$$, 'permission denied', 'A student can''t read receipts');

-- Staff are not affected.
select tests.as('office');
select tests.lives($$insert into file_links (owner_type, owner_id, student_id, provider, external_id, url, label)
  values ('homework_correction', '70000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001', 'google_drive', 'office-upload-1', 'https://drive.google.com/x', 'x')$$,
  'Staff can still add a corrected sheet without a receipt');
select tests.eq((select url from file_links where external_id = 'office-upload-1'), 'https://drive.google.com/x',
  'Staff rows keep the web address they were given');
