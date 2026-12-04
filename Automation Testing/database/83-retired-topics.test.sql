-- Curriculum topics retired (20261127000001_retire_curriculum_topics.sql, Help/32-engineering-audit-full-app.md R14).
-- Fixtures: TB-1 (Sam, Kim) and TB-2 (Lee) are Maths Y5; the Lesson library has L1 "Place value" for Maths Y5.

select tests.as_owner();
select tests.eq((select count(*) from pg_trigger where tgname = 'batches_seed_topics')::bigint, 0::bigint,
  'New batches no longer get a copy of the curriculum topics');
select tests.eq(to_regprocedure('complete_topic(uuid, uuid, jsonb)')::text, null, 'The old Complete topic function is gone');
select tests.eq(to_regprocedure('move_curriculum_topic(uuid, text)')::text, null, 'The old reorder-topic function is gone');
select tests.eq((select count(*) from batch_topics where batch_id = '40000000-0000-0000-0000-000000000001')::bigint, 2::bigint,
  'Older batches keep their topics as history');

-- The Batches list counts Lesson library lessons.
select tests.eq((select topics_done from batch_list where code = 'TB-1'), 0::bigint, 'No lesson completed yet');
insert into batch_lessons (batch_id, lesson_id, status, completed_on)
  values ('40000000-0000-0000-0000-000000000001', '50000000-0000-0000-0000-000000000001', 'complete', current_date);
select tests.eq((select topics_done from batch_list where code = 'TB-1'), 1::bigint,
  'The Batches list counts a completed Lesson library lesson (not the old topics)');

-- The student's "Topic now" is the lesson the class is on.
select tests.as('lee');
select tests.eq((select c->>'topic' from jsonb_array_elements(my_dashboard()->'classes') c where c->>'batch_code' = 'TB-2'),
  'Place value', 'A student''s "Topic now" is the class''s next Lesson library lesson');
select tests.eq((select (c->>'topic_started')::boolean from jsonb_array_elements(my_dashboard()->'classes') c where c->>'batch_code' = 'TB-2'),
  false, '... shown as not started yet');
select tests.as_owner();
insert into batch_lessons (batch_id, lesson_id, status, started_on)
  values ('40000000-0000-0000-0000-000000000002', '50000000-0000-0000-0000-000000000001', 'in_progress', current_date);
select tests.as('lee');
select tests.eq((select (c->>'topic_started')::boolean from jsonb_array_elements(my_dashboard()->'classes') c where c->>'batch_code' = 'TB-2'),
  true, 'Once the teacher starts the lesson, the student sees it as started');
select tests.as_owner();
update batch_lessons set status = 'complete', completed_on = current_date where batch_id = '40000000-0000-0000-0000-000000000002';
select tests.as('lee');
select tests.eq((select c->>'topic' from jsonb_array_elements(my_dashboard()->'classes') c where c->>'batch_code' = 'TB-2'),
  null, 'With every lesson completed, there is no "Topic now"');
