-- Marks and pen marks checked by the database (20261128000001_mark_checks.sql, Help/32 finding R11).
-- Fixtures: Tom (teacher1) teaches TB-1 (Sam, Kim); homework H1 70..01 "Fractions sheet" out of 10; H2 70..02 out of 20.

select tests.as('teacher1');
-- The audit's probe (9,999 out of 10) is refused, signed in as a teacher, straight to the database.
select tests.throws($$update homework_results set mark = 9999, status = 'marked' where sheet_id = '70000000-0000-0000-0000-000000000001' and student_id = '30000000-0000-0000-0000-000000000001'$$,
  'must be from 0 to 10', 'A teacher can''t save 9,999 out of 10');
select tests.throws($$update homework_results set mark = 10.5 where sheet_id = '70000000-0000-0000-0000-000000000001' and student_id = '30000000-0000-0000-0000-000000000001'$$,
  'must be from 0 to 10', 'A teacher can''t save 10.5 out of 10');
select tests.throws($$update homework_results set mark = -1 where sheet_id = '70000000-0000-0000-0000-000000000001' and student_id = '30000000-0000-0000-0000-000000000001'$$,
  'homework_results_mark_check', 'A mark can''t be below 0');
select tests.lives($$update homework_results set mark = 10, status = 'marked' where sheet_id = '70000000-0000-0000-0000-000000000001' and student_id = '30000000-0000-0000-0000-000000000001'$$,
  'A teacher can still give full marks');
select tests.lives($$update homework_results set mark = 7.5, status = 'marked' where sheet_id = '70000000-0000-0000-0000-000000000001' and student_id = '30000000-0000-0000-0000-000000000002'$$,
  'A teacher can still give a half mark');

-- Pen marks: what the marking page writes is accepted; anything else is refused.
select tests.lives($$insert into homework_markups (sheet_id, student_id, source_file_id, data, draft_mark)
  values ('70000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000002', '80000000-0000-0000-0000-000000000001',
  '{"v":1,"marks":[{"t":"pen","p":0,"c":"#dc2626","w":0.004,"pts":[0.1,0.2,0.3,0.4]},{"t":"hl","p":0,"c":"#facc15","w":0.02,"pts":[0.1,0.1]},
    {"t":"text","text":"Well done","p":1,"c":"#dc2626","s":0.03,"x":0.5,"y":0.5},{"t":"tick","p":0,"c":"#16a34a","s":0.04,"x":0.2,"y":0.3},
    {"t":"cross","p":0,"c":"#dc2626","s":0.04,"x":0.6,"y":0.3}]}', 8)$$,
  'A teacher can save pen marks as the marking page writes them');
select tests.throws($$update homework_markups set draft_mark = 11 where sheet_id = '70000000-0000-0000-0000-000000000001' and student_id = '30000000-0000-0000-0000-000000000002'$$,
  'must be from 0 to 10', 'A saved-but-not-sent mark can''t be above the maximum either');
select tests.throws($$update homework_markups set data = '{"anything": "at all"}' where sheet_id = '70000000-0000-0000-0000-000000000001' and student_id = '30000000-0000-0000-0000-000000000002'$$,
  'homework_markups_data_shape', 'Pen marks of any other shape are refused');
select tests.throws($$update homework_markups set data = '{"v":1,"marks":[{"t":"script","p":0,"c":"#000"}]}' where sheet_id = '70000000-0000-0000-0000-000000000001' and student_id = '30000000-0000-0000-0000-000000000002'$$,
  'homework_markups_data_shape', 'An unknown kind of mark is refused');
select tests.throws($$update homework_markups set data = '{"v":1,"marks":[{"t":"pen","p":0,"c":"#000","w":0.01,"pts":[0.1,"x"]}]}' where sheet_id = '70000000-0000-0000-0000-000000000001' and student_id = '30000000-0000-0000-0000-000000000002'$$,
  'homework_markups_data_shape', 'A pen line with a point that isn''t a number is refused');
select tests.throws(format($$update homework_markups set data = %L where sheet_id = '70000000-0000-0000-0000-000000000001' and student_id = '30000000-0000-0000-0000-000000000002'$$,
  jsonb_build_object('v', 1, 'marks', jsonb_build_array(jsonb_build_object('t', 'text', 'p', 0, 'c', '#000', 's', 0.03, 'x', 0.1, 'y', 0.1, 'text', repeat('x', 2001))))),
  'homework_markups_data_shape', 'A very long text mark is refused');

-- Maximum marks: at most 100, and never below a mark already given.
select tests.as('office');
select tests.throws($$insert into homework_sheets (batch_id, title, set_on, max_mark) values ('40000000-0000-0000-0000-000000000001', 'Big', current_date, 101)$$,
  'homework_sheets_max_mark_limit', 'A homework can''t be out of more than 100');
select tests.lives($$insert into homework_sheets (batch_id, title, set_on, max_mark) values ('40000000-0000-0000-0000-000000000001', 'Test', current_date, 100)$$,
  'A homework can be out of 100');
select tests.throws($$update homework_sheets set max_mark = 9 where id = '70000000-0000-0000-0000-000000000001'$$,
  'already has a mark above 9', 'The maximum can''t go below a mark already given (Sam has 10)');
select tests.lives($$update homework_sheets set max_mark = 12 where id = '70000000-0000-0000-0000-000000000001'$$,
  'The maximum can still be raised');
select tests.throws($$update homework_results set mark = 101 where sheet_id = '70000000-0000-0000-0000-000000000002'$$,
  'must be from 0 to 20', 'Staff get the same mark check');
select tests.lives($$update homework_sheets set max_mark = null where id = '70000000-0000-0000-0000-000000000002'$$,
  'A homework can have no maximum');
select tests.throws($$update homework_results set mark = 101 where sheet_id = '70000000-0000-0000-0000-000000000002'$$,
  'must be from 0 to 100', 'With no maximum, a mark is still at most 100');

-- Rows saved before the script aren't re-checked (NOT VALID) and are listed by the Help/09 query instead.
select tests.as_owner();
select tests.eq((select count(*) from pg_constraint where conname in ('homework_sheets_max_mark_limit', 'homework_markups_data_shape') and not convalidated)::bigint,
  2::bigint, 'Old rows are left as they are');
