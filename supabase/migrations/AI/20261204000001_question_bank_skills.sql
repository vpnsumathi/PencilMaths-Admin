-- AI plan, stage 1 step 2: a fixed skill list per subject and year group, and a log of each time the AI reads a worksheet.
-- (Help/AI/01-ai-plan.md, Part 1 "How marks, skills and difficulty are set"; Help/AI/03-skill-list.md.)
--
--  1. skills                 The skills a question can be tagged with, per subject and year group. Started from the
--                            Lesson library's lesson names (start_skill_list), then added to by hand. Never deleted:
--                            a skill no longer wanted is retired, so older questions keep their tag.
--  2. Extra skills           A question has one main skill (question_versions.skill, as before) and up to 3 extra
--                            skills (new column extra_skills), for questions that test more than one thing.
--     Skill check            Once a subject and year group has a skill list, a new or changed question in it can only use
--                            skills from that list, main and extra (a trigger on question_versions). Before it has a
--                            list, any skill text is accepted, as in stage 1 step 1.
--  3. worksheet_ai_reads     One row each time the AI reads a worksheet PDF: which PDF, which model and prompt version,
--                            how many questions came back, tokens used, and the AI's raw answer (kept for checking and
--                            for the evals). Written only by record_worksheet_ai_read.
--  4. Functions              skill_list, can_edit_skills, add_skill, retire_skill, start_skill_list, record_worksheet_ai_read.
--                            save_worksheet_draft (from the question bank script) is replaced to save extra skills;
--                            search_questions_keyword's skill filter and question_skills also count extra skills.
--
-- Who may change the skill list: admins, and teachers with an open batch in that subject and year group (the same
-- people who may approve worksheets). Everyone on the staff can read it; students and families can't.
-- Changes only through the functions (the tables are read-only for signed-in users), like the question bank.
-- Changes only AI objects (from AI/20261110000001_question_bank.sql): one new column on question_versions, and three of its
-- functions replaced. No other table or function changes. Safe to run twice.
-- Kept in supabase/migrations/AI/. Run after AI/20261110000001_question_bank.sql and 20261128000001_mark_checks.sql.
-- Run on Staging first; on Production at go-live (only if the AI branch is merged).

-- Lesson library lessons have an "active" column from 20261125000001_lesson_library_delete.sql; this script needs it.
-- Run-order guard (audit, 8 Dec 2026): a newer AI script (20261210000001_extra_practice.sql) replaces functions made here. Running this
-- older script after it would quietly put the old versions back, so it stops instead (nothing is changed).
do $$
begin
  if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'worksheet_versions' and column_name = 'kind') then
    raise exception 'Stop: the newer AI script 20261210000001_extra_practice.sql has already run on this database. Running this older script again would undo it.';
  end if;
end $$;

do $$
begin
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'lessons' and column_name = 'active') then
    raise exception 'Run 20261125000001_lesson_library_delete.sql first.';
  end if;
end $$;

-- 1. Skill list ----------------------------------------------------------------------------------------------
create table if not exists skills (
  id uuid primary key default gen_random_uuid(),
  subject_id text not null references subjects(id),
  year_group smallint not null check (year_group between 1 and 12),
  name text not null check (name = lower(trim(name)) and name <> '' and length(name) <= 80),
  module text,                       -- the Lesson plan module it came from, for grouping (optional)
  active boolean not null default true,
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  retired_at timestamptz,
  unique (subject_id, year_group, name),
  check (active = (retired_at is null))
);
create index if not exists skills_list_idx on skills(subject_id, year_group) where active;

-- Admins, and teachers with an open batch in that subject and year group.
create or replace function can_edit_skills(p_subject text, p_year smallint) returns boolean
language sql stable security definer set search_path = public as $$
  select is_admin() or exists (select 1 from batches b where b.subject_id = p_subject and b.year_group = p_year
                               and b.closed_on is null and b.teacher_id = current_teacher_id())
$$;

alter table skills enable row level security;
drop policy if exists staff_read on skills;
drop policy if exists teacher_read on skills;
create policy staff_read on skills for select to authenticated using ((select is_staff()));
create policy teacher_read on skills for select to authenticated using ((subject_id, year_group) in (
  select b.subject_id, b.year_group from batches b where b.id in (select my_batch_ids())));
revoke all on skills from public, anon, authenticated;
grant select on skills to authenticated;

-- 2. Extra skills and the skill check ------------------------------------------------------------------------
alter table question_versions add column if not exists extra_skills text[] not null default '{}';
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'question_versions_extra_skills_check') then
    alter table question_versions add constraint question_versions_extra_skills_check
      check (cardinality(extra_skills) <= 3 and (skill is not null or cardinality(extra_skills) = 0)
             and not (skill = any(extra_skills)) and array_position(extra_skills, null) is null);
  end if;
end $$;
create index if not exists question_versions_extra_skills_idx on question_versions using gin (extra_skills);

-- The worksheet's subject and year group come from questions -> lesson_homework -> lessons.
create or replace function question_skill_check() returns trigger
language plpgsql security definer set search_path = public as $$
declare subj text; yr smallint; bad text;
begin
  if new.skill is null and cardinality(new.extra_skills) = 0 then return new; end if;
  if tg_op = 'UPDATE' and new.skill is not distinct from old.skill and new.extra_skills = old.extra_skills then return new; end if;
  select l.subject_id, l.year_group into subj, yr
  from questions q join lesson_homework h on h.id = q.lesson_homework_id join lessons l on l.id = h.lesson_id
  where q.id = new.question_id;
  if not exists (select 1 from skills where subject_id = subj and year_group = yr) then return new; end if;
  select x into bad from unnest(array[new.skill] || new.extra_skills) x
  where x is not null and not exists (select 1 from skills s where s.subject_id = subj and s.year_group = yr and s.name = x and s.active)
  limit 1;
  if bad is not null then
    raise exception 'The skill "%" is not on the skill list for this subject and year group. Add it to the list first, or choose one from the list.', bad;
  end if;
  return new;
end $$;
drop trigger if exists question_skill_check on question_versions;
create trigger question_skill_check before insert or update of skill, extra_skills on question_versions
  for each row execute function question_skill_check();

-- 3. AI read log ---------------------------------------------------------------------------------------------
create table if not exists worksheet_ai_reads (
  id uuid primary key default gen_random_uuid(),
  lesson_homework_id uuid not null references lesson_homework(id) on delete cascade,
  worksheet_version_id uuid references worksheet_versions(id) on delete set null,  -- the draft it filled (empty if discarded)
  drive_file_id text not null,       -- the exact PDF that was read
  model text not null,
  prompt_version text not null,
  status text not null check (status in ('ok', 'refused', 'failed')),
  questions integer not null default 0 check (questions >= 0),
  input_tokens integer,
  output_tokens integer,
  seconds numeric(6,1),
  raw jsonb,                         -- the AI's answer as it came back
  error text,
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create index if not exists worksheet_ai_reads_worksheet_idx on worksheet_ai_reads(lesson_homework_id, created_at desc);

alter table worksheet_ai_reads enable row level security;
drop policy if exists staff_read on worksheet_ai_reads;
drop policy if exists teacher_read on worksheet_ai_reads;
create policy staff_read on worksheet_ai_reads for select to authenticated using ((select is_staff()));
create policy teacher_read on worksheet_ai_reads for select to authenticated using (lesson_homework_id in
  (select h.id from lesson_homework h where h.lesson_id in (select my_lesson_ids())));
revoke all on worksheet_ai_reads from public, anon, authenticated;
grant select on worksheet_ai_reads to authenticated;

-- 4. Functions -----------------------------------------------------------------------------------------------

-- The active skills of a subject and year group, with how many questions use each, as main or extra skill (any version,
-- draft or approved). For the Skill list page, the skill box and the AI.
create or replace function skill_list(p_subject text, p_year smallint)
returns table (id uuid, name text, module text, questions bigint)
language sql stable security invoker set search_path = public as $$
  select s.id, s.name, s.module,
         (select count(distinct qv.question_id) from question_versions qv
          join questions q on q.id = qv.question_id join lesson_homework h on h.id = q.lesson_homework_id
          join lessons l on l.id = h.lesson_id
          where (qv.skill = s.name or s.name = any(qv.extra_skills)) and l.subject_id = s.subject_id and l.year_group = s.year_group)
  from skills s where s.subject_id = p_subject and s.year_group = p_year and s.active
  order by s.module nulls last, s.name
$$;

-- Add one skill (or bring a retired one back). Returns its id.
create or replace function add_skill(p_subject text, p_year smallint, p_name text, p_module text default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare clean text := lower(regexp_replace(trim(coalesce(p_name, '')), '\s+', ' ', 'g')); sid uuid;
begin
  if not can_edit_skills(p_subject, p_year) then raise exception 'Not allowed'; end if;
  if clean = '' then raise exception 'Type the skill''s name.'; end if;
  if length(clean) > 80 then raise exception 'Keep the skill''s name under 80 characters.'; end if;
  insert into skills (subject_id, year_group, name, module)
  values (p_subject, p_year, clean, nullif(trim(p_module), ''))
  on conflict (subject_id, year_group, name) do update set active = true, retired_at = null
  returning id into sid;
  return sid;
end $$;

-- Retire a skill: it is no longer offered, but questions already tagged with it keep the tag.
create or replace function retire_skill(p_skill uuid) returns void
language plpgsql security definer set search_path = public as $$
declare s skills;
begin
  select * into s from skills where id = p_skill for update;
  if not found then raise exception 'Skill not found.'; end if;
  if not can_edit_skills(s.subject_id, s.year_group) then raise exception 'Not allowed'; end if;
  update skills set active = false, retired_at = now() where id = s.id and active;
end $$;

-- Start a subject and year group's skill list from its Lesson library lessons: one skill per lesson name, grouped by
-- module (e.g. "Place value" in module "Number"). Lessons removed from the plan are left out. Skills already on the
-- list are kept as they are. Returns how many were added.
create or replace function start_skill_list(p_subject text, p_year smallint) returns integer
language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  if not can_edit_skills(p_subject, p_year) then raise exception 'Not allowed'; end if;
  insert into skills (subject_id, year_group, name, module)
  select distinct on (lower(regexp_replace(trim(l.name), '\s+', ' ', 'g')))
         p_subject, p_year, lower(regexp_replace(trim(l.name), '\s+', ' ', 'g')), l.module
  from lessons l
  where l.subject_id = p_subject and l.year_group = p_year and l.active and trim(l.name) <> ''
    and length(trim(l.name)) <= 80
  order by lower(regexp_replace(trim(l.name), '\s+', ' ', 'g')), l.term, l.position
  on conflict (subject_id, year_group, name) do nothing;
  get diagnostics n = row_count;
  return n;
end $$;

-- Log one AI read of a worksheet (called by the app right after the AI answers, or fails).
-- p = { lesson_homework_id, worksheet_version_id?, drive_file_id, model, prompt_version, status, questions?,
--       input_tokens?, output_tokens?, seconds?, raw?, error? }
create or replace function record_worksheet_ai_read(p jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare hw uuid := (p->>'lesson_homework_id')::uuid; rid uuid;
begin
  if not can_review_worksheet(hw) then raise exception 'Not allowed'; end if;
  insert into worksheet_ai_reads (lesson_homework_id, worksheet_version_id, drive_file_id, model, prompt_version, status,
                                  questions, input_tokens, output_tokens, seconds, raw, error)
  values (hw, nullif(p->>'worksheet_version_id', '')::uuid, p->>'drive_file_id', p->>'model', p->>'prompt_version',
          p->>'status', coalesce((p->>'questions')::integer, 0), (p->>'input_tokens')::integer,
          (p->>'output_tokens')::integer, (p->>'seconds')::numeric, p->'raw', left(p->>'error', 2000))
  returning id into rid;
  return rid;
end $$;


-- 5. Question bank functions, replaced to handle extra skills -----------------------------------------------
-- Same as in AI/20261110000001_question_bank.sql, plus: each question may carry "extra_skills": ["..."] (up to 3),
-- saved tidied, and an unchanged question must also have the same extra skills to keep its version.
create or replace function save_worksheet_draft(p_version uuid, p_questions jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v worksheet_versions;
  item jsonb;
  pos integer := 0;
  qid uuid;
  cur question_versions;
  qvid uuid;
  skill_text text;
  extras text[];
  links jsonb := '[]';
begin
  select * into v from worksheet_versions where id = p_version for update;
  if not found then raise exception 'Worksheet version not found.'; end if;
  if not can_review_worksheet(v.lesson_homework_id) then raise exception 'Not allowed'; end if;
  if v.status <> 'draft' then raise exception 'Only a draft can be changed. Start a new version.'; end if;
  if jsonb_typeof(coalesce(p_questions, 'null')) <> 'array' then raise exception 'The question list is missing.'; end if;
  select x->>'label' into skill_text from jsonb_array_elements(p_questions) with ordinality e(x, i)
  group by x->>'label' having count(*) > 1 limit 1;
  if skill_text is not null then raise exception 'Two questions have the same label (%).', skill_text; end if;
  if exists (select 1 from jsonb_array_elements(p_questions) x where nullif(x->>'question_id', '') is not null
             group by x->>'question_id' having count(*) > 1) then
    raise exception 'The same question is in the list twice.';
  end if;

  for item in select value from jsonb_array_elements(p_questions) loop
    pos := pos + 1;
    qid := nullif(item->>'question_id', '')::uuid;
    skill_text := nullif(lower(regexp_replace(trim(coalesce(item->>'skill', '')), '\s+', ' ', 'g')), '');
    -- Extra skills: tidied the same way, repeats and the main skill left out, in the order given.
    select coalesce(array_agg(x order by i), '{}') into extras from (
      select x, min(i) as i from (
        select lower(regexp_replace(trim(e), '\s+', ' ', 'g')) as x, i
        from jsonb_array_elements_text(case when jsonb_typeof(item->'extra_skills') = 'array' then item->'extra_skills' else '[]' end)
             with ordinality t(e, i)) y
      where x <> '' and x is distinct from skill_text group by x) z;
    if cardinality(extras) > 0 and skill_text is null then
      raise exception 'Question %: choose the main skill before adding extra skills.', pos;
    end if;
    if cardinality(extras) > 3 then raise exception 'Question %: at most 3 extra skills.', pos; end if;

    if qid is null then
      insert into questions (lesson_homework_id) values (v.lesson_homework_id) returning id into qid;
      cur := null;
    else
      if not exists (select 1 from questions where id = qid and lesson_homework_id = v.lesson_homework_id) then
        raise exception 'Question % belongs to a different worksheet.', pos;
      end if;
      -- The version of this question the draft has now, otherwise its newest version.
      select qv.* into cur from question_versions qv
      left join worksheet_version_questions l on l.question_version_id = qv.id and l.worksheet_version_id = v.id
      where qv.question_id = qid order by (l.worksheet_version_id is not null) desc, qv.version_no desc limit 1;
    end if;

    if cur.id is not null
       and cur.text = trim(item->>'text')
       and cur.answer_type = item->>'answer_type'
       and cur.answer = coalesce(item->'answer', '{}')
       and cur.accepted_forms = coalesce((select array_agg(trim(f)) from jsonb_array_elements_text(item->'accepted_forms') f where trim(f) <> ''), '{}')
       and cur.marks = coalesce((item->>'marks')::smallint, 1)
       and cur.marking_notes is not distinct from nullif(trim(item->>'marking_notes'), '')
       and cur.skill is not distinct from skill_text
       and cur.extra_skills = extras
       and cur.difficulty is not distinct from (item->>'difficulty')::smallint then
      qvid := cur.id;                                    -- unchanged
    elsif cur.id is not null and not exists (
            select 1 from worksheet_version_questions l join worksheet_versions w on w.id = l.worksheet_version_id
            where l.question_version_id = cur.id and w.id <> v.id) then
      update question_versions                           -- only this draft uses it: change it in place
      set text = trim(item->>'text'), answer_type = item->>'answer_type', answer = coalesce(item->'answer', '{}'),
          accepted_forms = coalesce((select array_agg(trim(f)) from jsonb_array_elements_text(item->'accepted_forms') f where trim(f) <> ''), '{}'),
          marks = coalesce((item->>'marks')::smallint, 1), marking_notes = nullif(trim(item->>'marking_notes'), ''),
          skill = skill_text, extra_skills = extras, difficulty = (item->>'difficulty')::smallint
      where id = cur.id;
      qvid := cur.id;
    else
      insert into question_versions (question_id, version_no, text, answer_type, answer, accepted_forms, marks,
                                     marking_notes, skill, extra_skills, difficulty)
      values (qid, coalesce((select max(version_no) from question_versions where question_id = qid), 0) + 1,
              trim(item->>'text'), item->>'answer_type', coalesce(item->'answer', '{}'),
              coalesce((select array_agg(trim(f)) from jsonb_array_elements_text(item->'accepted_forms') f where trim(f) <> ''), '{}'),
              coalesce((item->>'marks')::smallint, 1), nullif(trim(item->>'marking_notes'), ''),
              skill_text, extras, (item->>'difficulty')::smallint)
      returning id into qvid;
    end if;

    links := links || jsonb_build_object('qv', qvid, 'position', pos, 'label', trim(coalesce(item->>'label', pos::text)));
  end loop;

  delete from worksheet_version_questions where worksheet_version_id = v.id;
  insert into worksheet_version_questions (worksheet_version_id, question_version_id, position, label)
  select v.id, (x->>'qv')::uuid, (x->>'position')::smallint, x->>'label' from jsonb_array_elements(links) x;

  -- Tidy up: question versions (and new questions) that were only in this draft and have just been removed.
  delete from question_versions qv using questions q
  where q.id = qv.question_id and q.lesson_homework_id = v.lesson_homework_id
    and not exists (select 1 from worksheet_version_questions l where l.question_version_id = qv.id);
  delete from questions q where q.lesson_homework_id = v.lesson_homework_id
    and not exists (select 1 from question_versions qv where qv.question_id = q.id);

  insert into worksheet_events (lesson_homework_id, worksheet_version_id, version_no, action, details)
  values (v.lesson_homework_id, v.id, v.version_no, 'saved', jsonb_build_object('questions', pos));

  return jsonb_build_object('questions', pos, 'total_marks',
    (select coalesce(sum(qv.marks), 0) from worksheet_version_questions l join question_versions qv on qv.id = l.question_version_id
     where l.worksheet_version_id = v.id));
end $$;

-- Keyword search: the skill filter also finds questions where it is an extra skill.
create or replace function search_questions_keyword(
  p_query text, p_subject text default null, p_year smallint default null, p_skill text default null,
  p_difficulty smallint default null, p_limit integer default 5)
returns table (question_id uuid, question_version_id uuid, label text, text text, skill text, difficulty smallint,
               marks smallint, answer_type text, homework_code text, lesson_code text, lesson_name text, rank real)
language sql stable security invoker set search_path = public as $$
  with q as (select case when length(trim(coalesce(p_query, ''))) > 0 then websearch_to_tsquery('english', p_query) end as tsq)
  select qv.question_id, qv.id, l.label, qv.text, qv.skill, qv.difficulty, qv.marks, qv.answer_type,
         h.code, ls.code, ls.name,
         case when q.tsq is null then 0
              else ts_rank_cd(qv.search, q.tsq) + 0.5 * ts_rank_cd(to_tsvector('english', ls.module || ' ' || ls.name), q.tsq) end::real
  from q, worksheet_versions v
  join lesson_homework h on h.id = v.lesson_homework_id
  join lessons ls on ls.id = h.lesson_id
  join worksheet_version_questions l on l.worksheet_version_id = v.id
  join question_versions qv on qv.id = l.question_version_id
  where v.status = 'approved' and v.drive_file_id is not distinct from h.drive_file_id and v.homework_code = h.code
    and (p_subject is null or ls.subject_id = p_subject)
    and (p_year is null or ls.year_group = p_year)
    and (p_skill is null or qv.skill = lower(trim(p_skill)) or lower(trim(p_skill)) = any(qv.extra_skills))
    and (p_difficulty is null or qv.difficulty = p_difficulty)
    and (q.tsq is null or qv.search @@ q.tsq or to_tsvector('english', ls.module || ' ' || ls.name) @@ q.tsq)
  order by 12 desc, ls.year_group, ls.term, ls.position, h.slot, l.position
  limit least(greatest(coalesce(p_limit, 5), 1), 50)
$$;

-- The skills already in use, for the skill box's suggestions (keeps spellings consistent).
create or replace function question_skills(p_subject text default null) returns table (skill text, questions bigint)
language sql stable security invoker set search_path = public as $$
  select x.skill, count(distinct qv.question_id) from question_versions qv
  cross join lateral unnest(array[qv.skill] || qv.extra_skills) x(skill)
  join questions q on q.id = qv.question_id
  join lesson_homework h on h.id = q.lesson_homework_id
  join lessons ls on ls.id = h.lesson_id
  where x.skill is not null and (p_subject is null or ls.subject_id = p_subject)
  group by x.skill order by x.skill
$$;


revoke execute on function can_edit_skills(text, smallint), skill_list(text, smallint), add_skill(text, smallint, text, text),
  retire_skill(uuid), start_skill_list(text, smallint), record_worksheet_ai_read(jsonb), question_skill_check() from public, anon;
grant execute on function can_edit_skills(text, smallint), skill_list(text, smallint), add_skill(text, smallint, text, text),
  retire_skill(uuid), start_skill_list(text, smallint), record_worksheet_ai_read(jsonb) to authenticated;
