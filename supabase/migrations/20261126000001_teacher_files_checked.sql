-- Teachers can only attach Drive files the app itself uploaded or checked for them (audit R1, guide 32).
--
-- Before this script, a teacher's login could add a row to file_links (a homework sheet or a corrected sheet)
-- or class_notes with ANY Google Drive file id or web link, by calling Supabase directly instead of using the app.
-- Students open those files through the app's own Google connection, so one family could be shown another
-- family's hand-in photo, or a corrected sheet that is really a link to a fake sign-in page.
--
-- Now:
-- 1. The app's server writes a receipt (drive_file_receipts) for each Drive file it uploads or checks for a
--    teacher: the file, the teacher's login and, for a corrected sheet, the student. Only the server can write
--    receipts (no rights for anyone signed in).
-- 2. A check before every insert or change of file_links and class_notes: when a teacher (a signed-in login
--    that is not staff) is behind it, a Drive file needs a receipt for that teacher (for a corrected sheet:
--    for that student too), its web address is rebuilt from the file id, and a corrected sheet can't be a link.
--    Lesson library worksheets (added by admins) can still be sent as homework when a teacher completes a lesson.
--    Staff, the app's server key and scripts are not affected. Homework and class-note links (https://…) that
--    teachers paste stay allowed: they are shown as links, not as files.
--
-- Staging first. Production: after 20261125000001_lesson_library_delete.sql. Safe to run twice.
-- The app works before and after this script runs (before it, receipts are skipped with a log line).

create table if not exists drive_file_receipts (
  file_id text not null check (file_id ~ '^[A-Za-z0-9_-]{10,}$'),
  user_id uuid not null,
  student_id uuid references students(id) on delete cascade,
  created_at timestamptz not null default now()
);
create index if not exists drive_file_receipts_lookup on drive_file_receipts (file_id, user_id);

alter table drive_file_receipts enable row level security;   -- no policies: signed-in users get nothing
revoke all on drive_file_receipts from anon, authenticated;
grant select, insert, delete on drive_file_receipts to service_role;

-- Is a teacher (not staff, not the server, not a script) behind this change?
create or replace function teacher_is_writing() returns boolean
language sql stable security definer set search_path = public as $$
  select auth.uid() is not null and not is_staff()
$$;
revoke execute on function teacher_is_writing() from public, anon, authenticated;

create or replace function drive_receipt_exists(p_file text, p_student uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from drive_file_receipts r
                 where r.file_id = p_file and r.user_id = auth.uid()
                   and (p_student is null or r.student_id = p_student))
$$;
revoke execute on function drive_receipt_exists(text, uuid) from public, anon, authenticated;

create or replace function file_link_teacher_check() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if not teacher_is_writing() then return new; end if;
  if new.owner_type = 'homework_correction' and new.provider is distinct from 'google_drive' then
    raise exception 'A corrected sheet must be a file uploaded through the app.' using errcode = '42501';
  end if;
  if new.provider = 'google_drive' then
    if new.external_id is null or not (
         drive_receipt_exists(new.external_id, case when new.owner_type = 'homework_correction' then new.student_id end)
         -- A Lesson library worksheet (only admins can add those), sent when a teacher completes a lesson.
         or (new.owner_type = 'homework_sheet' and exists (
               select 1 from lesson_homework lh where lh.drive_file_id = new.external_id))) then
      raise exception 'That Google Drive file was not uploaded through the app.' using errcode = '42501';
    end if;
    new.url := 'https://drive.google.com/file/d/' || new.external_id || '/view';
  end if;
  return new;
end $$;
drop trigger if exists file_link_teacher_check on file_links;
create trigger file_link_teacher_check before insert or update on file_links
  for each row execute function file_link_teacher_check();

create or replace function class_note_teacher_check() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if not teacher_is_writing() then return new; end if;
  if new.provider = 'google_drive' then
    if new.external_id is null or not drive_receipt_exists(new.external_id, null) then
      raise exception 'That Google Drive file was not uploaded through the app.' using errcode = '42501';
    end if;
    new.url := 'https://drive.google.com/file/d/' || new.external_id || '/view';
  end if;
  return new;
end $$;
drop trigger if exists class_note_teacher_check on class_notes;
create trigger class_note_teacher_check before insert or update on class_notes
  for each row execute function class_note_teacher_check();

revoke execute on function file_link_teacher_check(), class_note_teacher_check() from public, anon, authenticated;
