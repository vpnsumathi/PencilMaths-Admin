-- Class Schedule with live Meet attendance (guide 21, section 12).
--
-- batch_meet_rooms: each batch's Google Meet room, made by the app with its own Google account, so the app can ask
--   Meet who is in the call. The room is kept by its id (spaces/…), not its link: the app asks Google for the
--   current link when someone joins (cached in meeting_uri for a few hours), and staff can recreate the room.
-- google_people: which Google account belongs to which student or teacher. Meet gives a Google account id and a
--   name, never an email, so the app links ids found on the Classroom class list (by email), or staff pick the
--   person once on the Class Schedule page. Nothing here is written by a login: only the server (secret key).
--
-- Staff read both. A teacher reads their own open batches' Meet room. Students and families read nothing.
-- Run after 20261113000002_classroom_setup.sql. Staging first; on Production at go-live. Safe to run twice.

create table if not exists batch_meet_rooms (
  batch_id uuid primary key references batches(id) on delete cascade,
  space_name text not null unique check (space_name ~ '^spaces/[A-Za-z0-9_-]{1,128}$'),
  meeting_uri text check (meeting_uri is null or meeting_uri ~ '^https://meet\.google\.com/[a-z0-9-]{1,64}$'),
  uri_checked_at timestamptz,            -- when the app last asked Google for the room's link
  access_type text check (access_type is null or access_type in ('OPEN', 'TRUSTED', 'RESTRICTED')),
  created_by uuid references staff(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

drop trigger if exists batch_meet_rooms_updated on batch_meet_rooms;
create trigger batch_meet_rooms_updated before update on batch_meet_rooms
  for each row execute function set_updated_at();

alter table batch_meet_rooms enable row level security;
drop policy if exists meet_room_read on batch_meet_rooms;
create policy meet_room_read on batch_meet_rooms for select to authenticated
  using ((select is_staff()) or batch_id in (select my_batch_ids()));

revoke all on batch_meet_rooms from anon, authenticated;
grant select on batch_meet_rooms to authenticated;
grant all on batch_meet_rooms to service_role;

create table if not exists google_people (
  google_user_id text primary key check (google_user_id ~ '^[0-9A-Za-z_-]{1,64}$'),
  student_id uuid references students(id) on delete cascade,
  teacher_id uuid references teachers(id) on delete cascade,
  display_name text check (display_name is null or length(display_name) <= 200),
  email citext check (email is null or length(email) <= 320),
  matched_by text not null check (matched_by in ('classroom', 'staff')),
  linked_by uuid references staff(id) on delete set null,
  linked_at timestamptz not null default now(),
  -- Exactly one person.
  constraint google_people_one_person check ((student_id is null) <> (teacher_id is null))
);
create index if not exists google_people_student_idx on google_people(student_id);
create index if not exists google_people_teacher_idx on google_people(teacher_id);

alter table google_people enable row level security;
drop policy if exists google_people_read on google_people;
create policy google_people_read on google_people for select to authenticated using ((select is_staff()));

revoke all on google_people from anon, authenticated;
grant select on google_people to authenticated;
grant all on google_people to service_role;
