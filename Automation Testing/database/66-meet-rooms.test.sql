-- Meet rooms and Google account links for the Class Schedule page (20261114000001_meet_rooms.sql, guide 21 section 12).
-- Fixtures: TB-1 (Tom, open) 40..01, TB-2 (Tia, open) 40..02, TB-3 (Tom, closed) 40..03; Sam 30..01, Lee 30..03.

-- The server (secret key) saves rooms and links.
select set_config('role', 'service_role', true);
select tests.lives($$insert into batch_meet_rooms (batch_id, space_name, meeting_uri, uri_checked_at, access_type)
  values ('40000000-0000-0000-0000-000000000001', 'spaces/NuiZmeWrk1wB', 'https://meet.google.com/etg-cnrv-rps', now(), 'OPEN'),
         ('40000000-0000-0000-0000-000000000002', 'spaces/Other_Room-2', null, null, 'TRUSTED'),
         ('40000000-0000-0000-0000-000000000003', 'spaces/ClosedRoom', null, null, null)$$,
  'The server can save a batch''s Meet room');
select tests.lives($$update batch_meet_rooms set meeting_uri = 'https://meet.google.com/abc-defg-hij', uri_checked_at = now()
  where batch_id = '40000000-0000-0000-0000-000000000001'$$, 'The server can save the room''s current link');
select tests.throws($$insert into batch_meet_rooms (batch_id, space_name) values ('40000000-0000-0000-0000-000000000002', 'spaces/x')$$,
  'duplicate', 'One Meet room per batch');
select tests.throws($$update batch_meet_rooms set space_name = 'https://meet.google.com/abc' where batch_id = '40000000-0000-0000-0000-000000000002'$$,
  'check', 'A room is saved by its id (spaces/…), not a link');
select tests.throws($$update batch_meet_rooms set meeting_uri = 'https://evil.example/abc' where batch_id = '40000000-0000-0000-0000-000000000002'$$,
  'check', 'A room''s link must be a Google Meet address');
select tests.throws($$update batch_meet_rooms set access_type = 'ANYONE' where batch_id = '40000000-0000-0000-0000-000000000002'$$,
  'check', 'Only Google''s access settings can be saved');

select tests.lives($$insert into google_people (google_user_id, student_id, display_name, email, matched_by)
  values ('111111111111111111111', '30000000-0000-0000-0000-000000000001', 'Sam''s mum', 'mum@gmail.test', 'classroom')$$,
  'The server can link a Google account to a student');
select tests.lives($$insert into google_people (google_user_id, teacher_id, display_name, matched_by)
  values ('222222222222222222222', '10000000-0000-0000-0000-000000000001', 'Tom One', 'staff')$$,
  'The server can link a Google account to a teacher');
select tests.throws($$insert into google_people (google_user_id, student_id, teacher_id, matched_by)
  values ('333', '30000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000002', 'staff')$$,
  'google_people_one_person', 'A Google account belongs to one person, not two');
select tests.throws($$insert into google_people (google_user_id, matched_by) values ('444', 'staff')$$,
  'google_people_one_person', 'A Google account link needs a person');
select tests.throws($$insert into google_people (google_user_id, student_id, matched_by) values ('users/555', '30000000-0000-0000-0000-000000000003', 'staff')$$,
  'check', 'The Google id is saved without "users/"');
select tests.throws($$insert into google_people (google_user_id, student_id, matched_by) values ('666', '30000000-0000-0000-0000-000000000003', 'guess')$$,
  'check', 'How it was matched is one of the known ways');

-- Staff read both; nobody signed in can change them.
select tests.as('admin');
select tests.eq((select count(*) from batch_meet_rooms), 3::bigint, 'An admin sees every Meet room');
select tests.eq((select count(*) from google_people), 2::bigint, 'An admin sees the Google account links');
select tests.throws($$update batch_meet_rooms set access_type = 'OPEN'$$, 'permission denied', 'Staff can''t change a room themselves');
select tests.throws($$insert into google_people (google_user_id, student_id, matched_by) values ('777', '30000000-0000-0000-0000-000000000003', 'staff')$$,
  'permission denied', 'Staff can''t add a link themselves (only the server, after the staff check)');
select tests.throws($$delete from google_people$$, 'permission denied', 'Staff can''t delete a link themselves');
select tests.as('office');
select tests.eq((select count(*) from google_people), 2::bigint, 'Office staff see the Google account links');
select tests.as('former');
select tests.eq((select count(*) from batch_meet_rooms) + (select count(*) from google_people), 0::bigint, 'Staff who are no longer active see nothing');

-- A teacher sees only their own open batches' rooms, and no Google account links.
select tests.as('teacher1');
select tests.eq((select string_agg(batch_id::text, ',') from batch_meet_rooms), '40000000-0000-0000-0000-000000000001',
  'Tom sees his open batch''s room, not his closed batch''s or Tia''s');
select tests.eq((select count(*) from google_people), 2::bigint,
  'A teacher sees only the links for themselves and their own students (Sam''s and Tom''s), since 20261118000001');
select tests.throws($$update batch_meet_rooms set access_type = 'OPEN'$$, 'permission denied', 'A teacher can''t change a room');
select tests.as('teacher2');
select tests.eq((select string_agg(batch_id::text, ',') from batch_meet_rooms), '40000000-0000-0000-0000-000000000002', 'Tia sees only her batch''s room');

-- Students, families and everyone else see nothing (Join class gets the link from the server).
select tests.as('family');
select tests.eq((select count(*) from batch_meet_rooms) + (select count(*) from google_people), 0::bigint, 'A family login sees nothing');
select tests.as('lee');
select tests.eq((select count(*) from batch_meet_rooms) + (select count(*) from google_people), 0::bigint, 'A student login sees nothing');
select tests.as('nobody');
select tests.eq((select count(*) from batch_meet_rooms) + (select count(*) from google_people), 0::bigint, 'A login with no role sees nothing');
select tests.as(null);
select tests.throws($$select count(*) from batch_meet_rooms$$, 'permission denied', 'Not signed in: no rooms');
select tests.throws($$select count(*) from google_people$$, 'permission denied', 'Not signed in: no links');

-- Deleting a batch or a student removes their rows.
select tests.as_owner();
delete from batches where id = '40000000-0000-0000-0000-000000000003';
select tests.eq((select count(*) from batch_meet_rooms where batch_id = '40000000-0000-0000-0000-000000000003'), 0::bigint,
  'Deleting a batch removes its Meet room');
delete from students where id = '30000000-0000-0000-0000-000000000001';
select tests.eq((select count(*) from google_people where google_user_id = '111111111111111111111'), 0::bigint,
  'Deleting a student removes their Google account links');
