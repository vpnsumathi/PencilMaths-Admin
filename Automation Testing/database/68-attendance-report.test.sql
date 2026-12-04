-- Attendance page and student attendance card (20261113000001_attendance_report.sql, guide 21 §10).
-- TB-1 (Tom, Mondays) has Sam and Kim; TB-2 (Tia, Mondays and Thursdays) has Lee.
-- mon1, mon2, mon3 = the Mondays one, two and three weeks ago; thu1 = the Thursday after mon1.
--   TB-1 mon3: Sam present; Kim checked in late, then Tom corrected her to Present ("Camera issue")
--   TB-1 mon2: Sam absent, Kim present          TB-1 mon1: Sam absent, Kim checked in (not confirmed)
--   TB-2 thu1: Lee present; TB-2's Mondays have no register at all

select tests.as_owner();
select (current_date - (extract(isodow from current_date)::int - 1) - 7)::text as mon1 \gset
select (:'mon1'::date - 7)::text as mon2 \gset
select (:'mon1'::date - 14)::text as mon3 \gset
select (:'mon1'::date + 3)::text as thu1 \gset
update enrolments set started_on = :'mon3'::date - 28;

insert into class_sessions (id, batch_id, class_date, start_time, received_via) values
  ('e0000000-0000-0000-0000-000000000003', '40000000-0000-0000-0000-000000000001', :'mon3', '16:00', 'other'),
  ('e0000000-0000-0000-0000-000000000002', '40000000-0000-0000-0000-000000000001', :'mon2', '16:00', 'other'),
  ('e0000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001', :'mon1', '16:00', 'other'),
  ('e0000000-0000-0000-0000-000000000004', '40000000-0000-0000-0000-000000000002', :'thu1', '17:00', 'other');
insert into attendance (session_id, student_id, status, source, joined_at) values
  ('e0000000-0000-0000-0000-000000000003', '30000000-0000-0000-0000-000000000001', 'present', 'staff', null),
  ('e0000000-0000-0000-0000-000000000003', '30000000-0000-0000-0000-000000000002', 'late', 'link', (:'mon3'::date + time '16:12') at time zone 'Europe/London'),
  ('e0000000-0000-0000-0000-000000000002', '30000000-0000-0000-0000-000000000001', 'absent', 'staff', null),
  ('e0000000-0000-0000-0000-000000000002', '30000000-0000-0000-0000-000000000002', 'present', 'staff', null),
  ('e0000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001', 'absent', 'staff', null),
  ('e0000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000002', 'present', 'link', (:'mon1'::date + time '15:58') at time zone 'Europe/London'),
  ('e0000000-0000-0000-0000-000000000004', '30000000-0000-0000-0000-000000000003', 'present', 'staff', null);

select tests.as('teacher1');
select tests.eq(save_register('40000000-0000-0000-0000-000000000001', :'mon3',
  '[{"student_id":"30000000-0000-0000-0000-000000000002","status":"present","reason":"Camera issue"}]'), 1,
  'Setting up: Tom corrects Kim''s late check-in to Present');

-- 1. The tiles -------------------------------------------------------------------------------------------------
select tests.as('office');
select tests.eq(attendance_summary(:'mon3', :'mon1', '40000000-0000-0000-0000-000000000001') - 'missing_registers',
  '{"classes_held":3,"marks":6,"present":4,"late":0,"absent":2,"checked_in":1,"not_checked_in":0,"corrections":1}'::jsonb,
  'Staff see the totals of a batch');
select tests.eq((attendance_summary(:'mon1', :'mon1', '40000000-0000-0000-0000-000000000002')->>'missing_registers')::int, 1,
  'A planned class that is over with no register is counted');
select tests.eq((attendance_summary(:'mon3', :'thu1')->>'marks')::int, 7, 'Staff see every batch');
select tests.eq((attendance_summary(:'mon3', :'mon1', null, '30000000-0000-0000-0000-000000000001')->>'marks')::int, 3,
  'The totals can be for one student');
select tests.eq((attendance_summary(:'mon3', :'thu1', null, null, '10000000-0000-0000-0000-000000000002')->>'marks')::int, 1,
  'The totals can be for one teacher''s batches');
select tests.throws(format($$select attendance_summary(%L, %L)$$, :'mon1', :'mon3'), 'start date must be before',
  'Dates the wrong way round are refused');
select tests.as('teacher2');
select tests.eq((attendance_summary(:'mon3', :'thu1')->>'marks')::int, 1, 'A teacher only sees their own batches');
select tests.eq((attendance_summary(:'mon3', :'mon1', '40000000-0000-0000-0000-000000000001')->>'classes_held')::int, 0,
  'A teacher sees nothing of another teacher''s batch');

-- 2. Attendance List (the grid) --------------------------------------------------------------------------------
select tests.throws(format($$select attendance_grid('40000000-0000-0000-0000-000000000001', %L, %L)$$, :'mon3', :'mon1'),
  'Not allowed', 'A teacher can''t open another teacher''s Attendance List');
select tests.as('teacher1');
select tests.eq(jsonb_array_length(attendance_grid('40000000-0000-0000-0000-000000000001', :'mon3', :'mon1')->'dates'), 3,
  'The Attendance List has one column per class');
select tests.eq(jsonb_array_length(attendance_grid('40000000-0000-0000-0000-000000000001', :'mon3', :'mon1')->'students'), 2,
  'The Attendance List has one row per student');
select tests.eq((select s->'marks'->:'mon3'->>'reason'
                 from jsonb_array_elements(attendance_grid('40000000-0000-0000-0000-000000000001', :'mon3', :'mon1')->'students') s
                 where s->>'first_name' = 'Kim'), 'Camera issue', 'A corrected mark carries its reason');
select tests.eq((select s->'marks'->:'mon1'->>'source'
                 from jsonb_array_elements(attendance_grid('40000000-0000-0000-0000-000000000001', :'mon3', :'mon1')->'students') s
                 where s->>'first_name' = 'Kim'), 'link', 'An unconfirmed check-in shows as a check-in');
select tests.eq((attendance_grid('40000000-0000-0000-0000-000000000001', :'mon3', :'mon1')->'dates'->2->>'attended')::int, 1,
  'Each class shows how many attended');
select tests.as('admin');
select tests.eq((select string_agg(d->>'missing', ',' order by d->>'class_date')
                 from jsonb_array_elements(attendance_grid('40000000-0000-0000-0000-000000000002', :'mon1', :'thu1')->'dates') d),
  'true,false', 'A class with no register shows as a column marked missing');
select tests.eq(jsonb_array_length(attendance_grid('40000000-0000-0000-0000-000000000001', :'mon3', :'mon1',
                                                   '30000000-0000-0000-0000-000000000001')->'students'), 1,
  'The Attendance List can show one student');

-- 3. All Attendance --------------------------------------------------------------------------------------------
select tests.eq((attendance_list(:'mon3', :'thu1')->>'total')::int, 7, 'All Attendance lists every mark');
select tests.eq((attendance_list(:'mon3', :'thu1')->'rows'->0->>'class_date'), :'thu1', 'The newest class comes first');
select tests.eq((attendance_list(:'mon3', :'thu1', null, null, null, 'absent')->>'total')::int, 2, 'It can show absences only');
select tests.eq((attendance_list(:'mon3', :'thu1', null, null, null, 'checked_in')->>'total')::int, 1,
  'It can show unconfirmed check-ins only');
select tests.eq((attendance_list(:'mon3', :'thu1', null, null, null, 'corrected')->'rows'->0->'last_change'->>'reason'),
  'Camera issue', 'It can show corrected marks only, with the reason');
select tests.eq((attendance_list(:'mon3', :'thu1', null, null, null, 'all', 2, 0)->'rows')::text <> '[]'
                and jsonb_array_length(attendance_list(:'mon3', :'thu1', null, null, null, 'all', 2, 0)->'rows') = 2, true,
  'It comes a page at a time');
select tests.eq((select r->>'set_by' from jsonb_array_elements(attendance_list(:'mon3', :'mon3')->'rows') r
                 where r->>'first_name' = 'Kim'), 'Tom One', 'Each mark says who set it');
select tests.throws(format($$select attendance_list(%L, %L, null, null, null, 'sleeping')$$, :'mon3', :'mon1'),
  'Unknown filter', 'An unknown filter is refused');

-- 4. Corrections -----------------------------------------------------------------------------------------------
select tests.eq((attendance_corrections(:'mon3', :'thu1')->>'total')::int, 1, 'Corrections lists each changed mark');
select tests.eq((select r->>'from' || '/' || (r->>'from_source') || '>' || (r->>'to') || '/' || (r->>'by')
                 from jsonb_array_elements(attendance_corrections(:'mon3', :'thu1')->'rows') r),
  'late/link>present/Tom One', 'A correction shows what it was, what it became and who changed it');
select tests.as('teacher2');
select tests.eq((attendance_corrections(:'mon3', :'thu1')->>'total')::int, 0, 'A teacher doesn''t see other batches'' corrections');

-- 5. Needs attention -------------------------------------------------------------------------------------------
select tests.as('admin');
select tests.eq((select u->>'checked_in' from jsonb_array_elements(attendance_attention(:'mon3', :'thu1')->'unconfirmed') u
                 where u->>'class_date' = :'mon1'), '1', 'A class with a check-in still to confirm needs attention');
select tests.eq((select s->>'first_name' || ' ' || (s->>'absences')
                 from jsonb_array_elements(attendance_attention(:'mon3', :'thu1')->'streaks') s), 'Sam 2',
  'A student absent twice in a row needs attention');
select tests.eq(jsonb_array_length(attendance_attention(:'mon1', :'mon1', '40000000-0000-0000-0000-000000000002')->'missing'), 1,
  'A class with no register needs attention');

-- 6. The student page card -------------------------------------------------------------------------------------
select tests.eq(student_attendance('30000000-0000-0000-0000-000000000002', :'mon3') - 'classes' - 'last' - 'streaks',
  '{"total":3,"present":3,"late":0,"absent":0,"checked_in":1}'::jsonb, 'The card counts a student''s marks');
select tests.eq(jsonb_array_length(student_attendance('30000000-0000-0000-0000-000000000002')->'classes'->0->'marks'), 3,
  'The card has a row of marks for each class');
select tests.eq((student_attendance('30000000-0000-0000-0000-000000000002')->'classes'->0->'marks'->0->>'reason'), 'Camera issue',
  'Each mark on the card can show its correction reason');
select tests.eq((student_attendance('30000000-0000-0000-0000-000000000002')->'last'->>'class_date'), :'mon1',
  'The card shows the last class');
select tests.eq(jsonb_array_length(student_attendance('30000000-0000-0000-0000-000000000001')->'streaks'), 1,
  'The card warns about two absences in a row');
select tests.eq((student_attendance('30000000-0000-0000-0000-000000000002', :'mon1')->>'total')::int, 1,
  'The card can show a shorter period');
select tests.eq(jsonb_array_length(student_attendance('30000000-0000-0000-0000-000000000004')->'classes'), 0,
  'A student with no batch has an empty card');
select tests.as('teacher1');
select tests.eq((student_attendance('30000000-0000-0000-0000-000000000002')->>'total')::int, 3, 'A teacher sees their own student''s card');
select tests.as('teacher2');
select tests.throws($$select student_attendance('30000000-0000-0000-0000-000000000002')$$, 'Not allowed',
  'A teacher can''t see another teacher''s student');

-- 7. Nobody else -----------------------------------------------------------------------------------------------
select tests.as('family');
select tests.throws(format($$select attendance_summary(%L, %L)$$, :'mon3', :'mon1'), 'Not allowed', 'A family login can''t use the Attendance page');
select tests.throws($$select student_attendance('30000000-0000-0000-0000-000000000001')$$, 'Not allowed',
  'A family login can''t open the staff student card');
select tests.as('nobody');
select tests.throws(format($$select attendance_list(%L, %L)$$, :'mon3', :'mon1'), 'Not allowed', 'A login with no role gets nothing');
select tests.as_owner();
select tests.eq((select string_agg(p.proname, ', ' order by p.proname) from pg_proc p
                 where p.pronamespace = 'public'::regnamespace
                   and p.proname in ('attendance_summary', 'attendance_grid', 'attendance_list', 'attendance_corrections',
                                     'attendance_attention', 'student_attendance', 'attendance_rows', 'attendance_missing', 'person_name')
                   and has_function_privilege('anon', p.oid, 'execute')), null,
  'None of the report functions can be used without signing in');
select tests.eq((select string_agg(p.proname, ', ' order by p.proname) from pg_proc p
                 where p.pronamespace = 'public'::regnamespace
                   and p.proname in ('attendance_rows', 'attendance_missing', 'person_name', 'attendance_check')
                   and has_function_privilege('authenticated', p.oid, 'execute')), null,
  'The internal helpers can''t be called directly');
