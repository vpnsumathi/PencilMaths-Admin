-- Marks and pen marks checked by the database (audit Help/32, R11), for every login, so a mark can't be saved
-- outside the app's own checks:
--   - a homework's maximum mark is at most 100 (more than 0 was already checked);
--   - a mark (and a saved-but-not-sent mark) is from 0 to the homework's maximum, or to 100 when it has none;
--   - a homework's maximum can't be lowered below a mark already given;
--   - the pen marks saved by the marking page (homework_markups.data) have the shape the page writes, at most
--     20,000 marks and 2 MB.
-- Rows saved before this script are not changed or re-checked (NOT VALID); they are checked again only if edited.
-- To see any that break the new rules first, run the query in Help/09, section "Mark checks".
-- Run after 20261127000001_retire_curriculum_topics.sql. Safe to run twice.

-- ---------- Maximum mark: more than 0, at most 100 ----------
alter table homework_sheets drop constraint if exists homework_sheets_max_mark_limit;
alter table homework_sheets add constraint homework_sheets_max_mark_limit check (max_mark <= 100) not valid;

-- ---------- A mark: 0 to the homework's maximum (100 when it has none) ----------
create or replace function check_mark_within_max() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  top numeric;
  -- One function for both tables: homework_results.mark and homework_markups.draft_mark.
  given numeric := (to_jsonb(new) ->> case when tg_table_name = 'homework_markups' then 'draft_mark' else 'mark' end)::numeric;
begin
  if given is null then return new; end if;
  select coalesce(max_mark, 100) into top from homework_sheets where id = new.sheet_id;
  -- Below 0 is refused by the column's own check (homework_results_mark_check).
  if given > coalesce(top, 100) then
    raise exception 'The mark must be from 0 to %.', trim_scale(coalesce(top, 100)) using errcode = '23514';
  end if;
  return new;
end $$;

drop trigger if exists homework_results_mark_check on homework_results;
create trigger homework_results_mark_check before insert or update of mark, sheet_id on homework_results
  for each row execute function check_mark_within_max();
drop trigger if exists homework_markups_mark_check on homework_markups;
create trigger homework_markups_mark_check before insert or update of draft_mark, sheet_id on homework_markups
  for each row execute function check_mark_within_max();

-- Lowering a homework's maximum below a mark already given is refused.
create or replace function check_max_above_marks() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.max_mark is not null and new.max_mark is distinct from old.max_mark and (
       exists (select 1 from homework_results where sheet_id = new.id and mark > new.max_mark)
    or exists (select 1 from homework_markups where sheet_id = new.id and draft_mark > new.max_mark)) then
    raise exception 'A student already has a mark above %. Change that mark first.', trim_scale(new.max_mark) using errcode = '23514';
  end if;
  return new;
end $$;

drop trigger if exists homework_sheets_max_check on homework_sheets;
create trigger homework_sheets_max_check before update of max_mark on homework_sheets
  for each row execute function check_max_above_marks();

-- ---------- Pen marks: the shape the marking page writes ----------
-- { "v": 1, "marks": [ { "t": "pen" | "hl", "p", "c", "w", "pts": [numbers] }
--                     | { "t": "text", "text", "p", "c", "s", "x", "y" } | { "t": "tick" | "cross", "p", "c", "s", "x", "y" } ] }
-- (web/src/app/(portal)/batches/[id]/mark/marks.ts)
create or replace function markup_data_ok(d jsonb) returns boolean
language sql immutable set search_path = public as $$
  -- CASE first, so the array functions below only ever see an array (a refused shape returns false, never an error).
  select case when jsonb_typeof(d) is distinct from 'object' or jsonb_typeof(d->'marks') is distinct from 'array' then false
  else coalesce(d->>'v' = '1'
    and jsonb_array_length(d->'marks') <= 20000
    and octet_length(d::text) <= 2 * 1024 * 1024
    and not exists (
      select 1 from jsonb_array_elements(d->'marks') m
      where jsonb_typeof(m) <> 'object'
         or jsonb_typeof(m->'p') is distinct from 'number'
         or jsonb_typeof(m->'c') is distinct from 'string' or length(m->>'c') > 20
         or case m->>'t'
              when 'pen' then jsonb_typeof(m->'pts') is distinct from 'array' or jsonb_typeof(m->'w') is distinct from 'number'
              when 'hl' then jsonb_typeof(m->'pts') is distinct from 'array' or jsonb_typeof(m->'w') is distinct from 'number'
              when 'text' then jsonb_typeof(m->'text') is distinct from 'string' or length(m->>'text') > 2000
                or jsonb_typeof(m->'x') is distinct from 'number' or jsonb_typeof(m->'y') is distinct from 'number'
              when 'tick' then jsonb_typeof(m->'x') is distinct from 'number' or jsonb_typeof(m->'y') is distinct from 'number'
              when 'cross' then jsonb_typeof(m->'x') is distinct from 'number' or jsonb_typeof(m->'y') is distinct from 'number'
              else true
            end
         or jsonb_path_exists(m, '$.pts[*] ? (@.type() != "number")')
    ), false)
  end
$$;

alter table homework_markups drop constraint if exists homework_markups_data_shape;
alter table homework_markups add constraint homework_markups_data_shape check (markup_data_ok(data)) not valid;
