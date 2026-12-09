-- Revision packs in the student login (guide AI-08 section 9).
-- From fixtures.sql: "family" is one login for Sam and Kim (Kim is picked first, by name); "lee" is Lee's own login.
-- Tom (teacher1) teaches Sam; Tia (teacher2) does not.

select tests.as('admin');
create temp table sp (k text primary key, v uuid);
grant all on sp to public;
insert into sp select 'w', new_worksheet_version('60000000-0000-0000-0000-000000000001');
select save_worksheet_draft((select v from sp where k = 'w'),
  '[{"label": "1", "text": "What is the 4 worth in 472,586?", "answer_type": "number", "answer": {"value": "400000"}, "accepted_forms": ["400,000"], "skill": "value of a digit", "difficulty": 1},
    {"label": "2", "text": "Which is bigger?", "answer_type": "multiple_choice", "answer": {"value": "0.5", "choices": ["0.5", "0.45"]}, "skill": "value of a digit", "difficulty": 1},
    {"label": "3", "text": "Explain why 0.5 > 0.45.", "answer_type": "working", "marking_notes": "Compares tenths.", "skill": "value of a digit", "difficulty": 3}]');
select approve_worksheet_version((select v from sp where k = 'w'), 'drv-1');
insert into sp select 'pack', save_revision_pack('30000000-0000-0000-0000-000000000001', 'Place value practice', (
  select jsonb_agg(jsonb_build_object('lesson_id', '50000000-0000-0000-0000-000000000001', 'question_version_id', x.question_version_id) order by x.position)
  from worksheet_version_questions x where x.worksheet_version_id = (select v from sp where k = 'w')));
select tests.eq(my_revision_packs(), '[]'::jsonb, 'Staff have no packs of their own on /me');

-- The family login: Kim first, then Sam.
select tests.as('family');
select tests.eq(jsonb_array_length(my_revision_packs()), 0, 'Kim has no packs');
select tests.eq(my_revision_pack((select v from sp where k = 'pack')), null, 'and can''t open Sam''s');
select switch_student('30000000-0000-0000-0000-000000000001');
select tests.eq((select p->>'title' || ' ' || (p->>'questions') || ' ' || (p->>'marks') || ' ' || (p->>'answers_shown') || ' ' || (p->>'subject')
                 from jsonb_array_elements(my_revision_packs()) p), 'Place value practice 3 3 false Maths',
  'Switched to Sam: his pack is listed, answers hidden');
select tests.eq((select string_agg(coalesce(q->'answer'->>'value', '-') || '/' || jsonb_array_length(q->'accepted_forms') || '/' || coalesce(q->>'marking_notes', '-'), ' ')
                 from jsonb_array_elements(my_revision_pack((select v from sp where k = 'pack'))->'questions') q),
  '-/0/- -/0/- -/0/-', 'Before answers are shown: no answers, other accepted answers or mark schemes');
select tests.eq((select q->'answer'->'choices' from jsonb_array_elements(my_revision_pack((select v from sp where k = 'pack'))->'questions') q
                 where q->>'answer_type' = 'multiple_choice'), '["0.5", "0.45"]'::jsonb, 'Multiple-choice options are still there');
select tests.eq((select count(*) from revision_packs), 0::bigint, 'The pack tables can''t be read directly');
select tests.eq((select count(*) from revision_pack_questions), 0::bigint, 'nor its questions');
select tests.lives($$select set_my_revision_pack_done((select v from sp where k = 'pack'), true)$$, 'Sam can tick it as done');
select tests.ok((select (p->>'done_at') is not null from jsonb_array_elements(my_revision_packs()) p), 'and it shows as done');
select tests.lives($$select set_my_revision_pack_done((select v from sp where k = 'pack'), false)$$, 'and untick it');
select tests.ok((select (p->>'done_at') is null from jsonb_array_elements(my_revision_packs()) p), 'which clears it');
select tests.throws($$select set_revision_pack_answers((select v from sp where k = 'pack'), true)$$, 'Not allowed',
  'A student can''t show themselves the answers');
select tests.throws($$select delete_revision_pack((select v from sp where k = 'pack'))$$, 'Not allowed', 'or delete the pack');

select tests.as('lee');
select tests.eq(my_revision_pack((select v from sp where k = 'pack')), null, 'Another student can''t open it');
select tests.throws($$select set_my_revision_pack_done((select v from sp where k = 'pack'), true)$$, 'Not your revision pack',
  'or tick it');

-- Showing the answers.
select tests.as('teacher2');
select tests.throws($$select set_revision_pack_answers((select v from sp where k = 'pack'), true)$$, 'Not allowed',
  'Another batch''s teacher can''t show the answers');
select tests.as('admin');
select tests.lives($$select set_revision_pack_answers((select v from sp where k = 'pack'), true)$$, 'Staff show the answers');
select tests.as('family');
select tests.eq((select string_agg(coalesce(q->'answer'->>'value', '-') || '/' || jsonb_array_length(q->'accepted_forms') || '/' || coalesce(q->>'marking_notes', '-'), ' ')
                 from jsonb_array_elements(my_revision_pack((select v from sp where k = 'pack'))->'questions') q),
  '400000/1/- 0.5/0/- -/0/Compares tenths.', 'Then the student gets the answers and mark schemes');
select tests.as('admin');
select tests.lives($$select set_revision_pack_answers((select v from sp where k = 'pack'), false)$$, 'and can hide them again');
select tests.as('family');
select tests.eq((select p->>'answers_shown' from jsonb_array_elements(my_revision_packs()) p), 'false', 'Hidden again');

-- Deleting.
select tests.as('teacher2');
select tests.throws($$select delete_revision_pack((select v from sp where k = 'pack'))$$, 'Not allowed', 'Another teacher can''t delete it');
select tests.as('admin');
select set_revision_pack_file((select v from sp where k = 'pack'), 'drv-pack', null);
select tests.eq(delete_revision_pack((select v from sp where k = 'pack')), 'drv-pack', 'Staff delete it; the Drive file is given back to bin');
select tests.eq((select count(*) from revision_pack_questions), 0::bigint, 'Its questions go too');
select tests.as('family');
select tests.eq(jsonb_array_length(my_revision_packs()), 0, 'and Sam no longer sees it');
select tests.as(null);
select tests.throws($$select my_revision_packs()$$, 'permission denied', 'Signed-out visitors cannot call it');
