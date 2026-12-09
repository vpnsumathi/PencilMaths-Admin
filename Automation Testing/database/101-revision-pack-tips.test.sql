-- Tips for each area of a revision pack (guide AI-08 section 10).
-- From fixtures.sql: "family" is one login for Sam and Kim; Tom (teacher1) teaches Sam; Tia (teacher2) does not.

select tests.as('admin');
create temp table sp (k text primary key, v uuid);
grant all on sp to public;
insert into sp select 'w', new_worksheet_version('60000000-0000-0000-0000-000000000001');
select save_worksheet_draft((select v from sp where k = 'w'),
  '[{"label": "1", "text": "What is the 4 worth in 472,586?", "answer_type": "number", "answer": {"value": "400000"}, "skill": "value of a digit", "difficulty": 1},
    {"label": "2", "text": "Write 3 tenths as a decimal.", "answer_type": "number", "answer": {"value": "0.3"}, "skill": "value of a digit", "difficulty": 1}]');
select approve_worksheet_version((select v from sp where k = 'w'), 'drv-1');
insert into sp select 'pack', save_revision_pack('30000000-0000-0000-0000-000000000001', 'Place value practice', (
  select jsonb_agg(jsonb_build_object('lesson_id', '50000000-0000-0000-0000-000000000001', 'question_version_id', x.question_version_id) order by x.position)
  from worksheet_version_questions x where x.worksheet_version_id = (select v from sp where k = 'w')));

-- The AI writes drafts.
select tests.eq(set_revision_pack_tips((select v from sp where k = 'pack'),
  '[{"area_no": 1, "tip": "  Say each   digit''s column out loud first. "}]', '{"model": "gemini-test", "prompt_version": "area-tips-v1"}'),
  1, 'The AI''s tip is saved');
select tests.eq((select tip || '|' || approved || '|' || source || '|' || model from revision_pack_tips),
  'Say each digit''s column out loud first.|false|ai|gemini-test', 'as a draft, tidied, with the model kept');
select tests.throws($$select set_revision_pack_tips((select v from sp where k = 'pack'), '[{"area_no": 7, "tip": "x"}]')$$,
  'Area 7 is not in this pack.', 'A tip must be for an area in the pack');
select tests.throws($$select set_revision_pack_tips((select v from sp where k = 'pack'), jsonb_build_array(jsonb_build_object('area_no', 1, 'tip', repeat('a', 301))))$$,
  'Tip 1 is too long (300 characters at most).', 'Tips are kept short');

-- The student sees nothing until staff approve it.
select tests.as('family');
select switch_student('30000000-0000-0000-0000-000000000001');
select tests.eq(my_revision_pack_tips((select v from sp where k = 'pack')), '[]'::jsonb, 'A draft tip is not shown to the student');
select tests.eq((select count(*) from revision_pack_tips), 0::bigint, 'and the tips table can''t be read directly');
select tests.throws($$select set_revision_pack_tips((select v from sp where k = 'pack'), '[{"area_no": 1, "tip": "x", "approved": true}]')$$,
  'Not allowed', 'A student can''t write or approve tips');

-- Staff approve it unchanged: it stays the AI's.
select tests.as('admin');
select set_revision_pack_tips((select v from sp where k = 'pack'), '[{"area_no": 1, "tip": "Say each digit''s column out loud first.", "approved": true}]');
select tests.eq((select approved || '|' || source from revision_pack_tips), 'true|ai', 'Approved unchanged: still marked as the AI''s');
select tests.eq(set_revision_pack_tips((select v from sp where k = 'pack'), '[{"area_no": 1, "tip": "Something else"}]', '{"model": "gemini-test"}'),
  0, 'Writing tips again with AI never replaces an approved tip');

select tests.as('family');
select switch_student('30000000-0000-0000-0000-000000000001');
select tests.eq(my_revision_pack_tips((select v from sp where k = 'pack')), '[{"tip": "Say each digit''s column out loud first.", "area_no": 1}]'::jsonb,
  'Then the student gets it');
select switch_student('30000000-0000-0000-0000-000000000002');
select tests.eq(my_revision_pack_tips((select v from sp where k = 'pack')), '[]'::jsonb, 'but not a brother or sister');

-- Staff edit it: it becomes staff-written; an empty tip removes it.
select tests.as('admin');
select set_revision_pack_tips((select v from sp where k = 'pack'), '[{"area_no": 1, "tip": "Use a place value chart.", "approved": true}]');
select tests.eq((select tip || '|' || source from revision_pack_tips), 'Use a place value chart.|staff', 'A changed tip counts as staff-written');

-- Teachers: the student's own teacher yes (the database allows it), another teacher no.
select tests.as('teacher2');
select tests.throws($$select set_revision_pack_tips((select v from sp where k = 'pack'), '[{"area_no": 1, "tip": "x"}]')$$,
  'Not allowed', 'Another batch''s teacher can''t');
select tests.as('teacher1');
select tests.eq((select count(*) from revision_pack_tips), 1::bigint, 'Sam''s teacher can read the tips');

select tests.as('admin');
select set_revision_pack_tips((select v from sp where k = 'pack'), '[{"area_no": 1, "tip": "  "}]');
select tests.eq((select count(*) from revision_pack_tips), 0::bigint, 'An empty tip removes it');
select set_revision_pack_tips((select v from sp where k = 'pack'), '[{"area_no": 1, "tip": "Use a chart.", "approved": true}]');
select delete_revision_pack((select v from sp where k = 'pack'));
select tests.eq((select count(*) from revision_pack_tips), 0::bigint, 'Deleting the pack deletes its tips');

select tests.as(null);
select tests.throws($$select my_revision_pack_tips(gen_random_uuid())$$, 'permission denied', 'Signed-out visitors cannot call it');
