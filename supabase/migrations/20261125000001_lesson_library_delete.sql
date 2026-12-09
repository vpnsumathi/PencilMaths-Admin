-- Lesson library: admins can delete a lesson, one homework code, one worksheet, or a whole subject + year plan
-- (guide 14, section 13). Run after 20261124000001_homework_tracker_teachers.sql. Staging first; Production at
-- go-live. Safe to run twice. Undo: drop the functions below and run import_lessons from
-- 20261119000001_lesson_tracker.sql again.
--
-- The rule: history wins. Something can be deleted only while no class has used it. "Used" means any of:
--   - a class has started or completed the lesson (batch_lessons In progress or Completed; a lesson moved back to
--     Not started has no history and doesn't count),
--   - one of its homework codes has been sent to a class (homework_sheets.lesson_homework_id), open or closed,
--   - a class note is about the lesson (class_notes.lesson_id),
--   - a Lesson Tracker has the lesson in its saved dates (batch_class_dates.lesson_ids; the Dashboard's
--     "Lesson Tracker behind" and the student home page read those ids, so a deleted one would stay behind forever),
--   - the AI question bank has worked on one of its worksheets (only where supabase/migrations/AI has run).
-- A used lesson stays. To take it out of the plan, leave it out of the spreadsheet and import again: it shows as
-- "Removed from the plan" and keeps its history (unchanged).
--
-- A worksheet can always be taken off a homework code: homework already sent keeps its own copy of the link
-- (file_links), so it still opens. The Drive file itself is only binned when nothing else points at it.
-- Every function returns `bin`: the Drive file ids that nothing points at any more, for the app to move to the
-- Google Drive bin (recoverable there for 30 days). Nothing here talks to Google.
--
-- Importing again now also: removes a homework code whose cell was emptied (if it was never sent), and keeps a
-- sent code instead of renaming it (renaming made the Homework Tracker and "already sent" show the new code for
-- homework that went out under the old one). Both are listed in the import's message.
--
-- Locks: each delete locks the homework rows, then the lesson rows, before it checks anything, in the same order
-- that Mark completed takes them. A Mark completed or Start running at the same moment either finishes first
-- (and the delete then sees it and refuses) or waits and then fails cleanly with nothing sent.

-- 1. Indexes for the checks above and for the database's own clean-up when a lesson or homework code goes.
create index if not exists homework_sheets_lesson_homework_idx on homework_sheets(lesson_homework_id) where lesson_homework_id is not null;
create index if not exists batch_lessons_lesson_idx on batch_lessons(lesson_id);

-- 2. Question bank work per homework code (0 where the AI scripts haven't run). Read with full rights so the
--    count never depends on who is asking; admins only.
create or replace function lesson_question_bank_counts(p_homework uuid[])
returns table (homework_id uuid, n int)
language plpgsql stable security definer set search_path = public as $$
declare
  parts text[] := '{}';
  t text;
begin
  if not (select is_admin()) then raise exception 'Only admins can do this.'; end if;
  foreach t in array array['worksheet_versions', 'questions'] loop
    if to_regclass('public.' || t) is not null then
      parts := parts || format('select lesson_homework_id from public.%I where lesson_homework_id = any($1)', t);
    end if;
  end loop;
  if cardinality(parts) = 0 then return; end if;
  return query execute format('select lesson_homework_id, count(*)::int from (%s) x group by 1', array_to_string(parts, ' union all '))
    using p_homework;
end $$;

-- 3. What uses each lesson. One row per lesson asked about (that still exists).
--    progress  [{batch_id, code, status, closed}]                     classes that started or completed it
--    homework  [{homework_id, code, slot, has_file, sent: [{batch_id, code}], question_bank}]   every Hw-1/2/3
--    notes     [{batch_id, code, notes}]  (batch_id null = personal notes)
--    trackers  [{batch_id, code}]                                     Lesson Trackers with it in their dates
--    used      true when any of the above stops a delete
create or replace function lesson_usage(p_lessons uuid[])
returns table (lesson_id uuid, progress jsonb, homework jsonb, notes jsonb, trackers jsonb, used boolean)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if not (select is_admin()) then raise exception 'Only admins can do this.'; end if;
  return query
  with ls as (select l.id from lessons l where l.id = any(p_lessons)),
  hw as (select lh.id, lh.lesson_id, lh.code, lh.slot, lh.drive_file_id is not null as has_file
         from lesson_homework lh where lh.lesson_id in (select id from ls)),
  qb as (select * from lesson_question_bank_counts(array(select id from hw))),
  sent as (select s.lesson_homework_id, jsonb_agg(jsonb_build_object('batch_id', b.id, 'code', b.code) order by b.code) as batches
           from homework_sheets s join batches b on b.id = s.batch_id
           where s.lesson_homework_id in (select id from hw) group by s.lesson_homework_id),
  hw_out as (select hw.lesson_id,
                    jsonb_agg(jsonb_build_object('homework_id', hw.id, 'code', hw.code, 'slot', hw.slot, 'has_file', hw.has_file,
                                                 'sent', coalesce(sent.batches, '[]'::jsonb), 'question_bank', coalesce(qb.n, 0))
                              order by hw.slot) as items,
                    bool_or(sent.batches is not null or coalesce(qb.n, 0) > 0) as used
             from hw left join sent on sent.lesson_homework_id = hw.id left join qb on qb.homework_id = hw.id
             group by hw.lesson_id),
  prog as (select bl.lesson_id, jsonb_agg(jsonb_build_object('batch_id', b.id, 'code', b.code, 'status', bl.status,
                                                             'closed', b.closed_on is not null) order by b.code) as items
           from batch_lessons bl join batches b on b.id = bl.batch_id
           where bl.lesson_id in (select id from ls) and bl.status <> 'not_started' group by bl.lesson_id),
  nts as (select x.lesson_id, jsonb_agg(jsonb_build_object('batch_id', x.batch_id, 'code', x.code, 'notes', x.n) order by x.code nulls last) as items
          from (select cn.lesson_id, cn.batch_id, b.code, count(*)::int as n
                from class_notes cn left join batches b on b.id = cn.batch_id
                where cn.lesson_id in (select id from ls) group by 1, 2, 3) x
          group by x.lesson_id),
  trk as (select x.id as lesson_id, jsonb_agg(jsonb_build_object('batch_id', x.batch_id, 'code', x.code) order by x.code) as items
          from (select distinct u.id, d.batch_id, b.code
                from batch_class_dates d join batches b on b.id = d.batch_id
                cross join unnest(d.lesson_ids) u(id)
                where u.id in (select id from ls)) x
          group by x.id)
  select ls.id,
         coalesce(prog.items, '[]'::jsonb), coalesce(hw_out.items, '[]'::jsonb),
         coalesce(nts.items, '[]'::jsonb), coalesce(trk.items, '[]'::jsonb),
         prog.items is not null or coalesce(hw_out.used, false) or nts.items is not null or trk.items is not null
  from ls
  left join prog on prog.lesson_id = ls.id
  left join hw_out on hw_out.lesson_id = ls.id
  left join nts on nts.lesson_id = ls.id
  left join trk on trk.lesson_id = ls.id;
end $$;

-- 4. Of these Drive files, the ones nothing points at any more: no homework file link (sent homework, hand-ins,
--    corrected sheets) and no Lesson library worksheet. Call it after the change, in the same transaction.
create or replace function lesson_files_unused(p_files text[])
returns text[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(distinct f), '{}')
  from unnest(p_files) f
  where (select is_admin()) and f is not null
    and not exists (select 1 from file_links fl where fl.external_id = f)
    and not exists (select 1 from lesson_homework lh where lh.drive_file_id = f)
$$;

-- 5. Delete one lesson with its homework codes. Refuses (deleted false, with the usage) when it is used.
create or replace function delete_lesson(p_lesson uuid) returns jsonb
language plpgsql security invoker set search_path = public as $$
declare
  l record;
  u record;
  files text[];
begin
  if not (select is_admin()) then raise exception 'Only admins can delete lessons.'; end if;
  perform 1 from lesson_homework where lesson_id = p_lesson order by id for update;
  select id, code, name, subject_id, year_group, term into l from lessons where id = p_lesson for update;
  if not found then return jsonb_build_object('deleted', false, 'missing', true); end if;

  select * into u from lesson_usage(array[p_lesson]);
  if u.used then
    return jsonb_build_object('deleted', false, 'code', l.code, 'usage', to_jsonb(u));
  end if;
  select coalesce(array_agg(drive_file_id) filter (where drive_file_id is not null), '{}') into files
  from lesson_homework where lesson_id = p_lesson;
  delete from lessons where id = p_lesson;  -- its homework codes and any Not started rows go with it
  return jsonb_build_object('deleted', true, 'code', l.code, 'name', l.name, 'subject_id', l.subject_id,
                            'year_group', l.year_group, 'term', l.term, 'bin', to_jsonb(lesson_files_unused(files)));
end $$;

-- 6. Delete one homework code (Hw-1, Hw-2 or Hw-3 of a lesson). Refuses when it was sent or has question bank work.
create or replace function delete_lesson_homework(p_homework uuid) returns jsonb
language plpgsql security invoker set search_path = public as $$
declare
  h record;
  sent text[];
  qb int;
begin
  if not (select is_admin()) then raise exception 'Only admins can delete homework codes.'; end if;
  select lh.id, lh.lesson_id, lh.code, lh.slot, lh.drive_file_id, l.code as lesson_code into h
  from lesson_homework lh join lessons l on l.id = lh.lesson_id where lh.id = p_homework for update of lh;
  if not found then return jsonb_build_object('deleted', false, 'missing', true); end if;

  select coalesce(array_agg(b.code order by b.code), '{}') into sent
  from homework_sheets s join batches b on b.id = s.batch_id where s.lesson_homework_id = p_homework;
  select coalesce(sum(n), 0) into qb from lesson_question_bank_counts(array[p_homework]);
  if cardinality(sent) > 0 or qb > 0 then
    return jsonb_build_object('deleted', false, 'lesson_id', h.lesson_id, 'code', h.code, 'sent', to_jsonb(sent), 'question_bank', qb);
  end if;
  delete from lesson_homework where id = p_homework;
  return jsonb_build_object('deleted', true, 'lesson_id', h.lesson_id, 'code', h.code, 'slot', h.slot,
                            'lesson_code', h.lesson_code, 'bin', to_jsonb(lesson_files_unused(array[h.drive_file_id])));
end $$;

-- 7. Take the worksheet off a homework code. Always allowed: homework already sent keeps its own link to the file,
--    so the file is only binned when nothing else points at it (kept_in_drive says it stayed).
create or replace function remove_lesson_worksheet(p_homework uuid) returns jsonb
language plpgsql security invoker set search_path = public as $$
declare
  h record;
  bin text[];
begin
  if not (select is_admin()) then raise exception 'Only admins can remove worksheets.'; end if;
  select id, lesson_id, code, drive_file_id, url into h from lesson_homework where id = p_homework for update;
  if not found then return jsonb_build_object('removed', false, 'missing', true); end if;
  if h.drive_file_id is null and h.url is null then
    return jsonb_build_object('removed', false, 'lesson_id', h.lesson_id, 'code', h.code, 'none', true);
  end if;
  update lesson_homework set drive_file_id = null, url = null, file_name = null, uploaded_at = null where id = p_homework;
  bin := lesson_files_unused(array[h.drive_file_id]);
  return jsonb_build_object('removed', true, 'lesson_id', h.lesson_id, 'code', h.code, 'bin', to_jsonb(bin),
                            'kept_in_drive', h.drive_file_id is not null and cardinality(bin) = 0);
end $$;

-- 8. Delete a whole subject + year plan (every term). All or nothing: refuses when any lesson in it is used,
--    and says how many and which classes.
create or replace function delete_lesson_plan(p_subject text, p_year smallint) returns jsonb
language plpgsql security invoker set search_path = public as $$
declare
  ids uuid[];
  used_ids uuid[];
  batches text[];
  files text[];
  n_hw int;
begin
  if not (select is_admin()) then raise exception 'Only admins can delete a lesson plan.'; end if;
  perform 1 from lesson_homework lh join lessons l on l.id = lh.lesson_id
  where l.subject_id = p_subject and l.year_group = p_year order by lh.id for update of lh;
  perform 1 from lessons where subject_id = p_subject and year_group = p_year order by id for update;
  select coalesce(array_agg(id), '{}') into ids from lessons where subject_id = p_subject and year_group = p_year;
  if cardinality(ids) = 0 then return jsonb_build_object('deleted', false, 'missing', true); end if;

  -- The used lessons, and the classes using them (from progress, notes, Lesson Trackers and sent homework).
  with u as (select * from lesson_usage(ids) x where x.used),
  used_by as (
    select p->>'code' as c from u, jsonb_array_elements(u.progress || u.notes || u.trackers) p
    union
    select s->>'code' from u, jsonb_array_elements(u.homework) h, jsonb_array_elements(h->'sent') s)
  select (select coalesce(array_agg(u.lesson_id), '{}') from u),
         (select coalesce(array_agg(c order by c), '{}') from used_by where c is not null)
  into used_ids, batches;
  if cardinality(used_ids) > 0 then
    return jsonb_build_object('deleted', false, 'lessons', cardinality(ids), 'used', cardinality(used_ids), 'batches', to_jsonb(batches));
  end if;

  select coalesce(array_agg(drive_file_id) filter (where drive_file_id is not null), '{}'), count(*)::int into files, n_hw
  from lesson_homework where lesson_id = any(ids);
  delete from lessons where id = any(ids);
  return jsonb_build_object('deleted', true, 'lessons', cardinality(ids), 'homework', n_hw, 'bin', to_jsonb(lesson_files_unused(files)));
end $$;

-- 9. Import (or re-import) one year's plan, as in 20261119000001_lesson_tracker.sql, with two changes for each
--    Hw-1/2/3 cell of a lesson in the spreadsheet:
--    - an emptied cell removes that homework code, unless it was sent or has question bank work (then it stays,
--      listed in `kept`);
--    - a changed code renames the homework code only if it was never sent; a sent one keeps its code (listed in
--      `kept`), because the homework that went out was that code.
--    Worksheets that lose their homework code this way are returned in `bin` (if nothing else points at them).
create or replace function import_lessons(p_subject text, p_year smallint, p_lessons jsonb) returns jsonb
language plpgsql security invoker set search_path = public as $$
declare
  l jsonb;
  lid uuid;
  i int;
  hw text;
  cur record;
  in_use boolean;
  added int := 0;
  updated int := 0;
  sheets int := 0;
  removed int := 0;
  dropped int := 0;
  codes text[] := '{}';
  kept text[] := '{}';
  files text[] := '{}';
begin
  if not (select is_admin()) then raise exception 'Not allowed'; end if;
  for l in select * from jsonb_array_elements(p_lessons) loop
    if exists (select 1 from lessons where code = l->>'code') then updated := updated + 1; else added := added + 1; end if;
    codes := codes || (l->>'code');
    insert into lessons (subject_id, year_group, term, module, code, name, position, class_no, active)
    values (p_subject, p_year, (l->>'term')::smallint, l->>'module', l->>'code', l->>'name', (l->>'position')::smallint,
            nullif(l->>'class_no', '')::smallint, true)
    on conflict (code) do update
      set subject_id = excluded.subject_id, year_group = excluded.year_group, term = excluded.term,
          module = excluded.module, name = excluded.name, position = excluded.position,
          class_no = excluded.class_no, active = true
    returning id into lid;

    for i in 1..3 loop
      hw := nullif(trim(l->'homework'->>(i - 1)), '');
      select id, code, drive_file_id into cur from lesson_homework where lesson_id = lid and slot = i for update;
      in_use := cur.id is not null and (
        exists (select 1 from homework_sheets s where s.lesson_homework_id = cur.id)
        or exists (select 1 from lesson_question_bank_counts(array[cur.id])));
      if hw is null then
        if cur.id is null then continue; end if;
        if in_use then
          kept := kept || format('%s (Hw-%s of %s, cell now empty)', cur.code, i, l->>'code');
        else
          delete from lesson_homework where id = cur.id;
          dropped := dropped + 1;
          files := files || cur.drive_file_id;
        end if;
        continue;
      end if;
      sheets := sheets + 1;
      if cur.id is null then
        insert into lesson_homework (lesson_id, slot, code) values (lid, i, hw);
      elsif cur.code = hw then
        null;  -- unchanged: keeps its worksheet
      elsif in_use then
        kept := kept || format('%s (Hw-%s of %s, spreadsheet now says %s)', cur.code, i, l->>'code', hw);
      else
        update lesson_homework set code = hw, drive_file_id = null, url = null, file_name = null, uploaded_at = null
        where id = cur.id;
        files := files || cur.drive_file_id;
      end if;
    end loop;
  end loop;

  update lessons set active = false
  where subject_id = p_subject and year_group = p_year and active and not (code = any(codes));
  get diagnostics removed = row_count;
  return jsonb_build_object('added', added, 'updated', updated, 'sheets', sheets, 'removed', removed,
                            'dropped', dropped, 'kept', to_jsonb(kept), 'bin', to_jsonb(lesson_files_unused(files)));
end $$;

-- 10. Settings and who may call them.
alter function lesson_question_bank_counts(uuid[]) set jit = off;
alter function lesson_usage(uuid[]) set jit = off;
alter function delete_lesson_plan(text, smallint) set jit = off;
revoke execute on function lesson_question_bank_counts(uuid[]), lesson_usage(uuid[]), lesson_files_unused(text[]),
  delete_lesson(uuid), delete_lesson_homework(uuid), remove_lesson_worksheet(uuid), delete_lesson_plan(text, smallint),
  import_lessons(text, smallint, jsonb)
  from public, anon;
grant execute on function lesson_question_bank_counts(uuid[]), lesson_usage(uuid[]), lesson_files_unused(text[]),
  delete_lesson(uuid), delete_lesson_homework(uuid), remove_lesson_worksheet(uuid), delete_lesson_plan(text, smallint),
  import_lessons(text, smallint, jsonb)
  to authenticated;
