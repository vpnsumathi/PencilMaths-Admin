-- The "Create Google Classroom" button on the batch page (guide 21, section 11).
-- One row per batch whose Google Classroom class the app created: where the setup has got to, so a press of
-- Finish setup can carry on from the last step that worked (create the class, make it active, invite the teacher).
--
-- Only the server writes this table (with the secret key), right after talking to Google. Staff can read every
-- row; a teacher can read the rows of their own open batches (to see whether they have joined the class).
-- Students never read it: their Join class link is batches.class_link, which the server fills in once the class
-- is active (the class's invite link, so a new student joins the class with their first press).
--
-- Run after 20261113000001_attendance_report.sql. Staging first; on Production at go-live. Safe to run twice.

create table if not exists batch_classrooms (
  batch_id uuid primary key references batches(id) on delete cascade,
  -- The id the app gives the class when it creates it (a Google "alias"). Made from the batch id, so pressing
  -- Create twice, or again after a timeout, finds the same class instead of making a second one.
  alias text not null unique check (alias ~ '^p:batch_[0-9a-f-]{36}$'),
  course_id text unique,                 -- Google's own id for the class, once it exists
  course_state text,                     -- Google's state: PROVISIONED (waiting to be accepted), ACTIVE, ARCHIVED…
  teacher_link text check (teacher_link is null or (length(teacher_link) <= 500 and teacher_link ~ '^https://classroom\.google\.com/[^[:space:]]*$')),
  enrollment_code text check (enrollment_code is null or enrollment_code ~ '^[A-Za-z0-9]{4,20}$'),
  -- The teacher who was invited (the batch's teacher at the time) and how far that invite has got.
  teacher_id uuid references teachers(id) on delete set null,
  teacher_email citext,
  invitation_id text,
  teacher_status text not null default 'none' check (teacher_status in ('none', 'invited', 'joined', 'gone')),
  invited_at timestamptz,
  joined_at timestamptz,
  last_error text check (last_error is null or length(last_error) <= 500),
  checked_at timestamptz,                -- when the app last asked Google, so page loads don't ask every time
  created_by uuid references staff(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

drop trigger if exists batch_classrooms_updated on batch_classrooms;
create trigger batch_classrooms_updated before update on batch_classrooms
  for each row execute function set_updated_at();

alter table batch_classrooms enable row level security;

drop policy if exists classroom_read on batch_classrooms;
create policy classroom_read on batch_classrooms for select to authenticated
  using ((select is_staff()) or batch_id in (select my_batch_ids()));

-- Reading only, for people signed in; writing only for the server (service_role).
revoke all on batch_classrooms from anon, authenticated;
grant select on batch_classrooms to authenticated;
grant all on batch_classrooms to service_role;
