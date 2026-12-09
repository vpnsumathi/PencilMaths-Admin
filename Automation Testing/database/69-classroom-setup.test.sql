-- The Create Google Classroom button's setup table (20261113000002_classroom_setup.sql, guide 21 section 11).
-- Fixtures: TB-1 (Tom, open) 40..01, TB-2 (Tia, open) 40..02, TB-3 (Tom, closed) 40..03.

-- The server (secret key) records a class for TB-1 and TB-3.
select set_config('role', 'service_role', true);
select tests.lives($$insert into batch_classrooms (batch_id, alias, course_id, course_state, teacher_link, enrollment_code,
                        teacher_id, teacher_email, invitation_id, teacher_status, invited_at)
  values ('40000000-0000-0000-0000-000000000001', 'p:batch_40000000-0000-0000-0000-000000000001', '700001', 'ACTIVE',
          'https://classroom.google.com/c/NzAwMDAx', 'abc123x', '10000000-0000-0000-0000-000000000001',
          'tom@gmail.test', 'inv-1', 'invited', now())$$,
  'The server can record a class the app created');
select tests.lives($$insert into batch_classrooms (batch_id, alias, course_id, course_state)
  values ('40000000-0000-0000-0000-000000000003', 'p:batch_40000000-0000-0000-0000-000000000003', '700003', 'PROVISIONED')$$,
  'The server can record a class that is still waiting to be accepted');
select tests.lives($$update batch_classrooms set teacher_status = 'joined', joined_at = now()
  where batch_id = '40000000-0000-0000-0000-000000000001'$$,
  'The server can update how far the setup has got');
select tests.throws($$insert into batch_classrooms (batch_id, alias)
  values ('40000000-0000-0000-0000-000000000002', 'p:batch_40000000-0000-0000-0000-000000000001')$$,
  'duplicate', 'Two batches can''t share one class id (alias)');
select tests.throws($$insert into batch_classrooms (batch_id, alias) values ('40000000-0000-0000-0000-000000000002', 'my class')$$,
  'check', 'The class id must be made from the batch id');
select tests.throws($$insert into batch_classrooms (batch_id, alias, teacher_link)
  values ('40000000-0000-0000-0000-000000000002', 'p:batch_40000000-0000-0000-0000-000000000002', 'https://evil.example/c/1')$$,
  'check', 'The teacher''s link must be a Google Classroom address');
select tests.throws($$update batch_classrooms set teacher_status = 'maybe' where batch_id = '40000000-0000-0000-0000-000000000001'$$,
  'check', 'The teacher''s invite status is one of the known steps');
select tests.throws($$update batch_classrooms set enrollment_code = 'not a code!' where batch_id = '40000000-0000-0000-0000-000000000001'$$,
  'check', 'A class code is letters and digits only');

-- Staff read every row.
select tests.as('admin');
select tests.eq((select count(*) from batch_classrooms), 2::bigint, 'An admin sees every class the app created');
select tests.as('office');
select tests.eq((select count(*) from batch_classrooms), 2::bigint, 'Office staff see every class the app created');
select tests.as('former');
select tests.eq((select count(*) from batch_classrooms), 0::bigint, 'Staff who are no longer active see nothing');

-- Nobody signed in can change it, not even staff: only the server, after talking to Google.
select tests.as('admin');
select tests.throws($$insert into batch_classrooms (batch_id, alias)
  values ('40000000-0000-0000-0000-000000000002', 'p:batch_40000000-0000-0000-0000-000000000002')$$,
  'permission denied', 'Staff can''t add a class row themselves');
select tests.throws($$update batch_classrooms set teacher_status = 'joined'$$, 'permission denied',
  'Staff can''t change the setup steps themselves');
select tests.throws($$delete from batch_classrooms$$, 'permission denied', 'Staff can''t delete a class row themselves');

-- A teacher sees only their own open batches' rows.
select tests.as('teacher1');
select tests.eq((select string_agg(batch_id::text, ',') from batch_classrooms), '40000000-0000-0000-0000-000000000001',
  'Tom sees his open batch''s class, not his closed batch''s');
select tests.eq((select teacher_status from batch_classrooms where batch_id = '40000000-0000-0000-0000-000000000001'), 'joined',
  'Tom can see that he has joined the class');
select tests.throws($$update batch_classrooms set teacher_status = 'none'$$, 'permission denied', 'A teacher can''t change it');
select tests.as('teacher2');
select tests.eq((select count(*) from batch_classrooms), 0::bigint, 'Tia sees no other teacher''s class');
select tests.as('teacher_left');
select tests.eq((select count(*) from batch_classrooms), 0::bigint, 'A teacher who has left sees nothing');

-- Students, families and everyone else see nothing (their Join class link comes from batches.class_link).
select tests.as('family');
select tests.eq((select count(*) from batch_classrooms), 0::bigint, 'A family login sees no class rows');
select tests.as('lee');
select tests.eq((select count(*) from batch_classrooms), 0::bigint, 'A student login sees no class rows');
select tests.as('nobody');
select tests.eq((select count(*) from batch_classrooms), 0::bigint, 'A login with no role sees nothing');
select tests.as(null);
select tests.throws($$select count(*) from batch_classrooms$$, 'permission denied', 'Not signed in: no access at all');

-- Deleting a batch removes its row too.
select tests.as_owner();
delete from batches where id = '40000000-0000-0000-0000-000000000003';
select tests.eq((select count(*) from batch_classrooms where batch_id = '40000000-0000-0000-0000-000000000003'), 0::bigint,
  'Deleting a batch removes its class row');
