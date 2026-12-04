-- Linking people in a Google Meet call to a student or teacher, by staff AND by the batch's teacher, and linking
-- people who joined by phone or without signing in to Google (guide 21, sections 12 and 13).
--
-- 1. google_people (from 20261114000001_meet_rooms.sql) remembers a signed-in Google account for every class.
--    Now the batch's teacher can link too, but only to themselves or a student in their own open batch, and they
--    can't take over an account already linked to someone outside their batch. The account's email (from the
--    Classroom class list, usually a parent's) stays hidden from teachers.
-- 2. meet_call_guests: someone who joined by phone or without signing in. Google gives no lasting id for them (a
--    phone caller is a part-hidden number, a signed-out guest is a name they typed), so a link is for that one
--    call only and is never used in another class.
-- 3. google_link_events: an append-only history of every link and unlink (who, when, which person, before/after).
--
-- All changes go through the functions below, which check who is asking. Logins can't write the tables directly.
-- The app also checks with Google Meet that the account or caller is really in the batch's call before it asks.
-- Run after 20261117000001_class_notes_for_students.sql. Staging first; on Production at go-live. Safe to run twice.

-- ---------- 1. google_people: who linked it, and teachers may read their own people's links ----------
alter table google_people add column if not exists linked_by_teacher uuid references teachers(id) on delete set null;
alter table google_people drop constraint if exists google_people_matched_by_check;
alter table google_people add constraint google_people_matched_by_check check (matched_by in ('classroom', 'staff', 'teacher'));

-- Teachers read the links for themselves and the students in their open batches (not the email).
drop policy if exists google_people_teacher_read on google_people;
create policy google_people_teacher_read on google_people for select to authenticated
  using (teacher_id = (select current_teacher_id()) or student_id in (select my_student_ids()));
revoke select on google_people from authenticated;
grant select (google_user_id, student_id, teacher_id, display_name, matched_by, linked_at) on google_people to authenticated;

-- ---------- 2. meet_call_guests: phone and signed-out callers, linked for one call ----------
create table if not exists meet_call_guests (
  participant_name text primary key
    check (participant_name ~ '^conferenceRecords/[A-Za-z0-9_-]{1,128}/participants/[A-Za-z0-9_-]{1,128}$'),
  conference_name text not null check (conference_name ~ '^conferenceRecords/[A-Za-z0-9_-]{1,128}$'),
  batch_id uuid not null references batches(id) on delete cascade,
  class_date date not null,
  kind text not null check (kind in ('phone', 'anonymous')),
  display_name text check (display_name is null or length(display_name) <= 200),
  student_id uuid references students(id) on delete cascade,
  teacher_id uuid references teachers(id) on delete cascade,
  linked_by uuid references staff(id) on delete set null,
  linked_by_teacher uuid references teachers(id) on delete set null,
  linked_at timestamptz not null default now(),
  constraint meet_call_guests_one_person check ((student_id is null) <> (teacher_id is null)),
  constraint meet_call_guests_same_call check (participant_name like conference_name || '/participants/%')
);
create index if not exists meet_call_guests_call_idx on meet_call_guests(batch_id, conference_name);

alter table meet_call_guests enable row level security;
drop policy if exists meet_call_guests_read on meet_call_guests;
create policy meet_call_guests_read on meet_call_guests for select to authenticated
  using ((select is_staff()) or batch_id in (select my_batch_ids()));
revoke all on meet_call_guests from anon, authenticated;
grant select on meet_call_guests to authenticated;
grant all on meet_call_guests to service_role;

-- ---------- 3. google_link_events: the history ----------
create table if not exists google_link_events (
  id bigint generated always as identity primary key,
  at timestamptz not null default now(),
  action text not null check (action in ('linked', 'unlinked', 'call_linked', 'call_unlinked')),
  batch_id uuid references batches(id) on delete set null,
  google_user_id text,
  participant_name text,
  display_name text,
  student_id uuid references students(id) on delete set null,
  teacher_id uuid references teachers(id) on delete set null,
  was_student_id uuid references students(id) on delete set null, -- who it was linked to before (relinked)
  was_teacher_id uuid references teachers(id) on delete set null,
  by_staff uuid references staff(id) on delete set null,
  by_teacher uuid references teachers(id) on delete set null
);
create index if not exists google_link_events_at_idx on google_link_events(at desc);

alter table google_link_events enable row level security;
drop policy if exists google_link_events_read on google_link_events;
create policy google_link_events_read on google_link_events for select to authenticated using ((select is_staff()));
revoke all on google_link_events from anon, authenticated;
grant select on google_link_events to authenticated;
grant all on google_link_events to service_role;

-- ---------- Who may link in a batch, and to whom ----------
-- The person ('s' student or 't' teacher) belongs to this batch today: its teacher, or a student enrolled now.
create or replace function meet_person_in_batch(p_batch uuid, p_kind text, p_person uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select case p_kind
    when 't' then exists (select 1 from batches where id = p_batch and teacher_id = p_person)
    when 's' then exists (select 1 from enrolments where batch_id = p_batch and student_id = p_person
                          and ended_on is null and (started_on is null or started_on <= current_date))
    else false end
$$;

-- Staff (any open batch), or the batch's own teacher (their open batch). Raises otherwise.
create or replace function meet_link_check(p_batch uuid) returns void
language plpgsql stable security definer set search_path = public as $$
begin
  if not exists (select 1 from batches where id = p_batch and closed_on is null) then
    raise exception 'Batch not found.';
  end if;
  if not (is_staff() or teaches_batch(p_batch)) then
    raise exception 'Only staff and this batch''s teacher can link people in its class.';
  end if;
end $$;

-- "This is…" for a signed-in Google account: remembered for every class from now on.
create or replace function link_google_account(p_batch uuid, p_google_id text, p_kind text, p_person uuid,
  p_display_name text default null) returns void
language plpgsql security definer set search_path = public as $$
declare
  staff_me boolean := is_staff();
  teacher_me uuid := current_teacher_id();
  old google_people;
begin
  perform meet_link_check(p_batch);
  if p_google_id is null or p_google_id !~ '^[0-9A-Za-z_-]{1,64}$' then raise exception 'That Google account can''t be linked.'; end if;
  if not meet_person_in_batch(p_batch, p_kind, p_person) then raise exception 'Pick someone in this batch.'; end if;

  select * into old from google_people where google_user_id = p_google_id for update;
  if found then
    if (old.student_id is not distinct from case when p_kind = 's' then p_person end)
       and (old.teacher_id is not distinct from case when p_kind = 't' then p_person end) then
      return; -- already linked to this person
    end if;
    -- A teacher may correct a link inside their batch, but not take over someone else's account.
    if not staff_me and not (
         (old.student_id is not null and meet_person_in_batch(p_batch, 's', old.student_id))
      or (old.teacher_id is not null and meet_person_in_batch(p_batch, 't', old.teacher_id))) then
      raise exception 'This Google account is already linked to someone outside your batch. Please ask the office.';
    end if;
  end if;

  insert into google_people (google_user_id, student_id, teacher_id, display_name, matched_by, linked_by, linked_by_teacher, linked_at)
  values (p_google_id, case when p_kind = 's' then p_person end, case when p_kind = 't' then p_person end,
          left(nullif(trim(p_display_name), ''), 200), case when staff_me then 'staff' else 'teacher' end,
          case when staff_me then auth.uid() end, case when not staff_me then teacher_me end, now())
  on conflict (google_user_id) do update set
    student_id = excluded.student_id, teacher_id = excluded.teacher_id,
    display_name = coalesce(excluded.display_name, google_people.display_name), email = null,
    matched_by = excluded.matched_by, linked_by = excluded.linked_by, linked_by_teacher = excluded.linked_by_teacher,
    linked_at = excluded.linked_at;

  insert into google_link_events (action, batch_id, google_user_id, display_name, student_id, teacher_id,
    was_student_id, was_teacher_id, by_staff, by_teacher)
  values ('linked', p_batch, p_google_id, left(nullif(trim(p_display_name), ''), 200),
    case when p_kind = 's' then p_person end, case when p_kind = 't' then p_person end,
    old.student_id, old.teacher_id, case when staff_me then auth.uid() end, case when not staff_me then teacher_me end);
end $$;

-- "Not them?" for signed-in accounts: takes the links away. A teacher only for people in their batch.
create or replace function unlink_google_accounts(p_batch uuid, p_google_ids text[]) returns int
language plpgsql security definer set search_path = public as $$
declare
  staff_me boolean := is_staff();
  teacher_me uuid := current_teacher_id();
  r google_people;
  n int := 0;
begin
  perform meet_link_check(p_batch);
  for r in select * from google_people where google_user_id = any(coalesce(p_google_ids, '{}')) for update loop
    if not staff_me and not (
         (r.student_id is not null and meet_person_in_batch(p_batch, 's', r.student_id))
      or (r.teacher_id is not null and meet_person_in_batch(p_batch, 't', r.teacher_id))) then
      raise exception 'You can only take away links for people in your batch.';
    end if;
    delete from google_people where google_user_id = r.google_user_id;
    insert into google_link_events (action, batch_id, google_user_id, display_name, was_student_id, was_teacher_id, by_staff, by_teacher)
    values ('unlinked', p_batch, r.google_user_id, r.display_name, r.student_id, r.teacher_id,
      case when staff_me then auth.uid() end, case when not staff_me then teacher_me end);
    n := n + 1;
  end loop;
  return n;
end $$;

-- "This is…" for someone who joined by phone or without signing in: for this one call only.
create or replace function link_call_guest(p_batch uuid, p_class_date date, p_participant text, p_guest_kind text,
  p_display_name text, p_kind text, p_person uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  staff_me boolean := is_staff();
  teacher_me uuid := current_teacher_id();
  conf text;
  old meet_call_guests;
begin
  perform meet_link_check(p_batch);
  if p_participant is null or p_participant !~ '^conferenceRecords/[A-Za-z0-9_-]{1,128}/participants/[A-Za-z0-9_-]{1,128}$' then
    raise exception 'That caller can''t be linked.';
  end if;
  if p_guest_kind not in ('phone', 'anonymous') then raise exception 'That caller can''t be linked.'; end if;
  if p_class_date is null or p_class_date > current_date or p_class_date < current_date - 1 then
    raise exception 'Callers can only be linked on the day of the class.';
  end if;
  if not meet_person_in_batch(p_batch, p_kind, p_person) then raise exception 'Pick someone in this batch.'; end if;
  conf := split_part(p_participant, '/participants/', 1);

  select * into old from meet_call_guests where participant_name = p_participant for update;
  if found and old.batch_id <> p_batch then raise exception 'That caller is in another batch''s class.'; end if;

  insert into meet_call_guests (participant_name, conference_name, batch_id, class_date, kind, display_name,
    student_id, teacher_id, linked_by, linked_by_teacher)
  values (p_participant, conf, p_batch, p_class_date, p_guest_kind, left(nullif(trim(p_display_name), ''), 200),
    case when p_kind = 's' then p_person end, case when p_kind = 't' then p_person end,
    case when staff_me then auth.uid() end, case when not staff_me then teacher_me end)
  on conflict (participant_name) do update set
    student_id = excluded.student_id, teacher_id = excluded.teacher_id, display_name = excluded.display_name,
    linked_by = excluded.linked_by, linked_by_teacher = excluded.linked_by_teacher, linked_at = now();

  insert into google_link_events (action, batch_id, participant_name, display_name, student_id, teacher_id,
    was_student_id, was_teacher_id, by_staff, by_teacher)
  values ('call_linked', p_batch, p_participant, left(nullif(trim(p_display_name), ''), 200),
    case when p_kind = 's' then p_person end, case when p_kind = 't' then p_person end,
    old.student_id, old.teacher_id, case when staff_me then auth.uid() end, case when not staff_me then teacher_me end);
end $$;

-- "Not them?" for a phone or signed-out caller.
create or replace function unlink_call_guests(p_batch uuid, p_participants text[]) returns int
language plpgsql security definer set search_path = public as $$
declare
  staff_me boolean := is_staff();
  teacher_me uuid := current_teacher_id();
  r meet_call_guests;
  n int := 0;
begin
  perform meet_link_check(p_batch);
  for r in select * from meet_call_guests where batch_id = p_batch and participant_name = any(coalesce(p_participants, '{}')) for update loop
    delete from meet_call_guests where participant_name = r.participant_name;
    insert into google_link_events (action, batch_id, participant_name, display_name, was_student_id, was_teacher_id, by_staff, by_teacher)
    values ('call_unlinked', p_batch, r.participant_name, r.display_name, r.student_id, r.teacher_id,
      case when staff_me then auth.uid() end, case when not staff_me then teacher_me end);
    n := n + 1;
  end loop;
  return n;
end $$;

revoke execute on function meet_person_in_batch(uuid, text, uuid), meet_link_check(uuid),
  link_google_account(uuid, text, text, uuid, text), unlink_google_accounts(uuid, text[]),
  link_call_guest(uuid, date, text, text, text, text, uuid), unlink_call_guests(uuid, text[]) from public, anon;
grant execute on function link_google_account(uuid, text, text, uuid, text), unlink_google_accounts(uuid, text[]),
  link_call_guest(uuid, date, text, text, text, text, uuid), unlink_call_guests(uuid, text[]) to authenticated;
grant execute on function meet_person_in_batch(uuid, text, uuid), meet_link_check(uuid),
  link_google_account(uuid, text, text, uuid, text), unlink_google_accounts(uuid, text[]),
  link_call_guest(uuid, date, text, text, text, text, uuid), unlink_call_guests(uuid, text[]) to service_role;
