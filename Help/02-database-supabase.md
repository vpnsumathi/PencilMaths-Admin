# PencilMaths-Admin — Supabase Database Guide

> What each database script in `supabase/migrations/` does, and what every table is for.
> **Staging:** run every script in name order, then `seed.sql`. **Production:** built from the `Prod Sql/` folder on 12 Nov, then each newer script one at a time, in name order (guide 13 has the list and what has run).
> AI scripts in `supabase/migrations/AI/` are for the `ai/question-bank` branch only and are not covered here (see `AI/02-question-bank.md`).
> Optional test data: `dummy_data.sql` (remove with `clear_dummy_data.sql`). Fresh start on Staging: `clear_all_people_data.sql`.

| | |
|---|---|
| **Last updated** | 2 December 2026 (all 48 scripts, up to `20261128000001_mark_checks.sql`) |
| **Totals** | 46 tables, 4 views, 13 enums |
| **Picture** | The [PencilMaths database map](https://claude.ai/artifact/Cj6FLDuFxiv99nim73BC6u) draws the 20 core tables |

---

## Contents

1. [How the data fits together](#how-the-data-fits-together)
2. [Who can see what](#who-can-see-what)
3. **Part A: the core** — File 1 (tables), File 2 (reports), File 3 (security), File 4 (saving students), `seed.sql`, automatic rules, File 5 (reference data), File 6 (hand-in link), GCSE year groups
4. **Part B: everything added since** — one section per area, with its tables, main functions, script and guide
5. **Part C: what has been retired**
6. [Changing the admin email or password](#changing-the-admin-email-or-password)
7. [Keeping this guide up to date](#keeping-this-guide-up-to-date)

---

## How the data fits together

```
families ─┬─ guardians                 (parent contacts)
          └─ students ─┬─ enrolments ── subjects          (one current enrolment per student per subject)
                       │     └── batches ── teachers
                       │           ├── batch_slots        (weekly times)
                       │           ├── batch_lessons      (lesson plan progress, from the Lesson library)
                       │           ├── batch_trackers ── batch_class_dates   (Lesson Tracker dates)
                       │           ├── class_sessions ── attendance ── attendance_changes
                       │           ├── homework_sheets ── homework_results, homework_markups
                       │           ├── class_notes ── class_note_students
                       │           └── batch_classrooms, batch_meet_rooms, meet_checks,
                       │               teacher_class_attendance  (Google Classroom and Meet)
                       ├─ student_notes, file_links
                       ├─ extra_classes ── extra_class_students, extra_class_events
                       └─ message_threads ── messages            (message_broadcasts = group sends)
lessons ── lesson_homework           (the Lesson library: each subject and year's plan)
enquiries ─┬─ enquiry_subjects       (new-student pipeline; becomes a student when enrolled)
           └─ enquiry_events
staff                                (office logins, linked to Supabase sign-in)
google_people, meet_call_guests,     (who is who in a Google Meet call)
google_link_events
drive_folders, drive_file_receipts   (Google Drive bookkeeping, server only)
login_current_student                (which child a family login is looking at)
```

- **Enrolment** = a student taking one subject. **Batch** = a small class (default 3, max 12) of one subject, year group and teacher. A student can be enrolled with no batch yet; the dashboard flags them.
- Codes are generated automatically: students `PM-1001`, teachers `T001`, batches `B-001`, enquiries `E-201`.
- Times are stored in UTC; class dates are UK calendar dates. Weekdays: 1 = Monday … 7 = Sunday.
- **Files are not in the database.** They are in Google Drive; tables such as `file_links` and `class_notes` only record where each file is.

---

## Who can see what

Every table has row-level security (RLS) switched on: without a rule that matches you, a table returns nothing. Database test 90 fails if any table is missing it.

| Who | How they reach data | What they see |
|---|---|---|
| **Office staff** (admin, operations, head teacher) | Table rules: `(select is_staff())`; some changes `(select is_admin())` only | Everything. Only admins change staff, subjects and the Lesson library |
| **Teachers** | Table rules next to the staff ones, using `my_batch_ids()`, `my_student_ids()` and friends (guide 15, guide 18 D1) | Their own open batches, the students in them and that class's homework, attendance, notes and Meet records. Never families, guardians, enquiries, staff, messages or personal notes. Date of birth and the hand-in code are hidden column by column |
| **Students and family logins** | No table rules at all. Only `my_…` functions (`my_dashboard`, `my_home`, `my_homework`, `my_class_notes`, `my_messages`, `my_lesson_plan` …), which return the signed-in child's data | Their own child only. A family login switches child with `switch_student` |
| **Not signed in** (the WhatsApp hand-in link) | `handin_page` and `handin_target` with the student's secret code | That one child's homework list |
| **The app's server** | The secret key, which skips the rules | Used only where it must be: recording hand-ins, Drive bookkeeping, Google Classroom and Meet results |

---

# Part A: the core (28 Sep to 11 Oct)

## File 1 — `20260928000001_schema.sql`: tables

Creates the structure: enums, tables, indexes and basic automatic rules.

### Enums (fixed lists of allowed values)

| Enum | Values |
|---|---|
| `staff_role` | admin, operations, head_teacher |
| `teacher_status` | active, on_leave, onboarding, left |
| `student_status` | active, trial, paused, leaving, left |
| `enquiry_stage` | new → assessment_sent → assessment_returned → results_shared → confirmed → enrolled (or not_proceeding) |
| `topic_status` | not_started, in_progress, complete |
| `attendance_status` | present, late, absent |
| `homework_status` | pending, received, marked, excused (shown in the app as Assigned, Submitted, Corrected, Excused) |
| `update_channel` | whatsapp, phone, email, marks_sheet, other (how a class update reached us) |
| `note_category` | general, call_log, academic |
| `file_provider` | external_link (pasted URL, phase 1), google_drive (phase 2) |

### Tables

| Group | Table | What it holds |
|---|---|---|
| Reference | `subjects` | The 4 subjects. Id is text (`maths`, `science`, `english`, `eleven_plus`). |
| | `curriculum_topics` | Default lesson-plan topics per subject. **Retired 23 Nov 2026** (see Part C): kept read-only for history. |
| People | `staff` | Portal users. `id` = the Supabase sign-in user. Has `role` and `active`. |
| | `teachers` | Tutors: name, contact, subject, year range, status. `auth_user_id` = the teacher's login (since 27 Oct). |
| | `families` | Groups siblings; holds the WhatsApp group name. |
| | `guardians` | Parent/guardian contacts for a family. Only one `is_primary` per family. |
| | `students` | Pupils: name, year group (1–10, 11 = GCSE - H, 12 = GCSE - F; see the GCSE section), school, status, start/left dates, family. |
| Classes | `batches` | A class group: subject, year group, teacher, capacity, open/closed dates, optional name ("Batch 1", unique per subject and year among open batches; used by Bulk import, guide 16). |
| | `batch_slots` | The batch's weekly times (weekday + start time). |
| | `enrolments` | A student's place in a subject; teacher and batch optional until assigned. Only one active enrolment per student per subject. Ended by setting `ended_on`. |
| | `batch_topics` | Each batch's own copy of the topics. **Retired 23 Nov 2026**: kept read-only for history; the lesson plan is now the Lesson library (`batch_lessons`). |
| | `class_sessions` | One row per class held (one per batch per day): topic covered, how the update came in, notes, who logged it. |
| | `attendance` | Present / late / absent per student per class. |
| Homework | `homework_sheets` | Homework set for a batch: title, set/due dates, max mark. |
| | `homework_results` | Each student's status and mark for a sheet. |
| Enquiries | `enquiries` | New-student enquiries: child, parent contact, stage, assessment score (0–100). Links to `students` once enrolled. |
| | `enquiry_subjects` | Subjects an enquiry is interested in. |
| | `enquiry_events` | History of stage changes (when, by whom). |
| Other | `student_notes` | Notes on a student (general, call log, academic) with author. |
| | `file_links` | Links to files/folders (student folder, homework, assessment). One folder per student. Google Drive ready. |

**Design notes:** parent contacts live in `families`/`guardians`, not `students`, so a future teacher login can be denied them. Deleting a student also deletes their enrolments, attendance, results, notes and files (`on delete cascade`).

---

## File 2 — `20260928000002_views_and_functions.sql`: reports

Ready-made queries the app reads like tables. Views use the signed-in user's permissions (`security_invoker`), so security rules still apply.

| Name | Type | What it gives |
|---|---|---|
| `expected_classes(from, to)` | function | Every class that *should* have happened between two dates (from batch slots), with the logged session if there is one. Spots missing class logs. |
| `student_stats` | view | Per student: attendance % and homework % over the last 28 days, and last class date. |
| `student_list` | view | One row per student for the Students screen: subjects, teachers, batches, "missing teacher/batch" flags, attendance and homework %. |
| `batch_list` | view | One row per batch: subject, teacher, members, schedule (e.g. `Mon 17:00`), lesson plan done/total, last class, homework waiting to be marked. Rewritten by five later scripts; since 23 Nov the lesson plan columns count Lesson library lessons. |
| `seed_batch_topics` | trigger | ~~When a batch is created, copies the curriculum topics into `batch_topics`.~~ Removed 23 Nov 2026 (topics retired). |

---

## File 3 — `20260928000003_security.sql`: who can see what

Turns on **row-level security (RLS)** for every table. Without a matching rule, nobody can read or change anything.

| Rule | Effect |
|---|---|
| `is_staff()` | True if the signed-in user has an **active** row in `staff`. |
| `is_admin()` | True if that staff row also has role `admin`. |
| All tables except `staff` | Active staff can read and change everything. |
| `staff` table | Active staff can read it; only **admins** can add, change or remove staff. |

Also lets signed-in users run `expected_classes`. **Result:** a user who is signed in but not in `staff` sees nothing, which is why the app shows 0 rows until your `staff` row exists.

> **Since `20261106000001_faster_database.sql` (6 Nov 2026):** these rules read `(select is_staff())` and `(select is_admin())`, so the check runs once per query instead of once per row. Who can do what is unchanged. See `18-database-performance-review.md`.

---

## File 4 — `20260928000004_student_functions.sql`: saving students

| Name | Type | What it does |
|---|---|---|
| `student_left_release_places` | trigger | When a student's status changes to `left`: removes them from their batches (frees the places, keeps teacher history) and sets `left_on`. Changing back clears `left_on`. |
| `save_student(p jsonb)` | function | Creates or updates a student in **one step**: student, family, primary guardian, subjects (adds, updates, ends removed ones) and folder link. Checks: staff only, first/last name required, at least one subject, no duplicate subjects. Returns the student id. |
| `teacher_list` | view | One row per teacher for the Teachers screen: subject, year range, status, open batch count, active student count. |

---

## `seed.sql`: starting data

Reference data only, no test pupils.

| Subject | Topics |
|---|---|
| Maths | 16 |
| Science | 14 |
| English | 12 |
| 11+ Prep | 12 |

Re-running is safe for `subjects`. ⚠️ Re-running would **duplicate** the curriculum topics (the duplicate check does not work because their `year_group` is empty), so run it only once.

---

## Automatic rules (triggers) at a glance

| When | What happens | File |
|---|---|---|
| A teacher, family, student, batch, enrolment or enquiry is updated | `updated_at` set to now | 1 |
| An enrolment is saved with a batch | Batch must be the same subject; enrolment's teacher copied from the batch | 1 |
| A batch's places would be exceeded | Refused with a message (27 Oct) | Part B |
| A teacher would get two classes at the same day and start time | Refused (5 Nov) | Part B |
| A mark is outside 0 to the maximum, or above 100 | Refused (24 Nov) | Part B |
| A student's status becomes `left` | Batch places released; `left_on` set | 4 |

---

## File 5 — `20261007000001_reference_data_admin_only.sql`

Subjects and curriculum topics: **all staff can read, only admins can change** (replaces file 3's "all staff" rule for these two tables). Used by the Subjects screens (`03-core-admin-screens.md`).

| Name | Type | What it does |
|---|---|---|
| `staff_read` / `admin_write` | rules | Read for active staff; insert/update/delete for admins |
| `move_curriculum_topic(id, 'up'|'down')` | function | ~~Swaps a topic with its neighbour.~~ Removed 23 Nov 2026 (topics retired). |

---

## File 6 — `20261011000001_homework_handin.sql`

The WhatsApp hand-in link (`08-homework-handin-link.md`). Families aren't signed in, so they reach data only through these functions, which run with full rights (`security definer`) but only for the student whose secret code is given.

| Name | Type | What it does |
|---|---|---|
| `students.handin_code` | column | 32 random characters, unique; every student gets one |
| `handin_page(code)` | function | First name + homework from current batches (last 90 days) with status, mark and file count |
| `handin_target(code, sheet)` | function | Checks code and homework belong together; returns the Drive folder id and file count |
| `handin_record(code, sheet, file…)` | function | Adds a `file_links` row (`homework_submission`) and marks the result received (marked stays marked); max 20 files |
| `grant execute … to anon` | permission | Lets phones that aren't signed in call them |

> **Since `20261111000003_handin_server_only.sql` (11 Nov 2026):** `handin_record` can only be called by the app's server, after it has uploaded the file to Drive itself, and the saved address is built from the Drive file id. A WhatsApp link can no longer record a link to any website (guide 23, E2).

---

## GCSE year groups — `20261108000001_gcse_year_groups.sql`

(Listed here because it changes the core tables' year numbers. It was added in Part B's time.)

Added 8 November 2026. Year 11, Year 12 and Year 13 are replaced by **GCSE - H** (Higher) and **GCSE - F** (Foundation), in that order.

| Stored number | Shown as | Short (lists, charts) | Lesson library codes |
|---|---|---|---|
| 1 to 10 | Year 1 … Year 10 | Y1 … Y10 | `Y5-…` |
| 11 | GCSE - H | GCSE-H | `GH-…` |
| 12 | GCSE - F | GCSE-F | `GF-…` |
| 13 | not allowed any more | | |

| Name | Type | What it does |
|---|---|---|
| `year_label(n)` | function | 5 → `Year 5`, 11 → `GCSE - H`, 12 → `GCSE - F` (used in Bulk import messages). The app has the same words in `lib/options.ts` (`yearLabel`, `yearShort`). |
| `import_year(text)` | function | Reads a spreadsheet's Year cell: `Year 5` / `5` → 5, `GCSE-H` / `GCSE - H` / `GCSE Higher` / `Higher` → 11, the same for F / Foundation → 12. `Year 11` comes back as 11, and `bulk_import` then refuses it with "Use GCSE-H or GCSE-F". |
| year checks | checks | `students`, `batches`, `enquiries`, `lessons`, `curriculum_topics` and teachers' lowest/highest year: 1 to 12. |
| `bulk_import` | function | Same as guide 16, with the new year reading and the labels in its messages. |

> ⚠️ **The script deletes everything in Year 11, 12 and 13** (asked for on 8 Nov 2026): those students with their subjects, homework results, hand-ins, notes and file rows (and their family and parents when the family has no other student), Year 11–13 batches with their class times, lesson plan and homework, Year 11–13 enquiries, and Year 11–13 Lesson library lessons and curriculum topics. A student of another year placed in a Year 11–13 batch keeps the subject but has no batch. Teachers are kept; a year above 12 becomes GCSE - F. Google Drive files and logins are not deleted. **It can't be undone.**

**See what will be deleted** before running it (Supabase › SQL Editor):

```sql
select 'students' as what, count(*) from students where year_group >= 11
union all select 'batches', count(*) from batches where year_group >= 11
union all select 'enquiries', count(*) from enquiries where year_group >= 11
union all select 'Lesson library lessons', count(*) from lessons where year_group >= 11
union all select 'curriculum topics', count(*) from curriculum_topics where year_group >= 11
union all select 'teachers above 12', count(*) from teachers where year_min > 12 or year_max > 12;
```

Then run the script. It is safe to run twice. After it, add the GCSE students and batches again (by hand or with Bulk import, writing `GCSE-H` / `GCSE-F` in the Year column) and import the GCSE lesson plans in the Lesson library with `GH-` / `GF-` codes.

---


---

# Part B: everything added since (20 Oct to 28 Nov)

Each area lists its tables (new or changed), the main functions the app calls, the script and the guide that explains it in full. Script names are dated by build order; a few are dated a day or two ahead of when they were written.

## Logins for students, families and teachers

| Name | Type | What it does |
|---|---|---|
| `students.auth_user_id` | column | Links a student (or several brothers and sisters) to one login |
| `login_current_student` | table | Which child a family login is looking at. No rules: only the functions use it |
| `current_student_id()`, `my_students()`, `switch_student()` | functions | The child being looked at, the children on this login, and switching between them |
| `my_dashboard()`, `my_homework()`, `my_homework_file()` | functions | The student's classes, homework (with sheet and handed-in files) and opening a file |
| `teachers.auth_user_id`, `current_teacher()` | column, function | Links a teacher to a login |
| `student_private(id)` | function | Date of birth and hand-in code, for staff only |
| `login_kind_check` | trigger | One login can't be both a teacher and a student |

Scripts: `20261020000001_student_login`, `…0003_student_dashboard_tiles`, `…0005_student_class_schedule`, `…0006_student_handed_in_files`, `20261027000002_family_login`, `20261027000004_teacher_login`. Guides 12 and 15.

## Homework, marking and the Homework Tracker

| Name | Type | What it does |
|---|---|---|
| `homework_results` | rule | A student gets a homework only if they have a result row for it, so a new student doesn't see old homework (23 Oct) |
| `homework_markups` | table | The pen marks, text, ticks and crosses behind a corrected sheet, so marking can be reopened, plus a saved-but-not-sent draft mark and file |
| `set_homework`, `complete_lesson` | functions | Set a homework (or send Hw-1/2/3 from a completed lesson) for every student in the batch in one step; each sheet can have its own maximum mark |
| `homework_state`, `homework_tracker_batch`, `homework_tracker_student`, `homework_tracker_upcoming`, `homework_tracker_lessons` | functions | The Homework Tracker. Read only, one school year at a time; teachers see their own batches through the normal rules |
| `check_mark_within_max`, `check_max_above_marks`, `markup_data_ok` | checks | A homework is out of at most 100; a mark is from 0 to the maximum; a maximum can't drop below a mark given; pen marks must have the page's shape (at most 20,000 marks, 2 MB) |

Scripts: `20261020000002_homework_sheet_files`, `20261023000001_homework_for_new_students`, `20261027000003_homework_marking`, `20261103000001_atomic_saves`, `20261105000002_lesson_homework_marks`, `20261120000001_homework_tracker`, `20261124000001_homework_tracker_teachers`, `20261128000001_mark_checks`. Guides 09, 26, 27.

## Lesson library and Lesson Tracker

| Name | Type | What it does |
|---|---|---|
| `lessons` | table | The plan for each subject and year: term, module, lesson code (`Y5-T1L1`), Class No., and `active` (false once a lesson leaves the spreadsheet) |
| `lesson_homework` | table | Each lesson's Hw-1/2/3 sheets (codes like `Y5-A001`) and their Drive files |
| `batch_lessons` | table | Each batch's progress through its plan: Not started, In progress, Completed |
| `batch_trackers`, `batch_class_dates` | tables | The Lesson Tracker: a start date and teaching days per batch, and a planned date for every class |
| `import_lessons` | function | Imports a "Term Lesson Plan" spreadsheet |
| `set_lesson_tracker`, `lesson_tracker_plan`, `my_lesson_plan` | functions | Set the dates (skipping holidays, with `easter_sunday`), show the plan with dates, and the student's own plan |
| `delete_lesson`, `delete_lesson_homework`, `delete_lesson_plan`, `remove_lesson_worksheet` | functions | Admins delete something only while no class has used it ("history wins") |

Scripts: `20261020000004_lesson_plan_status`, `20261024000001_lesson_planner`, `20261119000001_lesson_tracker`, `20261125000001_lesson_library_delete`. Guide 14 (section 12 Tracker, section 13 delete).

## Batches and Bulk import

| Name | Type | What it does |
|---|---|---|
| `batch_capacity_check`, `enrolment_capacity_check` | triggers | A batch never holds more students than its places |
| `batches.name` | column | Optional name ("Batch 1") so Bulk import finds the same batch again |
| `bulk_import(rows, dry_run)` | function | Students, batches, teachers and class times from a spreadsheet. A dry run (the default) saves nothing; running the same file twice changes nothing |
| `save_batch` | function | A batch and its class times saved together |
| `check_teacher_times` | check | A teacher can't have two classes on the same day at the same start time (exact match only; open batches and extra classes) |
| `created_at`, `updated_at` | columns | On subjects too; "modified" only moves when something really changes |

Scripts: `20261027000001_batch_capacity`, `20261102000001_bulk_import`, `20261103000001_atomic_saves`, `20261103000002_created_modified_dates`, `20261105000001_teacher_time_clash`. Guides 03 and 16.

## Google Drive bookkeeping

| Name | Type | What it does |
|---|---|---|
| `drive_folders` | table | Drive folder ids the app has made, so it doesn't search by name each time. Server only; safe to empty |
| `drive_file_receipts` | table | A receipt for each Drive file the app uploaded or checked for a teacher. Server only |
| `file_link_teacher_check`, `class_note_teacher_check` | checks | A teacher can attach only files that have a receipt, so they can't point a family at someone else's file or a fake page |

Scripts: `20261103000003_drive_folder_ids`, `20261126000001_teacher_files_checked`. Guides 06 and 32 (R1).

## Attendance, Google Classroom and Google Meet

| Name | Type | What it does |
|---|---|---|
| `batches.class_link` | column | The class's Classroom or Meet address. Students get it only by pressing Join class |
| `attendance.source`, `joined_at`, `marked_by` | columns | How a mark was set (`attendance_source`: auto, link, staff) and when the student joined |
| `attendance_changes` | table | Every change to a mark: from, to, why, who, when |
| `join_class`, `batch_register`, `save_register`, `class_window` | functions | Join class within the class time, the register, and saving it. A staff or teacher change is final |
| `attendance_summary`, `attendance_grid`, `attendance_list`, `student_attendance` | functions | The Attendance page, its CSV and the student card. Read only |
| `batch_classrooms` | table | Each Google Classroom the app created, and how far its setup got |
| `batch_meet_rooms` | table | Each batch's own Meet room, kept by its id |
| `google_people` | table | Which Google account belongs to which student or teacher |
| `meet_call_guests`, `google_link_events` | tables | People who joined by phone or signed out, linked for one call, and the history of links |
| `meet_checks` | table | Each class's saved Meet check (who was in the call) |
| `teacher_class_attendance`, `teacher_attendance_changes` | tables | Whether the teacher joined, how late, minutes and drop-outs (record keeping, not assessment) |
| `save_meet_check`, `meet_checks_due` | functions | Save what Meet saw; list classes still to check (used by the nightly job) |

Scripts: `20261111000001_class_link_attendance`, `20261113000001_attendance_report`, `20261113000002_classroom_setup`, `20261114000001_meet_rooms`, `20261118000001_meet_linking`, `20261119000002_meet_check_in`. Guides 21 (sections 10 to 15) and 25.

## Class notes and documents

| Name | Type | What it does |
|---|---|---|
| `class_notes` | table | Notes, documents and links on a batch, or a personal note for chosen students (no batch). Files are in Drive |
| `class_notes.audience` | column | `batch` (everyone in the batch now) or `students` (only those chosen) |
| `class_note_students` | table | Which students a note is for |
| `add_class_note`, `my_class_notes`, `my_class_note_file`, `student_class_notes` | functions | Add a note; the student's Class Notes tab and opening a file; the student page card |

Scripts: `20261111000002_class_notes`, `20261117000001_class_notes_for_students`. Guide 22.

## Extra classes

| Name | Type | What it does |
|---|---|---|
| `extra_classes` | table | One-off classes: subject, teacher, start and length (UK time), type (`extra_class_kind`), optional batch, own Meet room, cancelled (`extra_cancel_asked_by`), and a version number so two people can't overwrite each other |
| `extra_class_students` | table | Who is on it, each student's mark and portal check-in, and the class they missed |
| `extra_class_events` | table | The class's history. Extra classes are never deleted, only cancelled |
| `extra_class_list`, `extra_class_detail`, `extra_class_attention`, `cancel_extra_class` | functions | The Extra classes page, a class page, Needs attention and cancelling |

Script: `20261115000001_extra_classes` (the largest, 70 KB). Guide 24.

## Messages

| Name | Type | What it does |
|---|---|---|
| `message_threads` | table | One private conversation per student with the office |
| `messages` | table | Each message, from staff or from the student or family login |
| `message_broadcasts` | table | A message sent to many students at once, saved as one copy in each student's conversation |
| `send_messages`, `send_my_message`, `my_messages`, `office_unread_count`, `mark_thread_read` | functions | Sending, the student's view, unread numbers, marking read |

Teachers have no part in messages: there are no teacher rules, so they see nothing. Script: `20261122000001_messages`. Guide 29.

## Dashboard and the student home page

No tables: two ready-made answers for the staff Dashboard (`dashboard_today`, `dashboard_summary`) and one for the student home page (`my_home`). Each reads a fixed date window, so the pages never fetch rows. Scripts: `20261121000001_dashboard_summary`, `20261123000001_student_home`. Guides 28 and 12 (section 3.2).

## Speed

`20261106000001_faster_database` rewrote every staff and teacher rule to work out "my batches" once per question instead of once per row, and added indexes. Same rows for everyone; the Students list went from 31.2 s to 0.05 s on large test data. New rules should be written the same way: `(select is_staff())` and `col in (select my_batch_ids())`. Guide 18.

---

# Part C: what has been retired

| What | When | What is kept |
|---|---|---|
| Curriculum topics as the lesson plan (`curriculum_topics`, `batch_topics`, `seed_batch_topics`, `complete_topic`, `move_curriculum_topic`) | 23 Nov 2026, `20261127000001_retire_curriculum_topics` | The two tables and their rows, read-only, so older homework and class notes still show their topic |
| Year 11, 12 and 13 | 8 Nov 2026, `20261108000001_gcse_year_groups` | Replaced by GCSE - H and GCSE - F (Part A) |
| Hand-ins recorded from the browser (`my_handin_record`, anonymous `handin_record`) | 11 Nov 2026, `20261111000003_handin_server_only` | The hand-in link still works; the server records the file |

---

## Changing the admin email or password

Added 22 Nov 2026. Nothing in the code holds the admin email: the app finds a staff member by their login's ID (`staff.id` = the Supabase login id, see `web/src/lib/auth.ts`), so changing the email keeps admin access. Do it on **Staging first**, check you can sign in, then repeat on **Prod** if wanted.

### Change the password

1. Sign out, open the login page and click **Forgot password**.
2. Enter the current admin email, open the link in the email, and set the new password (at least 8 characters).

### Change the email

1. Open the Supabase project (Staging or Prod) › **SQL Editor**.
2. Run this, with the old and new emails filled in:

```sql
update auth.users
   set email = 'new@example.com', email_confirmed_at = now()
 where email = 'old@example.com';

update auth.identities
   set identity_data = identity_data || jsonb_build_object('email', 'new@example.com')
 where provider = 'email'
   and user_id = (select id from auth.users where email = 'new@example.com');

update public.staff set email = 'new@example.com' where email = 'old@example.com';
```

3. Sign out and sign in with the new email and the same password.

> ⚠️ The new email can't already belong to another login (a student, family or teacher). If it does, the first update fails and nothing changes.


---

## Keeping this guide up to date

When a new script adds or changes a table:

1. Add it to the right area in Part B (or a new area), and to the picture in "How the data fits together".
2. Change the **Last updated** and **Totals** lines at the top.
3. If the table holds people or class data, add it to `supabase/clear_all_people_data.sql` too.
4. Add a change log entry in `01-project-guide.md`.
