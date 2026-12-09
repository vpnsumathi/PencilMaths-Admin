-- FRESH START: removes every student, teacher, family, batch and everything tied to them.
-- STAGING ONLY. Never run this on Production: it deletes real families' data and can't be undone.
-- Check the project name at the top of the Supabase dashboard says Staging before pressing Run.
--
-- Removed: students, families, parents (guardians), teachers, batches and their class times, enrolments,
--   lesson plan progress (batch topics and lessons), Lesson Trackers and their dates, classes and attendance (and its
--   change history), extra classes and their history, homework, marks, pen marks, file links (Drive folder links,
--   hand-ins, corrected sheets, homework files), class notes, student notes, Google Classroom and Meet room links,
--   Meet check-in and teacher join records, Google account links for students and teachers and their history,
--   messages, the saved Google Drive folder ids, teachers' Drive file receipts (guide 32), student/family and teacher logins (staff logins are kept), and the
--   codes restart (PM-1001, T001, B-001, extra classes).
-- Kept: staff and their logins (and their Google account links), subjects, curriculum topics, the Lesson library
--   (lessons and worksheets), enquiries. Part 3 removes enquiries too and part 4 the worksheets, if you want.
-- Not touched: anything in Google Drive, Google Classroom or Google Meet (folders, files, classrooms, Meet rooms).
--   Delete those there if wanted.
--
-- Up to date with every database script to 20261126000001 (23 Nov 2026). Safe on a Staging database where some of
-- the newer scripts haven't been run yet: a table that doesn't exist yet is skipped.

begin;

-- 1. The student and teacher logins to remove later (never a staff login).
create temp table logins_to_remove on commit drop as
  select auth_user_id as id from students where auth_user_id is not null
  union
  select auth_user_id from teachers where auth_user_id is not null;
delete from logins_to_remove where id in (select id from staff);

-- 2. Everything tied to people, batches and classes, children first.
-- Extra classes can only be deleted while pm.clearing_data is 'yes' (guide 24): their history goes with them.
select set_config('pm.clearing_data', 'yes', true);
do $$
declare t text;
begin
  foreach t in array array[
    -- Messages (guide 29)
    'messages', 'message_threads', 'message_broadcasts',
    -- Google Meet: teacher join records, Meet checks, phone and signed-out callers, account link history (guide 21)
    'teacher_attendance_changes', 'teacher_class_attendance', 'meet_checks', 'meet_call_guests', 'google_link_events',
    -- Extra classes (guide 24)
    'extra_class_events', 'extra_class_students', 'extra_classes',
    -- Homework, files, attendance, classes, class notes (the first two: AI marking, guide AI-12, Staging AI branch only)
    'homework_question_results', 'homework_ai_checks', 'homework_markups', 'homework_results', 'file_links', 'drive_file_receipts', 'attendance_changes', 'attendance', 'homework_sheets',
    'class_note_students', 'class_notes', 'class_sessions',
    -- Batches: Lesson Tracker, Google Classroom, Meet room, lesson plan, class times, members
    'batch_class_dates', 'batch_trackers', 'batch_classrooms', 'batch_meet_rooms', 'batch_lessons', 'batch_topics',
    'batch_slots', 'enrolments',
    -- People
    'student_notes', 'login_current_student'
  ] loop
    if to_regclass('public.' || t) is not null then execute format('delete from public.%I', t); end if;
  end loop;
end $$;
update enquiries set student_id = null where student_id is not null;
delete from students;      -- also their Google account links (google_people)
delete from guardians;
delete from families;
delete from batches;
delete from teachers;      -- also their Google account links
delete from auth.users where id in (select id from logins_to_remove);

-- The Google Drive folder ids the app saved (PencilMaths, Students, each student's folder, Homework sheets…).
-- The app finds the folders again by name, or makes them, on the next upload. Needed if the app's Google account
-- changes, harmless if not.
delete from drive_folders;

alter sequence student_code_seq restart with 1001;
alter sequence teacher_code_seq restart with 1;
alter sequence batch_code_seq restart with 1;
alter sequence extra_class_code_seq restart with 1;

commit;

-- 3. OPTIONAL: also remove all enquiries (leads). Remove the two dashes at the start of each line below to run it.
-- delete from enquiry_events; delete from enquiry_subjects; delete from enquiries;
-- alter sequence enquiry_code_seq restart with 201;

-- 4. OPTIONAL, only if the app now uses a different Google account for Drive (GOOGLE_REFRESH_TOKEN made with another
--    account): the app can't open worksheets uploaded with the old account ("Google said: 404 File not found"), so
--    forget them and upload them again in the Lesson library. The lessons and homework codes stay.
--    Remove the two dashes at the start of the line below to run it.
-- update lesson_homework set drive_file_id = null, url = null, file_name = null, uploaded_at = null where drive_file_id is not null;

-- Check: every count should be 0 except staff_kept.
select (select count(*) from students) as students, (select count(*) from teachers) as teachers,
  (select count(*) from batches) as batches, (select count(*) from homework_sheets) as homework,
  (select count(*) from file_links) as files, (select count(*) from class_sessions) as classes,
  (select count(*) from drive_folders) as drive_folders, (select count(*) from staff) as staff_kept;
