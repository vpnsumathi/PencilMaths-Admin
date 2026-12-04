-- Messages between the office and students (Help/29-messages.md).
-- Each student has ONE private conversation with the office. Staff (admin and office roles) send to one
-- student or to many at once; a message to many is saved as one copy in each student's own conversation,
-- so a reply is only ever seen by staff. Students and family logins reply in their own conversation.
-- Teachers have no part in it (decided 20 Nov 2026): there are no teacher rules, so they see nothing.
--
-- Security, the same way as Class Notes:
--   staff               read every conversation and send, through the table rules (select is_staff());
--   students, families  never read the tables; they use the my_... functions below, which only ever use
--                       current_student_id() (the child picked in the switcher on a family login);
--   anyone else         nothing.
-- Messages are never edited. Staff can only remove their own (the student then sees "Message removed").
--
-- Safe to run twice. Run after 20261121000001_dashboard_summary.sql.
-- Run on Staging first; on Production at go-live.

-- 1. A message to many students: who it was for, so the inbox can show "Sent to Batch B-012 (6 students)".
create table if not exists message_broadcasts (
  id uuid primary key default gen_random_uuid(),
  audience text not null check (char_length(audience) between 1 and 200),
  body text not null,
  recipients int not null check (recipients > 0),
  created_by uuid references auth.users(id) on delete set null,
  created_by_name text,
  created_at timestamptz not null default now()
);
create index if not exists message_broadcasts_created_idx on message_broadcasts (created_at desc);

-- 2. Every message. from_side: 'office' (staff) or 'student' (the student or a family login).
--    family_login: the reply came from a login that opens more than one child, so a parent may have written it.
create table if not exists messages (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references students(id) on delete cascade,
  from_side text not null check (from_side in ('office', 'student')),
  sender_id uuid references auth.users(id) on delete set null,
  sender_name text not null,
  family_login boolean not null default false,
  body text not null check (char_length(body) between 1 and 2000),
  broadcast_id uuid references message_broadcasts(id) on delete set null,
  created_at timestamptz not null default now(),
  removed_at timestamptz
);
create index if not exists messages_student_idx on messages (student_id, created_at desc);
create index if not exists messages_broadcast_idx on messages (broadcast_id) where broadcast_id is not null;

-- 3. One row per conversation (per student), kept up to date by the database when a message is saved.
--    Everything the inbox and the badges need is on this row, so they never count through messages.
--    "Unread" is worked out from times, not kept as a counter, so it can never drift:
--      the office has unread messages when last_student_at > office_read_at;
--      the student has unread messages when an office message is newer than student_read_at.
create table if not exists message_threads (
  student_id uuid primary key references students(id) on delete cascade,
  last_message_at timestamptz not null,
  last_from text not null check (last_from in ('office', 'student')),
  last_preview text not null,
  last_student_at timestamptz,          -- the student's latest message
  office_read_at timestamptz,           -- when a staff member last opened the conversation
  office_read_by text,                  -- who that was, so two people don't both reply
  student_read_at timestamptz           -- when the student last opened Messages ("Seen 4:05 PM")
);
create index if not exists message_threads_latest_idx on message_threads (last_message_at desc);
create index if not exists message_threads_reply_idx on message_threads (last_message_at desc) where last_from = 'student';

-- 4. Before a message is saved: who sent it comes from the login, never from the form.
--    'office' needs an active staff login; 'student' needs the signed-in student to be that student.
create or replace function message_before_insert() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
begin
  new.body := btrim(new.body);
  new.created_at := clock_timestamp();   -- the real moment, so several messages in one go keep their order
  new.removed_at := null;
  if v_uid is null then
    -- Only the database owner (a script on the server) gets here; signed-out visitors have no access at all.
    if new.sender_name is null then raise exception 'A message needs a sender.'; end if;
    return new;
  end if;
  new.sender_id := v_uid;
  if new.from_side = 'office' then
    select s.full_name into new.sender_name from staff s where s.id = v_uid and s.active;
    if new.sender_name is null then raise exception 'Only staff can send messages to students.'; end if;
    new.family_login := false;
  elsif new.from_side = 'student' then
    if new.student_id is distinct from current_student_id() then
      raise exception 'You can only reply in your own messages.';
    end if;
    select s.first_name into new.sender_name from students s where s.id = new.student_id;
    new.family_login := (select count(*) > 1 from students s where s.auth_user_id = v_uid and s.status <> 'left');
  else
    raise exception 'Unknown sender.';
  end if;
  return new;
end $$;
drop trigger if exists message_before_insert on messages;
create trigger message_before_insert before insert on messages
  for each row execute function message_before_insert();

-- After a message is saved: the conversation row is created (first message) or brought up to date.
create or replace function message_after_insert() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into message_threads (student_id, last_message_at, last_from, last_preview, last_student_at)
  values (new.student_id, new.created_at, new.from_side, left(new.body, 120),
          case when new.from_side = 'student' then new.created_at end)
  -- Two sends at the same moment can finish in either order: the line only ever moves forward in time.
  on conflict (student_id) do update set
    last_message_at = greatest(message_threads.last_message_at, excluded.last_message_at),
    last_from = case when excluded.last_message_at >= message_threads.last_message_at
                     then excluded.last_from else message_threads.last_from end,
    last_preview = case when excluded.last_message_at >= message_threads.last_message_at
                        then excluded.last_preview else message_threads.last_preview end,
    last_student_at = greatest(message_threads.last_student_at, excluded.last_student_at);
  return null;
end $$;
drop trigger if exists message_after_insert on messages;
create trigger message_after_insert after insert on messages
  for each row execute function message_after_insert();

-- 5. Security. Staff read everything. Every message is added through send_messages() (staff) or
--    send_my_message() (students), and nobody edits or deletes one through the tables: staff remove their own
--    with remove_message(). Students and families get no table access; teachers have no rule, so they see nothing.
alter table message_broadcasts enable row level security;
alter table messages enable row level security;
alter table message_threads enable row level security;
drop policy if exists staff_read on message_broadcasts;
drop policy if exists staff_read on messages;
drop policy if exists staff_read on message_threads;
create policy staff_read on message_broadcasts for select to authenticated using ((select is_staff()));
create policy staff_read on messages for select to authenticated using ((select is_staff()));
create policy staff_read on message_threads for select to authenticated using ((select is_staff()));
revoke all on message_broadcasts, messages, message_threads from anon, authenticated;
grant select on message_broadcasts, messages, message_threads to authenticated;

-- 6. Staff: send a message to one student or many, in one go (all or nothing).
--    p_kind: 'students' (p_students, one or more), 'batch' (p_batch), 'year' (p_year), 'all' (every current student).
--    Students who have left are never included, and a batch must still be open. The group label
--    ("Batch B-012 · Maths", "Year 9", "All current students") is made here from the database.
--    Returns how many students it went to. Only for active staff.
drop function if exists send_messages(text, uuid[], uuid, int, text, text);
create or replace function send_messages(p_kind text, p_students uuid[], p_batch uuid, p_year int, p_body text)
returns int
language plpgsql security definer set search_path = public as $$
declare
  v_body text := btrim(coalesce(p_body, ''));
  v_ids uuid[];
  v_broadcast uuid;
  v_name text;
  v_audience text;
begin
  if not is_staff() then raise exception 'Only staff can send messages to students.'; end if;
  if v_body = '' then raise exception 'Write a message first.'; end if;
  if char_length(v_body) > 2000 then raise exception 'A message can be at most 2,000 characters.'; end if;
  if p_kind = 'batch' then
    select 'Batch ' || b.code || coalesce(' · ' || sub.name, '') into v_audience
    from batches b left join subjects sub on sub.id = b.subject_id
    where b.id = p_batch and b.closed_on is null;
    if v_audience is null then raise exception 'That batch is closed or no longer exists.'; end if;
  end if;

  select array_agg(s.id) into v_ids
  from students s
  where s.status <> 'left'
    and case p_kind
          when 'students' then s.id = any (coalesce(p_students, '{}'))
          when 'batch' then exists (select 1 from enrolments e
                                    where e.student_id = s.id and e.batch_id = p_batch and e.ended_on is null)
          when 'year' then s.year_group = p_year
          when 'all' then true
          else false
        end;
  if v_ids is null then raise exception 'There is no current student to send this to.'; end if;

  -- A group record for anything but a message to a single chosen student.
  if p_kind <> 'students' or cardinality(v_ids) > 1 then
    select full_name into v_name from staff where id = auth.uid();
    insert into message_broadcasts (audience, body, recipients, created_by, created_by_name, created_at)
    values (case p_kind when 'batch' then v_audience
                        when 'year' then year_label(p_year)
                        when 'all' then 'All current students'
                        else cardinality(v_ids) || ' chosen students' end, v_body, cardinality(v_ids),
            auth.uid(), v_name, clock_timestamp())
    returning id into v_broadcast;
  end if;

  insert into messages (student_id, from_side, sender_name, body, broadcast_id)
  select unnest(v_ids), 'office', '', v_body, v_broadcast;
  return cardinality(v_ids);
end $$;

-- Staff: the choices for "Send to" with how many current students each reaches, for the New message page.
create or replace function message_audiences() returns jsonb
language sql stable security invoker set search_path = public as $$
  select case when not (select is_staff()) then null else jsonb_build_object(
    'all', (select count(*) from students where status <> 'left'),
    'years', coalesce((select jsonb_agg(jsonb_build_object('year', year_group, 'count', n) order by year_group)
                       from (select year_group, count(*) n from students where status <> 'left' group by year_group) y), '[]'),
    'batches', coalesce((
      select jsonb_agg(jsonb_build_object('id', b.id, 'code', b.code, 'subject', sub.name, 'year', b.year_group,
                                          'teacher', concat_ws(' ', t.first_name, t.last_name), 'count', n.count)
                       order by b.code)
      from batches b
      join subjects sub on sub.id = b.subject_id
      left join teachers t on t.id = b.teacher_id
      cross join lateral (select count(*) from enrolments e join students s on s.id = e.student_id
                          where e.batch_id = b.id and e.ended_on is null and s.status <> 'left') n
      where b.closed_on is null and n.count > 0), '[]')
  ) end
$$;

-- Staff: a conversation has been opened, so the student's messages are read (for every staff member),
-- but only up to p_through: the time of the newest message that was on the screen. A reply that arrives
-- while the page is being made stays unread until it has been shown.
drop function if exists mark_thread_read(uuid);
create or replace function mark_thread_read(p_student uuid, p_through timestamptz) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_name text;
  v_through timestamptz := least(p_through, clock_timestamp());
begin
  select full_name into v_name from staff where id = auth.uid() and active;
  if v_name is null then raise exception 'Only staff can open messages.'; end if;
  if v_through is null then return; end if;
  update message_threads set office_read_at = v_through, office_read_by = v_name
  where student_id = p_student
    and last_student_at > coalesce(office_read_at, '-infinity')
    and v_through > coalesce(office_read_at, '-infinity');
end $$;

-- Staff: how many conversations have a student message nobody on the staff has opened yet (the sidebar number).
-- One row per student, so this stays small. Teachers, students and families get 0.
create or replace function office_unread_count() returns int
language sql stable security invoker set search_path = public as $$
  select count(*)::int from message_threads
  where last_student_at is not null and (office_read_at is null or last_student_at > office_read_at)
$$;

-- Staff: remove a message you sent. The words stay for staff, with "removed"; the student sees "Message removed".
create or replace function remove_message(p_message uuid) returns void
language plpgsql security definer set search_path = public as $$
declare m messages;
begin
  if not is_staff() then raise exception 'Only staff can remove messages.'; end if;
  update messages set removed_at = clock_timestamp()
  where id = p_message and from_side = 'office' and sender_id = auth.uid() and removed_at is null
  returning * into m;
  if m.id is null then raise exception 'You can only remove a message you sent.'; end if;
  -- The inbox line shows the last message: if that was this one, say so.
  update message_threads t set last_preview = 'Message removed'
  where t.student_id = m.student_id
    and not exists (select 1 from messages x where x.student_id = m.student_id and x.created_at > m.created_at);
end $$;

-- 7. Students and family logins: only their own conversation (the child picked in the switcher).

-- How many office messages they have not seen yet (the number on the Messages tab and the dashboard tile).
create or replace function my_unread_messages() returns int
language sql stable security definer set search_path = public as $$
  select count(*)::int
  from messages m
  left join message_threads t on t.student_id = m.student_id
  where m.student_id = current_student_id() and m.from_side = 'office' and m.removed_at is null
    and (t.student_read_at is null or m.created_at > t.student_read_at)
$$;

-- The latest 50 messages, oldest first, or the 50 before p_before ("Older messages").
-- new: an office message they had not seen before opening the page. Removed messages keep their place but
-- lose their words.
create or replace function my_messages(p_before timestamptz default null) returns jsonb
language sql stable security definer set search_path = public as $$
  with me as (select current_student_id() as id),
  t as (select student_read_at from message_threads where student_id = (select id from me)),
  page as (
    select m.* from messages m
    where m.student_id = (select id from me) and (p_before is null or m.created_at < p_before)
    order by m.created_at desc limit 51
  )
  select case when (select id from me) is null then null else jsonb_build_object(
    'messages', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', p.id, 'from', p.from_side,
               'sender', case when p.from_side = 'office' then split_part(p.sender_name, ' ', 1) else p.sender_name end,
               'body', case when p.removed_at is null then p.body end,
               'removed', p.removed_at is not null,
               'created_at', p.created_at,
               'new', p.from_side = 'office' and p.removed_at is null
                      and (p.created_at > (select student_read_at from t) or (select student_read_at from t) is null)
             ) order by p.created_at)
      from (select * from page order by created_at desc limit 50) p), '[]'),
    'more', (select count(*) > 50 from page)
  ) end
$$;

-- Send a reply. At most 20 in an hour, and at most 2,000 characters each.
create or replace function send_my_message(p_body text) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_student uuid := current_student_id();
  v_body text := btrim(coalesce(p_body, ''));
begin
  if v_student is null then raise exception 'Only a student login can reply here.'; end if;
  if v_body = '' then raise exception 'Write a message first.'; end if;
  if char_length(v_body) > 2000 then raise exception 'A message can be at most 2,000 characters.'; end if;
  -- One reply at a time per student, so two sends at the same moment can't both slip under the limit.
  perform pg_advisory_xact_lock(hashtextextended('send_my_message:' || v_student::text, 0));
  if (select count(*) from messages where student_id = v_student and from_side = 'student'
        and created_at > clock_timestamp() - interval '1 hour') >= 20 then
    raise exception 'You have sent a lot of messages in the last hour. Please wait a little before sending more.';
  end if;
  insert into messages (student_id, from_side, sender_name, body) values (v_student, 'student', '', v_body);
end $$;

-- The Messages page has been opened: everything up to p_through (the newest message on the screen) has been
-- seen. A message that arrives while the page is being made stays New.
drop function if exists mark_my_messages_read();
create or replace function mark_my_messages_read(p_through timestamptz) returns void
language sql security definer set search_path = public as $$
  update message_threads set student_read_at = least(p_through, clock_timestamp())
  where student_id = current_student_id()
    and least(p_through, clock_timestamp()) > coalesce(student_read_at, '-infinity')
$$;

-- 8. Who may call what. Trigger functions are never called directly.
revoke execute on function message_before_insert(), message_after_insert() from public, anon, authenticated;
revoke execute on function send_messages(text, uuid[], uuid, int, text), message_audiences(), mark_thread_read(uuid, timestamptz),
  office_unread_count(), remove_message(uuid), my_unread_messages(), my_messages(timestamptz), send_my_message(text),
  mark_my_messages_read(timestamptz) from public, anon;
grant execute on function send_messages(text, uuid[], uuid, int, text), message_audiences(), mark_thread_read(uuid, timestamptz),
  office_unread_count(), remove_message(uuid), my_unread_messages(), my_messages(timestamptz), send_my_message(text),
  mark_my_messages_read(timestamptz) to authenticated;
