-- Linking people in a Meet call (20261118000001_meet_linking.sql, guide 21 sections 12 and 13): staff and the
-- batch's own teacher link signed-in Google accounts (remembered) and phone / signed-out callers (this call only),
-- with the limits on what a teacher may link, and the history of every change.
-- Fixtures: TB-1 (Tom, open) 40..01 with Sam 30..01 and Kim 30..02; TB-2 (Tia) 40..02 with Lee 30..03;
-- TB-3 (Tom, closed) 40..03. Tom 10..01, Tia 10..02.

select tests.as_owner();
insert into google_people (google_user_id, student_id, email, matched_by)
  values ('500000000000000000003', '30000000-0000-0000-0000-000000000003', 'lee.parent@gmail.test', 'classroom');

-- Signed-in accounts: the teacher -----------------------------------------------------------------------------
select tests.as('teacher1');
select tests.lives($$select link_google_account('40000000-0000-0000-0000-000000000001', '500000000000000000001', 's',
  '30000000-0000-0000-0000-000000000001', 'Pat Parent')$$, 'Tom can link a Google account to Sam, a student in his batch');
select tests.lives($$select link_google_account('40000000-0000-0000-0000-000000000001', '500000000000000000009', 't',
  '10000000-0000-0000-0000-000000000001', 'Tom One')$$, 'Tom can link his own Google account');
select tests.lives($$select link_google_account('40000000-0000-0000-0000-000000000001', '500000000000000000001', 's',
  '30000000-0000-0000-0000-000000000001', 'Pat Parent')$$, 'Linking the same account to the same person again is harmless');
select tests.throws($$select link_google_account('40000000-0000-0000-0000-000000000001', '500000000000000000002', 's',
  '30000000-0000-0000-0000-000000000003', null)$$, 'Pick someone in this batch', 'Tom can''t link an account to Lee, who isn''t in his batch');
select tests.throws($$select link_google_account('40000000-0000-0000-0000-000000000001', '500000000000000000002', 't',
  '10000000-0000-0000-0000-000000000002', null)$$, 'Pick someone in this batch', 'Tom can''t link an account to another teacher');
select tests.throws($$select link_google_account('40000000-0000-0000-0000-000000000002', '500000000000000000002', 's',
  '30000000-0000-0000-0000-000000000003', null)$$, 'Only staff and this batch', 'Tom can''t link people in Tia''s batch');
select tests.throws($$select link_google_account('40000000-0000-0000-0000-000000000003', '500000000000000000002', 't',
  '10000000-0000-0000-0000-000000000001', null)$$, 'Batch not found', 'Nothing can be linked in a closed batch');
select tests.throws($$select link_google_account('40000000-0000-0000-0000-000000000001', 'users/1', 's',
  '30000000-0000-0000-0000-000000000001', null)$$, 'can''t be linked', 'A Google id in the wrong form is refused');
select tests.throws($$select link_google_account('40000000-0000-0000-0000-000000000001', '500000000000000000003', 's',
  '30000000-0000-0000-0000-000000000001', null)$$, 'outside your batch',
  'Tom can''t take over an account already linked to Lee (outside his batch)');
select tests.lives($$select link_google_account('40000000-0000-0000-0000-000000000001', '500000000000000000001', 's',
  '30000000-0000-0000-0000-000000000002', 'Pat Parent')$$, 'Tom can correct a link inside his batch (Sam → Kim)');

select tests.as_owner();
select tests.eq((select student_id::text || ' ' || matched_by || ' ' || linked_by_teacher::text from google_people
  where google_user_id = '500000000000000000001'),
  '30000000-0000-0000-0000-000000000002 teacher 10000000-0000-0000-0000-000000000001', 'The link says Tom made it, as a teacher');
select tests.eq((select count(*) from google_link_events where google_user_id = '500000000000000000001' and action = 'linked'),
  2::bigint, 'Each change is in the history (the same link twice is written once)');
select tests.eq((select was_student_id from google_link_events where google_user_id = '500000000000000000001' order by id desc limit 1),
  '30000000-0000-0000-0000-000000000001'::uuid, 'The history keeps who it was linked to before');

-- What a teacher can read ------------------------------------------------------------------------------------
select tests.as('teacher1');
select tests.eq((select string_agg(google_user_id, ',' order by google_user_id) from google_people),
  '500000000000000000001,500000000000000000009', 'Tom reads the links for himself and his students only (not Lee''s)');
select tests.throws($$select email from google_people$$, 'permission denied', 'A teacher can''t read the linked account''s email');
select tests.eq((select count(*) from google_link_events), 0::bigint, 'A teacher can''t read the link history');
select tests.throws($$insert into google_people (google_user_id, student_id, matched_by) values ('77', '30000000-0000-0000-0000-000000000001', 'teacher')$$,
  'permission denied', 'A teacher can''t write links directly, only through the checked functions');
select tests.throws($$delete from google_people$$, 'permission denied', 'A teacher can''t delete links directly');
select tests.as('teacher2');
select tests.eq((select string_agg(google_user_id, ',') from google_people), '500000000000000000003', 'Tia reads only her student Lee''s link, not Tom''s');
select tests.throws($$select unlink_google_accounts('40000000-0000-0000-0000-000000000001', array['500000000000000000001'])$$,
  'Only staff and this batch', 'Tia can''t take away links in Tom''s batch');

-- Not them? -----------------------------------------------------------------------------------------------------
select tests.as('teacher1');
select tests.throws($$select unlink_google_accounts('40000000-0000-0000-0000-000000000001', array['500000000000000000003'])$$,
  'only take away links for people in your batch', 'Tom can''t take away Lee''s link');
select tests.eq(unlink_google_accounts('40000000-0000-0000-0000-000000000001', array['500000000000000000001']), 1,
  'Tom can take away a wrong link for his student');
select tests.as_owner();
select tests.eq((select count(*) from google_people where google_user_id = '500000000000000000001'), 0::bigint, 'The link is gone');
select tests.eq((select action || ' ' || was_student_id::text from google_link_events where google_user_id = '500000000000000000001' order by id desc limit 1),
  'unlinked 30000000-0000-0000-0000-000000000002', 'Taking a link away is in the history');

-- Staff -----------------------------------------------------------------------------------------------------------
select tests.as('office');
select tests.lives($$select link_google_account('40000000-0000-0000-0000-000000000001', '500000000000000000003', 's',
  '30000000-0000-0000-0000-000000000001', null)$$, 'Staff can relink an account that was linked to someone in another batch');
select tests.as_owner();
select tests.eq((select student_id::text || ' ' || matched_by || ' ' || coalesce(email::text, 'no email') from google_people where google_user_id = '500000000000000000003'),
  '30000000-0000-0000-0000-000000000001 staff no email', 'The relink replaces the old match (and its email)');
select tests.as('office');
select tests.ok((select count(*) from google_link_events) >= 4, 'Staff can read the link history');
select tests.as('former');
select tests.throws($$select link_google_account('40000000-0000-0000-0000-000000000001', '500000000000000000004', 's',
  '30000000-0000-0000-0000-000000000001', null)$$, 'Only staff and this batch', 'Staff who are no longer active can''t link');

-- A student who has left the batch can't be linked
select tests.as_owner();
update enrolments set ended_on = current_date where student_id = '30000000-0000-0000-0000-000000000002';
select tests.as('admin');
select tests.throws($$select link_google_account('40000000-0000-0000-0000-000000000001', '500000000000000000005', 's',
  '30000000-0000-0000-0000-000000000002', null)$$, 'Pick someone in this batch', 'A student who has left the batch can''t be linked');
select tests.as_owner();
update enrolments set ended_on = null where student_id = '30000000-0000-0000-0000-000000000002';

-- Phone and signed-out callers: this call only ------------------------------------------------------------------
select tests.as('teacher1');
select tests.lives($$select link_call_guest('40000000-0000-0000-0000-000000000001', current_date,
  'conferenceRecords/abc-123/participants/p1', 'phone', '+44 *** *** 0123', 's', '30000000-0000-0000-0000-000000000001')$$,
  'Tom can link a phone caller to Sam for this class');
select tests.lives($$select link_call_guest('40000000-0000-0000-0000-000000000001', current_date,
  'conferenceRecords/abc-123/participants/p2', 'anonymous', 'Kim', 's', '30000000-0000-0000-0000-000000000002')$$,
  'Tom can link a signed-out guest to Kim for this class');
select tests.lives($$select link_call_guest('40000000-0000-0000-0000-000000000001', current_date,
  'conferenceRecords/abc-123/participants/p1', 'phone', '+44 *** *** 0123', 's', '30000000-0000-0000-0000-000000000002')$$,
  'Tom can change who a caller is');
select tests.throws($$select link_call_guest('40000000-0000-0000-0000-000000000001', current_date,
  'conferenceRecords/abc-123/participants/p3', 'phone', 'x', 's', '30000000-0000-0000-0000-000000000003')$$,
  'Pick someone in this batch', 'A caller can only be linked to someone in the batch');
select tests.throws($$select link_call_guest('40000000-0000-0000-0000-000000000001', current_date,
  'meet.google.com/abc', 'phone', 'x', 's', '30000000-0000-0000-0000-000000000001')$$, 'can''t be linked', 'A caller id in the wrong form is refused');
select tests.throws($$select link_call_guest('40000000-0000-0000-0000-000000000001', current_date,
  'conferenceRecords/abc-123/participants/p4', 'signed_in', 'x', 's', '30000000-0000-0000-0000-000000000001')$$,
  'can''t be linked', 'Only phone and signed-out callers are linked this way');
select tests.throws($$select link_call_guest('40000000-0000-0000-0000-000000000001', current_date - 7,
  'conferenceRecords/abc-123/participants/p4', 'phone', 'x', 's', '30000000-0000-0000-0000-000000000001')$$,
  'day of the class', 'Callers can''t be linked for an old class');
select tests.throws($$select link_call_guest('40000000-0000-0000-0000-000000000002', current_date,
  'conferenceRecords/abc-123/participants/p4', 'phone', 'x', 's', '30000000-0000-0000-0000-000000000003')$$,
  'Only staff and this batch', 'Tom can''t link callers in Tia''s class');
select tests.eq((select string_agg(participant_name || '=' || student_id::text, ',' order by participant_name) from meet_call_guests),
  'conferenceRecords/abc-123/participants/p1=30000000-0000-0000-0000-000000000002,conferenceRecords/abc-123/participants/p2=30000000-0000-0000-0000-000000000002',
  'Tom sees his class''s linked callers');
select tests.throws($$insert into meet_call_guests (participant_name, conference_name, batch_id, class_date, kind, student_id)
  values ('conferenceRecords/x/participants/y', 'conferenceRecords/x', '40000000-0000-0000-0000-000000000001', current_date, 'phone',
  '30000000-0000-0000-0000-000000000001')$$, 'permission denied', 'A teacher can''t write callers directly');

select tests.as('teacher2');
select tests.eq((select count(*) from meet_call_guests), 0::bigint, 'Tia doesn''t see callers in Tom''s class');
select tests.as('admin');
select tests.throws($$select link_call_guest('40000000-0000-0000-0000-000000000002', current_date,
  'conferenceRecords/abc-123/participants/p1', 'phone', 'x', 's', '30000000-0000-0000-0000-000000000003')$$,
  'another batch', 'A caller linked in one batch''s call can''t be moved to another batch');
select tests.eq((select count(*) from meet_call_guests), 2::bigint, 'Staff see every linked caller');

select tests.as('teacher1');
select tests.eq(unlink_call_guests('40000000-0000-0000-0000-000000000001', array['conferenceRecords/abc-123/participants/p2']), 1,
  'Tom can take a caller''s link away (Not them?)');
select tests.as_owner();
select tests.eq((select string_agg(action, ',' order by id) from google_link_events where participant_name is not null),
  'call_linked,call_linked,call_linked,call_unlinked', 'Caller links and unlinks are in the history');
select tests.eq((select count(*) from google_people where google_user_id like 'conferenceRecords%'), 0::bigint,
  'A caller is never remembered as a Google account');

-- Nobody else ---------------------------------------------------------------------------------------------------
select tests.as('family');
select tests.throws($$select link_google_account('40000000-0000-0000-0000-000000000001', '500000000000000000006', 's',
  '30000000-0000-0000-0000-000000000001', null)$$, 'Only staff and this batch', 'A family login can''t link accounts');
select tests.eq((select count(*) from meet_call_guests) + (select count(*) from google_people), 0::bigint, 'A family login sees no links');
select tests.as('teacher_left');
select tests.throws($$select link_call_guest('40000000-0000-0000-0000-000000000001', current_date,
  'conferenceRecords/abc-123/participants/p9', 'phone', 'x', 's', '30000000-0000-0000-0000-000000000001')$$,
  'Only staff and this batch', 'A teacher who has left can''t link callers');
select tests.as(null);
select tests.throws($$select unlink_call_guests('40000000-0000-0000-0000-000000000001', array['x'])$$, 'permission denied',
  'Someone not signed in can''t use the linking functions');
