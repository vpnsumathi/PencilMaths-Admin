-- Messages between the office and students (migration 20261122000001_messages.sql, Help/29-messages.md).
-- Test people (fixtures.sql): admin and office are staff; family opens Sam and Kim (TB-1); lee opens Lee (TB-2);
-- teacher1 teaches TB-1; nobody is signed in but has no role. Max (Year 6) has no login.

-- 1. Staff send to one student.
select tests.as('admin');
select tests.eq((select send_messages('students', array['30000000-0000-0000-0000-000000000001']::uuid[], null, null,
                  '  Hello Sam, see you on Monday.  ')), 1, 'Staff can send a message to one student');
select tests.as_owner();
select tests.eq((select sender_name || '|' || from_side || '|' || body from messages
                 where student_id = '30000000-0000-0000-0000-000000000001'),
  'Ada Admin|office|Hello Sam, see you on Monday.', 'The sender comes from the login and the spaces around the words are trimmed');
select tests.eq((select count(*) from message_broadcasts), 0::bigint, 'A message to one student is not a group send');
select tests.eq((select last_from || '|' || last_preview from message_threads where student_id = '30000000-0000-0000-0000-000000000001'),
  'office|Hello Sam, see you on Monday.', 'The conversation row is made with the last message');

-- 2. Staff send to a batch, a year group, everyone: one private copy each, and a group record.
select tests.as('office');
select tests.eq((select send_messages('batch', null, '40000000-0000-0000-0000-000000000001', null, 'TB-1 starts at 4:30 this week.')),
  2, 'A batch message goes to each current student in the batch (Sam and Kim)');
select tests.eq((select send_messages('year', null, null, 6, 'Year 6 mock test on Saturday.')), 1, 'A year group message goes to that year (Max)');
select tests.eq((select send_messages('all', null, null, null, 'Closed on Monday for the bank holiday.')), 4,
  'Everyone means every current student (4)');
select tests.as_owner();
select tests.eq((select string_agg(audience || ':' || recipients || ':' || created_by_name, ', ' order by created_at, audience) from message_broadcasts),
  'Batch TB-1 · Maths:2:Olly Office, Year 6:1:Olly Office, All current students:4:Olly Office', 'Each group send is recorded with who it was for and who sent it');
select tests.eq((select count(*) from messages where student_id = '30000000-0000-0000-0000-000000000002'), 2::bigint,
  'Kim has her own copy of each group message (batch and everyone)');
select tests.as('office');
select tests.throws($$select send_messages('batch', null, '40000000-0000-0000-0000-000000000003', null, 'Hi')$$, 'closed',
  'A closed batch can''t be sent to, even if the page offered it earlier');

select tests.as('office');
select tests.throws($$select send_messages('students', array[]::uuid[], null, null, 'Hi')$$, 'no current student',
  'Sending to nobody is refused');
select tests.throws($$select send_messages('students', array['30000000-0000-0000-0000-000000000001']::uuid[], null, null, '   ')$$,
  'Write a message', 'An empty message is refused');
select tests.throws($$select send_messages('students', array['30000000-0000-0000-0000-000000000001']::uuid[], null, null, repeat('x', 2001))$$,
  '2,000', 'A message over 2,000 characters is refused');

-- 3. Only staff can send, and nobody writes to the tables directly.
select tests.as('teacher1');
select tests.throws($$select send_messages('students', array['30000000-0000-0000-0000-000000000001']::uuid[], null, null, 'Hi')$$,
  'Only staff', 'A teacher cannot send messages');
select tests.eq((select count(*) from messages), 0::bigint, 'A teacher sees no messages, not even for their own students');
select tests.eq((select count(*) from message_threads), 0::bigint, 'A teacher sees no conversations');
select tests.eq((select office_unread_count()), 0, 'A teacher has no unread number');
select tests.eq((select message_audiences()), null::jsonb, 'A teacher gets no Send to choices');
select tests.as('family');
select tests.throws($$select send_messages('students', array['30000000-0000-0000-0000-000000000001']::uuid[], null, null, 'Hi')$$,
  'Only staff', 'A family login cannot send as the office');
select tests.throws($$insert into messages (student_id, from_side, sender_name, body) values ('30000000-0000-0000-0000-000000000001', 'office', 'Ada Admin', 'Fake')$$,
  'permission denied', 'A family login cannot write a message into the table');
select tests.eq((select count(*) from messages), 0::bigint, 'A family login cannot read the messages table');
select tests.as('admin');
select tests.throws($$insert into messages (student_id, from_side, sender_name, body) values ('30000000-0000-0000-0000-000000000001', 'office', 'Somebody', 'Hi')$$,
  'permission denied', 'Staff also send only through send_messages (no direct writes)');
select tests.throws($$update messages set body = 'Changed' where student_id = '30000000-0000-0000-0000-000000000001'$$,
  'permission denied', 'Nobody can edit a message');
select tests.throws($$delete from messages$$, 'permission denied', 'Nobody can delete messages');
select tests.as(null);
select tests.throws($$select my_messages()$$, 'permission denied', 'Signed out: no messages at all');

-- 4. Students and family logins: only the child picked in the switcher.
select tests.as('family');
select switch_student('30000000-0000-0000-0000-000000000001');
select tests.eq((select my_unread_messages()), 3, 'Sam has 3 unread messages (his own, the batch one and the everyone one)');
select tests.eq((select jsonb_array_length(my_messages() -> 'messages')), 3, 'Sam sees his 3 messages');
select tests.eq((select string_agg(m ->> 'sender', ',') from jsonb_array_elements(my_messages() -> 'messages') m), 'Ada,Olly,Olly',
  'Students see the sender''s first name, oldest message first');
select tests.ok((select bool_and((m ->> 'new')::boolean) from jsonb_array_elements(my_messages() -> 'messages') m), 'Unseen messages are marked new');
select mark_my_messages_read((select (my_messages() -> 'messages' -> 1 ->> 'created_at')::timestamptz));
select tests.eq((select my_unread_messages()), 1, 'Messages are seen only up to the newest one that was on the screen');
select mark_my_messages_read('2000-01-01');
select tests.eq((select my_unread_messages()), 1, 'An older read mark never makes seen messages new again');
select mark_my_messages_read((select (my_messages() -> 'messages' -> 2 ->> 'created_at')::timestamptz));
select tests.eq((select my_unread_messages()), 0, 'Opening Messages marks them as seen');
select tests.ok((select not bool_or((m ->> 'new')::boolean) from jsonb_array_elements(my_messages() -> 'messages') m), 'Seen messages are no longer new');

select switch_student('30000000-0000-0000-0000-000000000002');
select tests.eq((select my_unread_messages()), 2, 'After switching to Kim, the number is Kim''s own (2), not Sam''s');
select tests.ok((select not exists (select 1 from jsonb_array_elements(my_messages() -> 'messages') m where m ->> 'body' like 'Hello Sam%')),
  'Kim never sees the message sent only to Sam');

select tests.as('lee');
select tests.eq((select string_agg(m ->> 'body', ',') from jsonb_array_elements(my_messages() -> 'messages') m),
  'Closed on Monday for the bank holiday.', 'Lee sees only the message to everyone');
select tests.as('nobody');
select tests.eq((select my_messages()), null::jsonb, 'A login that is not a student gets nothing');
select tests.throws($$select send_my_message('Hi')$$, 'Only a student login', 'A login that is not a student cannot reply');

-- 5. Replies: private, marked for a family login, and counted for staff.
select tests.as('family');
select switch_student('30000000-0000-0000-0000-000000000001');
select tests.lives($$select send_my_message('Thank you! Can I submit on Friday?')$$, 'A student can reply');
select tests.throws($$select send_my_message('  ')$$, 'Write a message', 'An empty reply is refused');
select tests.as_owner();
select tests.eq((select sender_name || '|' || from_side || '|' || family_login from messages where from_side = 'student'),
  'Sam|student|true', 'The reply is saved under Sam, from the student side, marked as from a family login');
select tests.eq((select last_from from message_threads where student_id = '30000000-0000-0000-0000-000000000001'), 'student',
  'The conversation now needs a reply');
select tests.as('lee');
select tests.lives($$select send_my_message('Hello')$$, 'Lee can reply too');
select tests.as_owner();
select tests.eq((select family_login from messages where student_id = '30000000-0000-0000-0000-000000000003' and from_side = 'student'), false,
  'A login that opens one child is not marked as a family login');

select tests.as('office');
select tests.eq((select office_unread_count()), 2, 'Staff see 2 conversations with unread replies (Sam and Lee)');
select tests.eq((select count(*) from messages where from_side = 'student'), 2::bigint, 'Staff can read the replies');
select mark_thread_read('30000000-0000-0000-0000-000000000001', '2000-01-01');
select tests.eq((select office_unread_count()), 2, 'A read mark older than the reply leaves it unread (the reply was not on the screen)');
select mark_thread_read('30000000-0000-0000-0000-000000000001',
  (select max(created_at) from messages where student_id = '30000000-0000-0000-0000-000000000001'));
select tests.eq((select office_unread_count()), 1, 'Opening Sam''s conversation leaves only Lee''s unread, for every staff member');
select tests.as('admin');
select tests.eq((select office_unread_count()), 1, 'Another staff member sees the same number');
select tests.eq((select office_read_by from message_threads where student_id = '30000000-0000-0000-0000-000000000001'), 'Olly Office',
  'Who opened it is recorded');
select tests.as('teacher1');
select tests.throws($$select mark_thread_read('30000000-0000-0000-0000-000000000001', clock_timestamp())$$, 'Only staff', 'A teacher cannot mark messages read');

-- 6. Flood limit: at most 20 replies in an hour.
select tests.as_owner();
insert into messages (student_id, from_side, sender_name, body)
select '30000000-0000-0000-0000-000000000003', 'student', 'Lee', 'Message ' || g from generate_series(1, 19) g;
select tests.as('lee');
select tests.throws($$select send_my_message('One more')$$, 'a lot of messages', 'The 21st reply in an hour is refused');

-- 7. Removing a message.
select tests.as('office');
select send_messages('students', array['30000000-0000-0000-0000-000000000002']::uuid[], null, null, 'Oops, wrong child.');
select tests.as('admin');
select tests.throws(format('select remove_message(%L)', (select id from messages where body = 'Oops, wrong child.')),
  'only remove a message you sent', 'Staff cannot remove someone else''s message');
select tests.as('office');
select tests.lives(format('select remove_message(%L)', (select id from messages where body = 'Oops, wrong child.')),
  'Staff can remove their own message');
select tests.eq((select last_preview from message_threads where student_id = '30000000-0000-0000-0000-000000000002'), 'Message removed',
  'The inbox line says the last message was removed');
select tests.ok((select removed_at is not null and body = 'Oops, wrong child.' from messages where body = 'Oops, wrong child.'),
  'Staff still see the words, marked removed');
select tests.as('family');
select switch_student('30000000-0000-0000-0000-000000000002');
select tests.eq((select (m ->> 'removed') || '|' || coalesce(m ->> 'body', 'no words') from jsonb_array_elements(my_messages() -> 'messages') m
                 where (m ->> 'removed')::boolean), 'true|no words', 'The student sees that a message was removed, without its words');
select tests.eq((select my_unread_messages()), 2, 'A removed message is not counted as unread');

-- 8. Older messages, 50 at a time.
select tests.as_owner();
insert into messages (student_id, from_side, sender_name, body)
select '30000000-0000-0000-0000-000000000004', 'office', 'Ada Admin', 'Note ' || g from generate_series(1, 60) g;
update messages set created_at = now() - (60 - (regexp_replace(body, '\D', '', 'g'))::int) * interval '1 minute'
where student_id = '30000000-0000-0000-0000-000000000004' and body like 'Note %';
update students set auth_user_id = 'd0000000-0000-0000-0000-000000000001' where id = '30000000-0000-0000-0000-000000000004';
select tests.as('nobody');                       -- now Max's login
select tests.eq((select jsonb_array_length(my_messages() -> 'messages') || '|' || (my_messages() ->> 'more')), '50|true',
  'The page shows the latest 50 and says there are older ones');
select tests.eq((select my_messages() -> 'messages' -> -1 ->> 'body'), 'Closed on Monday for the bank holiday.', 'The newest message is last');
select tests.eq((select jsonb_array_length(my_messages((select (my_messages() -> 'messages' -> 0 ->> 'created_at')::timestamptz)) -> 'messages')),
  12, 'Older messages shows the 12 before those');

-- 9. The Send to choices for staff.
select tests.as('admin');
select tests.eq((select (message_audiences() ->> 'all')::int), 4, 'Send to: all 4 current students');
select tests.eq((select string_agg(b ->> 'code' || ':' || (b ->> 'count'), ',') from jsonb_array_elements(message_audiences() -> 'batches') b),
  'TB-1:2,TB-2:1', 'Send to: open batches with their current students (not the closed TB-3)');

-- 10. Students who have left: never sent to, and they can no longer open their messages. Staff keep the history.
select tests.as_owner();
update students set status = 'left' where id = '30000000-0000-0000-0000-000000000003';
select tests.as('office');
select tests.eq((select send_messages('all', null, null, null, 'Half term next week.')), 3,
  'A message to everyone leaves out Lee, who has left');
select tests.throws($$select send_messages('students', array['30000000-0000-0000-0000-000000000003']::uuid[], null, null, 'Hi')$$,
  'no current student', 'A message just to a student who has left is refused');
select tests.ok((select count(*) > 0 from messages where student_id = '30000000-0000-0000-0000-000000000003'), 'Staff still see Lee''s messages');
select tests.as('lee');
select tests.eq((select my_messages()), null::jsonb, 'Lee''s login no longer opens any messages');
select tests.throws($$select send_my_message('Hi')$$, 'Only a student login', 'Lee can no longer reply');

-- 11. Two chosen students: the group label comes from the database.
select tests.as('office');
select tests.eq((select send_messages('students', array['30000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000002']::uuid[],
                 null, null, 'Bring a calculator.')), 2, 'A message to two chosen students goes to both');
select tests.as_owner();
select tests.eq((select audience from message_broadcasts order by created_at desc limit 1), '2 chosen students',
  'Its group label is made by the database');

-- 12. The conversation line never goes back in time (two sends finishing in the other order).
update message_threads set last_message_at = clock_timestamp() + interval '1 day', last_preview = 'Newer message'
where student_id = '30000000-0000-0000-0000-000000000002';
insert into messages (student_id, from_side, sender_name, body) values ('30000000-0000-0000-0000-000000000002', 'office', 'Script', 'Older message');
select tests.eq((select last_preview from message_threads where student_id = '30000000-0000-0000-0000-000000000002'), 'Newer message',
  'An older message never replaces a newer one on the conversation line');
