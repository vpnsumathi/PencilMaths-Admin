-- AI first-pass marking (AI plan Part 2; Help/AI/12-ai-marking.md).
--
-- When a student submits a homework that came from the Lesson library, and that worksheet has an APPROVED question
-- bank version for the PDF it has now, the app can ask the AI to check each question against that answer key:
-- straight after the hand-in, or when a teacher presses "Run AI check" on the marking page. The AI's answer is a
-- draft for the teacher only. Students and families never read homework_ai_checks.
--
-- On the marking page the teacher changes or hides lines, ticks "I have checked these" and presses Save & send.
-- The lines they approved are saved in homework_question_results, and the student sees them (My homework ›
-- Corrected) only once the marked sheet has been sent: a corrected sheet added to file_links releases them (trigger).
--
--   homework_ai_checks          one row per AI run: files checked, worksheet version, model, prompt version, the
--                               checked answer, tokens, time, error. Runs are numbered per student and homework.
--   homework_question_results   what the teacher approved, one row per question.
--   ai_check_start / ai_check_finish   SERVER ONLY (the app's full-rights key). The app checks who is asking first,
--                               through the normal database rules (as the marking page already does).
--   save_question_results       staff and the class's own teacher (same people who can mark).
--   my_homework_feedback        students and family logins: their released lines only.
--
-- Only one run per student and homework can be running at a time, and a running run has a lease (4 minutes): a run
-- that has not finished by then has stopped (for example the server was restarted), and the next start records it
-- as failed ("unclear outcome": the AI may have been asked) before starting again. After a hand-in, a run is only
-- started once for the same files, worksheet version and prompt. At most 10 runs per student and homework.
--
-- Replaces nothing, so it needs no guard against older scripts. Run after AI/20261213000001_question_reports.sql.
-- Staging only (branch ai/question-bank). Safe to run twice. To remove it: Help/AI/12-ai-marking.md, section 9.

-- 0. Needs the extra practice script (worksheet_versions.kind: the answer key is the 'worksheet' set).
do $$
begin
  if not exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'worksheet_versions' and column_name = 'kind') then
    raise exception 'Stop: run AI/20261210000001_extra_practice.sql (and the AI scripts before it) first.';
  end if;
end $$;

-- 1. AI runs ---------------------------------------------------------------------------------------------------------
create table if not exists homework_ai_checks (
  id uuid primary key default gen_random_uuid(),
  sheet_id uuid not null references homework_sheets(id) on delete cascade,
  student_id uuid not null references students(id) on delete cascade,
  run_no integer not null check (run_no >= 1),
  worksheet_version_id uuid references worksheet_versions(id) on delete set null,  -- the answer key used
  file_ids uuid[] not null,                    -- the submitted files checked (file_links ids), oldest first
  status text not null default 'running' check (status in ('running', 'done', 'failed', 'superseded')),
  started_by uuid,                             -- the teacher who pressed Run AI check; empty = after a hand-in
  started_at timestamptz not null default now(),
  locked_until timestamptz,                    -- a run still 'running' after this has stopped
  finished_at timestamptz,
  prompt_version text not null,
  model text,
  result jsonb,                                -- the AI's answer after the app's checks: what the panel shows
  raw jsonb,                                   -- the AI's own answer, for the audit and the evals
  suggested_mark numeric(6,2),
  input_tokens integer,
  output_tokens integer,
  seconds numeric(6,1),
  error text,
  unique (sheet_id, student_id, run_no),
  check ((status = 'running') = (finished_at is null))
);
create unique index if not exists homework_ai_checks_one_running on homework_ai_checks(sheet_id, student_id) where status = 'running';
create index if not exists homework_ai_checks_student_idx on homework_ai_checks(student_id);

-- 2. What the teacher approved -------------------------------------------------------------------------------------
-- source: 'ai' = the AI's line as it was; 'ai_edited' = the teacher changed the verdict, marks or comment.
-- shown false = the teacher hid the line (kept, so edit and removal rates can be counted). A ? (unsure) line can only
-- be kept hidden: the teacher must decide it before the student sees it.
create table if not exists homework_question_results (
  sheet_id uuid not null references homework_sheets(id) on delete cascade,
  student_id uuid not null references students(id) on delete cascade,
  position smallint not null check (position between 1 and 200),
  label text not null check (length(label) between 1 and 20),
  question_version_id uuid references question_versions(id) on delete set null,
  check_id uuid references homework_ai_checks(id) on delete set null,
  verdict text not null check (verdict in ('correct', 'incorrect', 'partly', 'not_answered', 'unsure')),
  marks numeric(5,1) check (marks >= 0),
  max_marks smallint check (max_marks >= 1),
  comment text not null default '' check (length(comment) <= 300),
  skill text,
  source text not null check (source in ('ai', 'ai_edited')),
  shown boolean not null default true,
  saved_by uuid default auth.uid(),
  saved_at timestamptz not null default now(),
  released_at timestamptz,                     -- when the marked sheet was sent: from then on the student sees it
  primary key (sheet_id, student_id, position),
  check (marks is null or max_marks is null or marks <= max_marks),
  check (verdict <> 'unsure' or not shown)
);
create index if not exists homework_question_results_student_idx on homework_question_results(student_id);

-- 3. Who can read: staff, and the class's own teacher (the people who can mark). Writes only through the functions.
-- (Rule names don't start with "teacher_", so the teacher-rule count in test 90 stays the core app's.)
alter table homework_ai_checks enable row level security;
alter table homework_question_results enable row level security;
drop policy if exists staff_read on homework_ai_checks;
drop policy if exists class_teacher_read on homework_ai_checks;
drop policy if exists staff_read on homework_question_results;
drop policy if exists class_teacher_read on homework_question_results;
create policy staff_read on homework_ai_checks for select to authenticated using ((select is_staff()));
create policy class_teacher_read on homework_ai_checks for select to authenticated
  using ((sheet_id, student_id) in (select * from my_sheet_students()));
create policy staff_read on homework_question_results for select to authenticated using ((select is_staff()));
create policy class_teacher_read on homework_question_results for select to authenticated
  using ((sheet_id, student_id) in (select * from my_sheet_students()));
revoke all on homework_ai_checks, homework_question_results from public, anon, authenticated;
grant select on homework_ai_checks, homework_question_results to authenticated;
grant all on homework_ai_checks, homework_question_results to service_role;

-- 4. Starting a run (server only) ----------------------------------------------------------------------------------
-- Returns { status } and, when status is 'started', what the AI needs: the files (Drive ids), the answer key and the
-- homework's details (no names). Other answers: not_found, no_key (not a Lesson library homework, no approved
-- version, or the PDF changed since approval), no_files, busy (a run is going), exists (after a hand-in, these files
-- were already checked), limit (10 runs).
create or replace function ai_check_start(p_sheet uuid, p_student uuid, p_prompt_version text, p_model text,
  p_by uuid default null, p_auto boolean default false)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  hw record; v record; fids uuid[]; files jsonb; qs jsonb; old record; n integer; cid uuid;
begin
  select h.id, h.max_mark, h.lesson_homework_id, b.year_group, s.name as subject into hw
  from homework_sheets h join batches b on b.id = h.batch_id join subjects s on s.id = b.subject_id
  where h.id = p_sheet;
  if hw.id is null then return jsonb_build_object('status', 'not_found'); end if;
  -- One start at a time per student and homework (the hand-in uses the same lock), so two can't both call the AI.
  perform 1 from homework_results where sheet_id = p_sheet and student_id = p_student for update;
  if not found then return jsonb_build_object('status', 'not_found'); end if;

  -- The answer key: the worksheet's approved version, made for the PDF the Lesson library has now.
  select wv.id, wv.homework_code into v
  from worksheet_versions wv join lesson_homework lh on lh.id = wv.lesson_homework_id
  where wv.lesson_homework_id = hw.lesson_homework_id and wv.kind = 'worksheet' and wv.status = 'approved'
    and wv.drive_file_id is not distinct from lh.drive_file_id and wv.homework_code = lh.code;
  if v.id is null then return jsonb_build_object('status', 'no_key'); end if;

  select coalesce(array_agg(f.id order by f.created_at, f.id), '{}'),
         coalesce(jsonb_agg(jsonb_build_object('id', f.id, 'drive_id', f.external_id) order by f.created_at, f.id), '[]')
    into fids, files
  from file_links f
  where f.owner_type = 'homework_submission' and f.owner_id = p_sheet and f.student_id = p_student
    and f.provider = 'google_drive' and f.external_id is not null;
  if cardinality(fids) = 0 then return jsonb_build_object('status', 'no_files'); end if;

  select id, locked_until into old from homework_ai_checks
  where sheet_id = p_sheet and student_id = p_student and status = 'running';
  if old.id is not null then
    if old.locked_until > now() then return jsonb_build_object('status', 'busy', 'check_id', old.id); end if;
    update homework_ai_checks
      set status = 'failed', finished_at = now(), locked_until = null,
          error = 'Stopped before finishing (unclear outcome: the AI may have been asked).'
    where id = old.id;
  end if;

  if p_auto and exists (select 1 from homework_ai_checks
                        where sheet_id = p_sheet and student_id = p_student and file_ids = fids
                          and worksheet_version_id = v.id and prompt_version = p_prompt_version) then
    return jsonb_build_object('status', 'exists');
  end if;
  select coalesce(max(run_no), 0) into n from homework_ai_checks where sheet_id = p_sheet and student_id = p_student;
  if n >= 10 then return jsonb_build_object('status', 'limit'); end if;

  -- The newest run is the current one: an earlier finished run is never shown again.
  update homework_ai_checks set status = 'superseded'
  where sheet_id = p_sheet and student_id = p_student and status = 'done';
  insert into homework_ai_checks (sheet_id, student_id, run_no, worksheet_version_id, file_ids, prompt_version, model,
                                  started_by, locked_until)
  values (p_sheet, p_student, n + 1, v.id, fids, left(p_prompt_version, 40), left(p_model, 80), p_by,
          now() + interval '4 minutes')
  returning id into cid;

  select jsonb_agg(jsonb_build_object(
           'position', x.position, 'label', x.label, 'question_version_id', qv.id, 'text', qv.text,
           'answer_type', qv.answer_type, 'answer', qv.answer, 'accepted_forms', to_jsonb(qv.accepted_forms),
           'marks', qv.marks, 'marking_notes', qv.marking_notes, 'skill', qv.skill) order by x.position)
    into qs
  from worksheet_version_questions x join question_versions qv on qv.id = x.question_version_id
  where x.worksheet_version_id = v.id;

  return jsonb_build_object('status', 'started', 'check_id', cid, 'run_no', n + 1, 'homework_code', v.homework_code,
    'subject', hw.subject, 'year_group', hw.year_group, 'max_mark', hw.max_mark, 'files', files,
    'questions', coalesce(qs, '[]'::jsonb));
end $$;

-- 5. Finishing a run (server only) ---------------------------------------------------------------------------------
-- p = { status: 'done' | 'failed', result?, raw?, suggested_mark?, model?, input_tokens?, output_tokens?, seconds?, error? }
-- Saves what came back whatever happened, but a run only becomes 'done' if it was still running: a run that a newer
-- start already recorded as stopped keeps its result for the audit and is never shown. Returns the run's status.
create or replace function ai_check_finish(p_check uuid, p jsonb) returns text
language plpgsql security definer set search_path = public as $$
declare st text;
begin
  update homework_ai_checks set
    status = case when status <> 'running' then status when p->>'status' = 'done' then 'done' else 'failed' end,
    finished_at = coalesce(finished_at, now()), locked_until = null,
    result = p->'result', raw = p->'raw',
    suggested_mark = nullif(p->>'suggested_mark', '')::numeric,
    model = coalesce(left(nullif(p->>'model', ''), 80), model),
    input_tokens = nullif(p->>'input_tokens', '')::integer,
    output_tokens = nullif(p->>'output_tokens', '')::integer,
    seconds = nullif(p->>'seconds', '')::numeric,
    error = coalesce(left(nullif(trim(p->>'error'), ''), 500), error)
  where id = p_check
  returning status into st;
  if st is null then raise exception 'AI check not found'; end if;
  return st;
end $$;

revoke execute on function ai_check_start(uuid, uuid, text, text, uuid, boolean), ai_check_finish(uuid, jsonb)
  from public, anon, authenticated;
grant execute on function ai_check_start(uuid, uuid, text, text, uuid, boolean), ai_check_finish(uuid, jsonb) to service_role;

-- 6. Saving what the teacher approved ------------------------------------------------------------------------------
-- p_lines = [{ position, verdict, marks, comment, shown }], one per line the teacher keeps (each must be a line of
-- the run p_check). The label, question, skill and marks out of come from the run itself, not from the browser.
-- Replaces the student's earlier lines for this homework; the new lines are shown once the marked sheet is sent.
-- An empty list removes them. Returns how many lines the student will see.
create or replace function save_question_results(p_sheet uuid, p_student uuid, p_check uuid, p_lines jsonb)
returns integer language plpgsql security definer set search_path = public as $$
declare c record; l jsonb; ai jsonb; pos integer; verdict text; marks numeric; maxm integer; note text; shown boolean;
        seen integer[] := '{}'; n integer := 0;
begin
  if not (is_staff() or (p_sheet, p_student) in (select * from my_sheet_students())) then
    raise exception 'Not allowed';
  end if;
  if jsonb_typeof(p_lines) is distinct from 'array' then raise exception 'The lines must be a list'; end if;
  delete from homework_question_results where sheet_id = p_sheet and student_id = p_student;
  if jsonb_array_length(p_lines) = 0 then return 0; end if;

  select id, result into c from homework_ai_checks
  where id = p_check and sheet_id = p_sheet and student_id = p_student and status in ('done', 'superseded');
  if c.id is null or jsonb_typeof(c.result -> 'lines') <> 'array' then raise exception 'AI check not found'; end if;

  for l in select * from jsonb_array_elements(p_lines) loop
    pos := (l->>'position')::integer;
    select e into ai from jsonb_array_elements(c.result -> 'lines') e where (e->>'position')::integer = pos;
    if ai is null then raise exception 'Question % is not in this AI check', pos; end if;
    if pos = any(seen) then raise exception 'Question % is in the list twice', pos; end if;
    seen := seen || pos;
    verdict := l->>'verdict';
    if verdict is null or verdict not in ('correct', 'incorrect', 'partly', 'not_answered', 'unsure') then
      raise exception 'Choose ✓, ✗, part marks or not answered for question %', ai->>'label';
    end if;
    shown := coalesce((l->>'shown')::boolean, true);
    if verdict = 'unsure' and shown then
      raise exception 'Decide question % (the AI was unsure) or hide it', ai->>'label';
    end if;
    maxm := nullif(ai->>'max_marks', '')::integer;
    marks := nullif(l->>'marks', '')::numeric;
    if marks is not null and (marks < 0 or (maxm is not null and marks > maxm)) then
      raise exception 'Question % is out of %', ai->>'label', maxm;
    end if;
    note := left(regexp_replace(trim(coalesce(l->>'comment', '')), '\s+', ' ', 'g'), 300);
    insert into homework_question_results (sheet_id, student_id, position, label, question_version_id, check_id,
      verdict, marks, max_marks, comment, skill, source, shown)
    values (p_sheet, p_student, pos, ai->>'label', nullif(ai->>'question_version_id', '')::uuid, c.id,
      verdict, marks, maxm, note, nullif(ai->>'skill', ''),
      case when verdict is not distinct from ai->>'verdict'
             and marks is not distinct from nullif(ai->>'marks', '')::numeric
             and note = coalesce(ai->>'comment', '') then 'ai' else 'ai_edited' end,
      shown);
    if shown then n := n + 1; end if;
  end loop;
  return n;
end $$;

-- 7. Sending the marked sheet releases the approved lines (every way of sending adds a corrected sheet to file_links:
-- Save & send, Send on the batch page, or uploading a corrected sheet there).
create or replace function release_question_results() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update homework_question_results set released_at = now()
  where sheet_id = new.owner_id and student_id = new.student_id and released_at is null;
  return null;
end $$;
drop trigger if exists release_question_results on file_links;
create trigger release_question_results after insert on file_links
  for each row when (new.owner_type = 'homework_correction') execute function release_question_results();

-- 8. Students and family logins: the released lines of their marked homework from the last 90 days (as My homework).
-- "practise" = the skills of the questions that were wrong or only part right.
create or replace function my_homework_feedback() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('sheet_id', g.sheet_id, 'lines', g.lines, 'practise', g.practise)), '[]'::jsonb)
  from (
    select q.sheet_id,
           jsonb_agg(jsonb_build_object('label', q.label, 'verdict', q.verdict, 'marks', q.marks,
                                        'max_marks', q.max_marks, 'comment', q.comment) order by q.position) as lines,
           coalesce(jsonb_agg(distinct q.skill) filter (where q.skill is not null and q.verdict in ('incorrect', 'partly')),
                    '[]'::jsonb) as practise
    from homework_question_results q
    join homework_results r on r.sheet_id = q.sheet_id and r.student_id = q.student_id and r.status = 'marked'
    join homework_sheets h on h.id = q.sheet_id and h.set_on >= current_date - 90
    where q.student_id = current_student_id() and q.shown and q.released_at is not null
    group by q.sheet_id
  ) g
$$;

revoke execute on function save_question_results(uuid, uuid, uuid, jsonb), my_homework_feedback(), release_question_results()
  from public, anon;
grant execute on function save_question_results(uuid, uuid, uuid, jsonb), my_homework_feedback() to authenticated;
