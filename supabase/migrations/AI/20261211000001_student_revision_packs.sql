-- Revision packs in the student login (Help/AI/08-revision-packs.md, section 9).
--
-- Students (and a family login, for the child picked in the switcher) see their own revision packs on /me and can
-- download the questions. The answers stay hidden until staff press "Show answers to student" on the pack's page.
-- The student can tick a pack as done; staff see when. Staff can also delete a pack made by mistake.
--
-- Security, the same way as the other my_... functions: SECURITY DEFINER and only ever current_student_id().
-- Students never read the pack tables directly (they have no rule on them), so answers can't leak through a query.
-- Run after AI/20261210000001_extra_practice.sql. Staging only. Safe to run twice.

alter table revision_packs add column if not exists answers_shown_at timestamptz;  -- null = answers hidden from the student
alter table revision_packs add column if not exists done_at timestamptz;           -- when the student ticked it as done

-- The signed-in student's packs, newest first (at most 30), without answers.
create or replace function my_revision_packs() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', p.id, 'title', p.title, 'subject', coalesce(s.name, p.subject_id), 'created_at', p.created_at,
           'questions', (select count(*) from revision_pack_questions q where q.pack_id = p.id),
           'marks', (select coalesce(sum(q.marks), 0) from revision_pack_questions q where q.pack_id = p.id),
           'answers_shown', p.answers_shown_at is not null, 'done_at', p.done_at
         ) order by p.created_at desc), '[]'::jsonb)
  from (select * from revision_packs where student_id = current_student_id() order by created_at desc limit 30) p
  left join subjects s on s.id = p.subject_id
$$;

-- One pack of the signed-in student, to print. Answers, other accepted answers and mark schemes only once shown.
-- null when it isn't theirs.
create or replace function my_revision_pack(p_pack uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
           'id', p.id, 'title', p.title, 'subject', coalesce(s.name, p.subject_id), 'year_group', p.year_group,
           'created_at', p.created_at, 'answers_shown', p.answers_shown_at is not null, 'done_at', p.done_at,
           'first_name', st.first_name,
           'questions', coalesce((
             select jsonb_agg(jsonb_build_object(
                      'area_no', q.area_no, 'area_name', q.area_name, 'text', q.text, 'answer_type', q.answer_type,
                      'marks', q.marks,
                      'answer', case when p.answers_shown_at is not null then q.answer
                                     else jsonb_strip_nulls(jsonb_build_object('choices', q.answer->'choices')) end,
                      'accepted_forms', case when p.answers_shown_at is not null then to_jsonb(q.accepted_forms) else '[]'::jsonb end,
                      'marking_notes', case when p.answers_shown_at is not null then q.marking_notes end
                    ) order by q.position)
             from revision_pack_questions q where q.pack_id = p.id), '[]'::jsonb))
  from revision_packs p
  join students st on st.id = p.student_id
  left join subjects s on s.id = p.subject_id
  where p.id = p_pack and p.student_id = current_student_id()
$$;

create or replace function set_my_revision_pack_done(p_pack uuid, p_done boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  update revision_packs set done_at = case when p_done then coalesce(done_at, now()) end
  where id = p_pack and student_id = current_student_id();
  if not found then raise exception 'Not your revision pack.'; end if;
end $$;

-- Staff (and, if allowed, the student's teachers): show or hide the answers to the student.
create or replace function set_revision_pack_answers(p_pack uuid, p_show boolean) returns void
language plpgsql security definer set search_path = public as $$
declare st uuid;
begin
  select student_id into st from revision_packs where id = p_pack for update;
  if st is null or not can_make_revision_pack(st) then raise exception 'Not allowed'; end if;
  update revision_packs set answers_shown_at = case when p_show then coalesce(answers_shown_at, now()) end where id = p_pack;
end $$;

-- Delete a pack (made by mistake). Its questions can then be picked for the student again. Returns the Drive file id,
-- for the app to move to the bin.
create or replace function delete_revision_pack(p_pack uuid) returns text
language plpgsql security definer set search_path = public as $$
declare st uuid; f text;
begin
  select student_id, drive_file_id into st, f from revision_packs where id = p_pack for update;
  if st is null or not can_make_revision_pack(st) then raise exception 'Not allowed'; end if;
  delete from revision_packs where id = p_pack;
  return f;
end $$;

revoke execute on function my_revision_packs(), my_revision_pack(uuid), set_my_revision_pack_done(uuid, boolean),
  set_revision_pack_answers(uuid, boolean), delete_revision_pack(uuid) from public, anon;
grant execute on function my_revision_packs(), my_revision_pack(uuid), set_my_revision_pack_done(uuid, boolean),
  set_revision_pack_answers(uuid, boolean), delete_revision_pack(uuid) to authenticated;
