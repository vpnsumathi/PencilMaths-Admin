-- Class notes and documents for one student, or a few chosen students (Help/22-class-notes.md §9).
-- Until now every class note went to every student in its batch. Now a note says who it is for:
--   audience 'batch'    = everyone in the batch now (every existing note, unchanged);
--   audience 'students' = only the students listed in class_note_students (and, for a note in a batch,
--                         only while they are still in that batch).
-- Staff can also add a personal note that is not for any class (batch_id empty): it must be for chosen students.
-- Teachers only ever add notes to their own open batches, for students in them, and never see personal notes.
-- Safe to run twice. Run after 20261111000002_class_notes.sql.
-- Run on Staging first; on Production at go-live (after 20261115000001_extra_classes.sql).

-- 1. Who a note is for, and personal notes with no batch.
alter table class_notes add column if not exists audience text not null default 'batch';
alter table class_notes drop constraint if exists class_notes_audience;
alter table class_notes add constraint class_notes_audience check (audience in ('batch', 'students'));
alter table class_notes alter column batch_id drop not null;
-- A note for the whole batch needs a batch; a note with no batch must be for chosen students.
alter table class_notes drop constraint if exists class_notes_batch_needed;
alter table class_notes add constraint class_notes_batch_needed check (batch_id is not null or audience = 'students');
create index if not exists class_notes_personal_idx on class_notes (created_at desc) where batch_id is null;

-- The note checks (20261111000002), now also keeping who a note is for once it is saved, so a note for a few
-- students can never become visible to the whole batch later.
create or replace function class_note_check() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'UPDATE' then
    new.batch_id := old.batch_id;
    new.audience := old.audience;
  end if;
  -- A topic or lesson only makes sense for a note in a batch (a personal note has neither).
  if new.topic_id is not null and not exists (
       select 1 from batch_topics t where t.id = new.topic_id and t.batch_id = new.batch_id) then
    raise exception 'That topic is not in this batch''s lesson plan.';
  end if;
  if new.lesson_id is not null and not exists (
       select 1 from lessons l join batches b on b.subject_id = l.subject_id and b.year_group = l.year_group
       where l.id = new.lesson_id and b.id = new.batch_id) then
    raise exception 'That lesson is not in this batch''s lesson plan.';
  end if;
  if tg_op = 'INSERT' then
    new.created_by := auth.uid();
    new.created_by_name := coalesce(
      (select s.full_name from staff s where s.id = auth.uid() and s.active),
      (select t.first_name || ' ' || t.last_name from teachers t where t.auth_user_id = auth.uid() and t.status <> 'left'),
      new.created_by_name);
    new.created_at := now();
  else
    new.created_by := old.created_by;
    new.created_by_name := old.created_by_name;
    new.created_at := old.created_at;
  end if;
  return new;
end $$;

-- 2. The students a note is for (only for audience 'students').
create table if not exists class_note_students (
  note_id uuid not null references class_notes(id) on delete cascade,
  student_id uuid not null references students(id) on delete cascade,
  primary key (note_id, student_id)
);
create index if not exists class_note_students_student_idx on class_note_students (student_id);

-- A student can only be added to a note for chosen students, and, for a note in a batch, only while they are
-- in that batch.
create or replace function class_note_student_check() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  n class_notes;
begin
  select * into n from class_notes where id = new.note_id;
  if n.id is null then raise exception 'Note not found.'; end if;
  if n.audience <> 'students' then
    raise exception 'This note is for the whole batch, so students can''t be chosen for it.';
  end if;
  if n.batch_id is not null and not exists (
       select 1 from enrolments e where e.batch_id = n.batch_id and e.student_id = new.student_id and e.ended_on is null) then
    raise exception 'That student is not in this batch.';
  end if;
  return new;
end $$;
drop trigger if exists class_note_student_check on class_note_students;
create trigger class_note_student_check before insert or update on class_note_students
  for each row execute function class_note_student_check();

-- Security. Staff: everything. A teacher: read and add for notes of their own open batches, for their own
-- students only. (Removing a note removes its list; nobody changes the list afterwards.)
-- Students and families never read the table; they use my_class_notes() below.
alter table class_note_students enable row level security;
drop policy if exists staff_all on class_note_students;
drop policy if exists notes_teacher_students_read on class_note_students;
drop policy if exists notes_teacher_students_add on class_note_students;
create policy staff_all on class_note_students for all to authenticated
  using ((select is_staff())) with check ((select is_staff()));
create policy notes_teacher_students_read on class_note_students for select to authenticated
  using (note_id in (select n.id from class_notes n where n.batch_id in (select my_batch_ids())));
create policy notes_teacher_students_add on class_note_students for insert to authenticated
  with check (note_id in (select n.id from class_notes n where n.batch_id in (select my_batch_ids()))
              and student_id in (select my_student_ids()));
revoke all on class_note_students from anon;
grant select, insert, delete on class_note_students to authenticated;

-- 3. Saving a note and its students together: either both are saved, or nothing is.
--    p_students empty or null = for the whole batch. Runs with the signed-in person's own rights, so the
--    access rules above still decide what they may add.
create or replace function add_class_note(
  p_batch uuid, p_title text, p_body text, p_topic uuid, p_lesson uuid,
  p_provider file_provider, p_external_id text, p_url text, p_file_name text, p_students uuid[])
returns uuid
language plpgsql security invoker set search_path = public as $$
declare
  v_id uuid;
  v_for_some boolean := coalesce(cardinality(p_students), 0) > 0;
begin
  if p_batch is null and not v_for_some then
    raise exception 'Choose who the note is for.';
  end if;
  insert into class_notes (batch_id, audience, title, body, topic_id, lesson_id, provider, external_id, url, file_name)
  values (p_batch, case when v_for_some then 'students' else 'batch' end, p_title, p_body, p_topic, p_lesson,
          p_provider, p_external_id, p_url, p_file_name)
  returning id into v_id;
  if v_for_some then
    insert into class_note_students (note_id, student_id)
    select v_id, s from (select distinct unnest(p_students) s) x;
  end if;
  return v_id;
end $$;
revoke execute on function add_class_note(uuid, text, text, uuid, uuid, file_provider, text, text, text, uuid[]) from public, anon;
grant execute on function add_class_note(uuid, text, text, uuid, uuid, file_provider, text, text, text, uuid[]) to authenticated;

-- 4. What the signed-in student (or the child chosen on a family login) may see:
--    - a whole batch note, while they are in that batch;
--    - a note for chosen students in a batch, if they are chosen and still in that batch;
--    - a personal note (no batch), if they are chosen.
create or replace function my_class_note_ids() returns setof uuid
language sql stable security definer set search_path = public as $$
  select n.id from class_notes n
  where (n.batch_id is null or exists (
           select 1 from enrolments e
           where e.batch_id = n.batch_id and e.ended_on is null and e.student_id = current_student_id()))
    and (n.audience = 'batch' or exists (
           select 1 from class_note_students r where r.note_id = n.id and r.student_id = current_student_id()))
$$;

-- The list for /me/notes, newest first. subject is empty for a personal note (the page shows "Personal").
-- for_you: the note was given to this student personally. Drive ids and links are never given out.
create or replace function my_class_notes() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', n.id,
           'title', n.title,
           'body', n.body,
           'created_at', n.created_at,
           'batch_id', b.id,
           'subject', sj.name,
           'topic', coalesce(l.code || ' ' || l.name, t.name),
           'for_you', n.audience = 'students',
           'has_file', n.provider is not null,
           'is_link', n.provider = 'external_link',
           'file_name', n.file_name
         ) order by n.created_at desc, n.title), '[]'::jsonb)
  from class_notes n
  left join batches b on b.id = n.batch_id
  left join subjects sj on sj.id = b.subject_id
  left join lessons l on l.id = n.lesson_id
  left join batch_topics t on t.id = n.topic_id
  where n.id in (select my_class_note_ids())
$$;

create or replace function my_class_note_file(p_note uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('provider', n.provider, 'external_id', n.external_id, 'url', n.url,
                            'label', coalesce(n.file_name, n.title))
  from class_notes n
  where n.id = p_note and n.provider is not null and n.id in (select my_class_note_ids())
$$;

revoke execute on function my_class_note_ids(), my_class_notes(), my_class_note_file(uuid) from public, anon;
grant execute on function my_class_note_ids(), my_class_notes(), my_class_note_file(uuid) to authenticated;
revoke execute on function class_note_check(), class_note_student_check() from public, anon, authenticated;

-- 5. For the staff and teacher student page: every note one student can see now, newest first.
--    Runs with the signed-in person's own rights: a teacher only gets notes of their own batches back
--    (never personal notes), and only for a student in one of their batches.
create or replace function student_class_notes(p_student uuid) returns jsonb
language sql stable security invoker set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', n.id,
           'title', n.title,
           'body', n.body,
           'created_at', n.created_at,
           'created_by_name', n.created_by_name,
           'batch_id', b.id,
           'batch_code', b.code,
           'subject', sj.name,
           'topic', coalesce(l.code || ' ' || l.name, t.name),
           'for_you', n.audience = 'students',
           'provider', n.provider,
           'url', n.url,
           'file_name', n.file_name
         ) order by n.created_at desc, n.title), '[]'::jsonb)
  from class_notes n
  left join batches b on b.id = n.batch_id
  left join subjects sj on sj.id = b.subject_id
  left join lessons l on l.id = n.lesson_id
  left join batch_topics t on t.id = n.topic_id
  where exists (select 1 from students s where s.id = p_student)
    and (n.batch_id is null or exists (
           select 1 from enrolments e where e.batch_id = n.batch_id and e.ended_on is null and e.student_id = p_student))
    and (n.audience = 'batch' or exists (
           select 1 from class_note_students r where r.note_id = n.id and r.student_id = p_student))
$$;
revoke execute on function student_class_notes(uuid) from public, anon;
grant execute on function student_class_notes(uuid) to authenticated;
