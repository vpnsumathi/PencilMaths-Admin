-- Checks on the database as a whole, so a new migration can't quietly break the safety rules.
-- Each check lists what is wrong (by name) when it fails.

select tests.as_owner();

select tests.eq((select string_agg(relname, ', ' order by relname) from pg_class
                 where relnamespace = 'public'::regnamespace and relkind = 'r' and not relrowsecurity), null,
  'Every table has row-level security switched on');

select tests.eq((select string_agg(p.proname, ', ' order by p.proname) from pg_proc p
                 where p.pronamespace = 'public'::regnamespace and p.prosecdef
                   and not exists (select 1 from unnest(coalesce(p.proconfig, '{}')) c where c like 'search_path=%')), null,
  'Every function that runs with full rights fixes its search_path');

select tests.eq((select string_agg(relname, ', ' order by relname) from pg_class
                 where relnamespace = 'public'::regnamespace and relkind = 'v'
                   and not coalesce(reloptions @> array['security_invoker=true'], false)), null,
  'Every view follows the signed-in person''s rules (security_invoker)');

select tests.eq((select string_agg(tablename || '.' || policyname, ', ' order by 1) from pg_policies
                 where schemaname = 'public' and (qual in ('is_staff()', 'is_admin()') or with_check in ('is_staff()', 'is_admin()'))), null,
  'Staff rules are written (select is_staff()), so they run once per query (guide 18)');

select tests.eq((select string_agg(tablename || '.' || policyname, ', ' order by 1) from pg_policies
                 where schemaname = 'public' and tablename <> 'attendance'
                   and (coalesce(qual, '') || coalesce(with_check, '')) like '%teaches\_%'), null,
  'Teacher rules use the my_…_ids() lists, not a teaches_…() call on every row (guide 18)');

-- 29 from guide 15 and 2 from the Lesson Tracker (guide 14), plus 5 from the AI question bank script and 2 from the AI skill
-- list script and 1 from the AI revision packs script (supabase/migrations/AI) where present, so this check passes on the
-- staging branch (no AI scripts) and on ai/question-bank alike.
select tests.eq((select count(*) from pg_policies where schemaname = 'public' and policyname like 'teacher\_%'),
  31::bigint + case when to_regclass('public.question_versions') is not null then 5 else 0 end
             + case when to_regclass('public.skills') is not null then 2 else 0 end
             + case when to_regclass('public.revision_packs') is not null then 1 else 0 end,
  'There are 31 teacher rules (guide 15 and the Lesson Tracker), plus 5 for the question bank, 2 for its skill list and 1 for revision packs when those scripts have run');

select tests.eq((select string_agg(c, ', ' order by c) from unnest(array['date_of_birth', 'handin_code']) c
                 where has_column_privilege('authenticated', 'public.students', c, 'select')), null,
  'Dates of birth and hand-in codes are hidden from everyone signed in');

select tests.eq((select string_agg(relname, ', ' order by relname) from pg_class c
                 where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and c.relname = 'drive_folders'
                   and (has_table_privilege('authenticated', c.oid, 'select') or has_table_privilege('anon', c.oid, 'select'))), null,
  'Saved Drive folder ids can only be read by the server');

select tests.eq((select string_agg(relname, ', ' order by relname) from pg_class c
                 where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and c.relname = 'drive_file_receipts'
                   and (has_table_privilege('authenticated', c.oid, 'select') or has_table_privilege('authenticated', c.oid, 'insert')
                        or has_table_privilege('anon', c.oid, 'select'))), null,
  'Drive file receipts (guide 32, R1) can only be read and written by the server');

select tests.eq((select string_agg(p.proname, ', ' order by p.proname) from pg_proc p
                 where p.pronamespace = 'public'::regnamespace and p.proname in ('handin_page', 'handin_target')
                   and not has_function_privilege('anon', p.oid, 'execute')), null,
  'The WhatsApp hand-in link page can be used without signing in');
select tests.eq((select string_agg(p.proname, ', ' order by p.proname) from pg_proc p
                 where p.pronamespace = 'public'::regnamespace and p.proname = 'handin_record'
                   and (has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute'))), null,
  'Only the server can record a hand-in');
