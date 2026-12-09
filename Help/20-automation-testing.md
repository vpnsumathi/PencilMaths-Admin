# 20. Automation testing

> Automated checks that the app still works as intended, run before every go-live.
> They are in the **`Automation Testing`** folder at the top of the project, and GitHub runs them for you.

| | |
|---|---|
| **Added** | 6 November 2026 |
| **Checks** | 1581 database checks in 39 files (1241 without the AI folder), plus the app's type check, unit tests (`npm test`), lint and build |
| **Time** | About 2 seconds for the database checks; the whole GitHub run takes 2 to 4 minutes |
| **Touches Staging or Production?** | **No.** Every run builds its own empty test database and throws it away afterwards |

---

## Contents

1. [What is tested](#1-what-is-tested)
2. [Running the tests](#2-running-the-tests)
3. [Before going live](#3-before-going-live)
4. [When a test fails](#4-when-a-test-fails)
5. [Setting it up (once)](#5-setting-it-up-once)
6. [How it works](#6-how-it-works)
7. [Adding a test](#7-adding-a-test)
8. [What is not tested yet](#8-what-is-not-tested-yet)

---

## 1. What is tested

Most of the app's rules live in the database, such as who can see what, batch places and the all-or-nothing saves. So the tests build a database from **every script in `supabase/migrations/` and `supabase/migrations/AI/`** (in date order), fill it with a small set of test people and classes, and check each rule by signing in as each kind of person.

| File | Checks | What it checks |
|---|---|---|
| `10-staff-access` | 37 | Admins see and change everything. Office staff can't add staff, change subjects or reorder the curriculum. Inactive staff, logins with no role and people not signed in see nothing. Dates of birth and hand-in codes are hidden. |
| `20-teacher-access` | 48 | A teacher sees only their own open batches, students, homework and files. They can set and mark homework, add corrected sheets and complete lessons only in their own batches. They can't see parents, enquiries, notes or other teachers, and can't delete homework or change batches or students. Closed batches and teachers marked Left drop out. |
| `30-student-and-family` | 38 | A family login lists its children and switches between them. Dashboard, My homework, handing in and marks work. Students can't read the tables directly. Children who have left drop off. One email can't be both a teacher and a student login. |
| `40-handin-link` | 26 | The WhatsApp link opens the right student and only their homework. Handing in marks it received, with at most 20 files. A marked homework keeps its mark. Old homework drops off, and the link stops working when a student leaves. |
| `50-batches` | 33 | New batches get a code and a lesson plan. Places can't go below the students in a batch, and a full batch is refused. The teacher class-time clash check works for new batches, teacher changes and reopening a closed batch, and a refused save changes nothing. Students follow the batch's teacher. The Batches list figures and Modified dates are right. |
| `60-homework` | 35 | Set homework and its worksheet. Students who join later don't get old homework. Mark completed for topics and Lesson library lessons sends homework once, with a separate maximum mark for each sheet, and refuses a sheet with no worksheet. Marking, and deleting homework with its results. |
| `65-class-link-attendance` | 108 | The Google Classroom link and the attendance register (guide 21): only Classroom and Meet links, Join class check-ins only inside the class times (late after 10 minutes), the register for the right day's students, staff marks are final, a reason for every correction and the change history, one class time per batch per day, and who can see and change what. |
| `66-meet-rooms` | 30 | The Class Schedule page's Meet rooms and Google account links (guide 21 section 12): only the server can write them, one room per batch with a real Meet room name and link, staff read every room and link, a teacher reads only their own batches' rooms and only the links for themselves and their students, students and families see none, each Google account belongs to one student or one teacher, and deleting a batch or student removes their rows.
| `67-class-notes` | 45 | Class notes and documents (guide 22): staff and the batch's teacher add, change and delete them, students see only their own batches' notes, and files stay private. |
| `68-attendance-report` | 45 | The Attendance page and the student card (guide 21 section 10): the tiles, the grid per batch (marks, corrections, students who joined or left), the list and its filters, corrections, what needs attention, the student card's periods, and that teachers see only their own batches and students. |
| `69-classroom-setup` | 24 | The Create Google Classroom button's setup table (guide 21 section 11): only the server can write it, staff read every row, a teacher reads only their own open batches' rows, students and families see none, the class id must come from the batch id and can't be shared, only a Google Classroom address and a plain class code can be saved, and deleting a batch removes its row. |
| `71-extra-classes` | 111 | Extra classes (guide 24): only staff book, change, cancel and restore; the form and clash rules (a time in the past, a teacher who has left, the teacher's weekly classes and other extra classes, a student's other extra classes, back-to-back times, UK summer and winter time) with clear messages, and **Book anyway** only for warnings; two people saving at once (including students added or taken off since the form was opened); a batch class time that starts during the teacher's extra class is refused; Join class only inside the class window (late after 10 minutes); the register (teacher's own classes, staff marks are final, reasons for corrections); cancelling and restoring; a student who leaves (their upcoming classes cancelled, or just them taken off when others remain); the history log; and what teachers, students and families can see. |
| `72-teacher-class-schedule` | 33 | The teacher's Class Schedule (guide 21 section 13): a teacher sees only their own open batches, class times, Meet rooms, today's classes, attendance and extra classes; nothing of another teacher's, a closed batch or a batch looked up by its id; only their own and their students' Google account links (no emails), no parents or teachers list; can't change class times or rooms. A new teacher with no classes gets an empty list, not an error. Moving a batch or an extra class to another teacher moves it between their schedules (and a move that would clash is refused). A teacher who has left, a family and other logins see nothing. |
| `70-students` | 27 | Saving a student creates the family, parent, subjects, batch teacher, folder link and hand-in code. Required fields are checked. A removed subject is ended, not deleted. Leaving gives up the batch place. Only staff can save. |
| `74-lesson-tracker` | 55 | The Lesson Tracker (guide 14 section 12): Easter for each year, Christmas, Maundy Thursday to Easter Sunday and 21 July skipped; only admins set and remove a tracker (not office staff or teachers); staff read every tracker, a teacher only their own batch's, and nobody writes the tables directly; lessons with the same Class No. share one class; every refusal (a class missing, extra or listed twice, a wrong weekday, Christmas Day, Maundy Thursday, 21 July, out of order, a skipped day, a class left without a date, a class not completed left out, a closed batch, a teaching day without a weekly class time, a batch with no class times) leaves the old tracker as it was; planning only the classes not yet done; removing a tracker keeps the class's progress; re-importing saves Class No. and marks a missing lesson removed instead of deleting it; the student Lesson Plan tab gives a student only their own current class (plan, progress, dates, no homework codes), and nothing to other logins, staff, teachers or someone not signed in. |
| `75-meet-check-in` | 72 | The check-in from Google Meet (guide 21 section 15): only the server saves what Meet saw; a student seen in the call is checked in from their first join (late after 10 minutes), Join class presses count only when Meet can't see the class (no room, nobody started the room, Google couldn't be asked), a press-only check-in goes back to Has not checked in at the final check while the press time stays, a Refresh from Meet replaces a wrong link, staff marks are never changed; the teacher is on time up to 5 minutes after the start, late after that, Not seen in Meet or Absent, staff correct it only with a reason; a final check is never asked again; the catch-up list of classes still to check; Needs attention lists classes Meet didn't confirm (not checked, Google couldn't be asked, people who couldn't be identified, not final yet) but not classes from before the check-in started or saved by staff; teachers see only their own classes and records, students and families none. |
| `76-homework-tracker` | 67 | The Homework Tracker (guides 26 and 27): Overdue only after the due date and never without one; on time from the upload date (or the correction date for paper homework); each homework's status, lesson code, worksheet, submitted file, corrected sheet and marked-not-sent flag; Excused left out of the rates; Not given for homework set while the student was in the batch but never given, and nothing for homework set before they joined; Upcoming from the Lesson Tracker (planned date, behind plan, worksheet missing, Not sent once the lesson is completed, no dates without a tracker); the batch grid (every member, term tabs, cells, tiles, whole-year totals); staff read everything, a teacher only their own batch, a student login nothing, and someone not signed in can't call it; one school year at a time (1 September to 31 August; this school year while in a class or the batch is open, a closed batch's last year; each earlier year offered with how many need action; Upcoming only this year); teachers (guide 26 section 9): only their own open batches, the students in them now and those students' homework and files there (not a shared student's class with another teacher, a student who left, another teacher's batch or their own closed batch), lesson details only for their own batches' homework (also in a batch moved up a year group), nothing for a teacher who has left, a student login or someone not signed in. The earlier checks ask for every year, so they pass on any date. |
| `77-dashboard-summary` | 47 | The Dashboard (guide 28): who may ask (staff, a teacher; not a student login or someone not signed in); today's classes, weekly and extra, with the saved Meet check and the teacher's Meet record, and finished classes with no Attendance; the tiles (students, Attendance % from recorded marks with expected and recorded classes, homework on time, enquiries) and their 6-week trends; each Needs you group's count and first items (Attendance not taken, falling behind, absent 3 in a row while still in the batch, Meet check to review, teacher late, To mark without Save & close drafts, Corrected not sent, Lesson Tracker behind, extra classes, student setup, enquiry waiting, batch full); At a glance; a teacher sees only their own batches and no enquiries, places, phones or other teachers; a new teacher with no students yet (as on an empty database) still gets 6 weeks in every trend. Dates are worked out from today, so it passes on any day. |
| `78-messages` | 71 | Messages (guide 29): staff send to one student, a batch, a year group and all current students (left students skipped), each student getting their own copy, and the group send record; empty and too-long messages refused; a teacher, a student and someone not signed in can't send as the office, and nobody can add, change or delete rows directly; the sender's name and side come from the login; a family login sees only the chosen child's messages and unread number, and its replies are marked family login; marking read for the student and for the office (shared by all staff, with who opened it); the 20-an-hour limit; removing only your own message; 50 at a time with Older messages; the batch and year group counts for New message; a closed batch refused and group labels made by the database; read marks only up to the newest message shown; the conversation line never going back in time. |
| `79-student-home` | 37 | The student home page (guide 12 section 3.2): `my_home()` gives a student only their own homework to do (top 3, overdue first, then due date, no due date last) with the total, the same 90-day and current-class rule as `my_dashboard`, homework due this week, extra classes in the next 8 days (not cancelled ones, note only when meant for families), the next lesson per class from the Lesson Tracker, the 2 newest notes and the check-in window; a family login gets the chosen child's; staff, teachers, a student who has left and someone not signed in get nothing. |
| `73-meet-linking` | 49 | Linking people in a Meet call (guide 21 section 14): staff link anyone in a batch; the batch's teacher links only themselves or their batch's current students, in their own open batch, can correct links inside the batch but not take over an account linked to someone outside it, and can't read the account's email; phone and signed-out callers are linked for one call only, on the day of the class, in one batch; Not them? takes links away within the same rules; every link and unlink is in the history, which only staff read; logins can't write the tables directly; students, families, teachers who have left and other teachers can do nothing. |
| `81-lesson-library-delete` | 47 | Deleting from the Lesson library (guide 14 section 13): only admins; a lesson, homework code or whole plan goes only while no class has used it (started or completed, homework sent even to a closed class, a class note, Lesson Tracker dates, question bank work), and a lesson moved back to Not started can go; deleting twice does no harm; a worksheet can always come off, but its Drive file is only offered for the bin when no sent homework or other worksheet uses it; importing again removes an emptied, unsent homework code and keeps a sent code (also when its cell now says another code). |
| `80-bulk-import` | 25 | Only admins can import. A check (dry run) saves nothing. A real import adds teachers, batches and students and matches existing ones. Importing again changes nothing. Files with problems or class-time clashes are refused with a message. |
| `85-gcse-year-groups` | 23 | GCSE - H and GCSE - F: the labels, students saved as GCSE - H / F, Year 13 refused for students, batches, lessons and teachers. Bulk import reads `GCSE-H`, `GCSE - F`, `GCSE Higher` and `Foundation`, and refuses `Year 11`, `Year 13` and unknown years with a message. Nothing is left in Year 13. |
| `86-my-homework-lessons` | 16 | My homework filters (guide 12 section 3.3): `my_homework_lessons()` gives the module, lesson, code, term and position of each Lesson library homework; a family login sees only the child it is showing, and after Switch child only that child's; ordinary homework, homework older than 90 days and homework of a class the child has left are left out; staff and teachers get nothing; not signed in is refused. |
| `90-database-checks` | 10 | Rules for the database as a whole: every table has row-level security switched on, every full-rights function fixes its `search_path`, and every view follows the signed-in person's rules. The fast rule pattern from guide 18 is used, there are 38 teacher rules (29 from guide 15, 2 for the Lesson Tracker, 5 for the question bank, 2 for its skill list, 1 for revision packs), private columns are hidden, the Drive folder table is server-only, and the hand-in link functions work without signing in. |
| `95-question-bank` | 63 | The AI question bank (guide AI-02): drafts and saves, refused saves change nothing, who may start and approve a version (admins and teachers of that subject and year; not operations staff, other years, teachers who have left, students or families), approval for one exact PDF, one approved version at a time, approved versions frozen even in SQL, new question versions only when a question changes, keyword search (word stems, lesson name, filters, current version only, "PDF changed" ignored), discarding a draft, the log, and deleting a lesson. |
| `96-question-bank-skills` | 53 | The AI skill list (guide AI-03): any skill before a list exists, only listed skills after; starting the list from the Lesson library; adding (tidied), retiring and bringing back; extra skills (up to 3, need a main skill, on the list, counted, searched, frozen once approved); who may change it (admins and teachers of that subject and year; not other years, operations staff, teachers who have left or families; never by writing to the table); the AI read log (who may write it, allowed results, kept after a discard). |
| `97-practice-areas` | 16 | Possible areas to practise (guide AI-07): only corrected Lesson library homework in the window counts; not submitted, excused and not-yet-corrected never count; at least 2 corrected homeworks; below the threshold; evidence listed; skills and bank questions from approved worksheets; teachers only for their own batches; office yes; families and signed-out visitors no. |
| `98-revision-packs` | 25 | Make revision pack (guide AI-08): unseen questions on the area's skills from any lesson in the same subject and year, easiest first; homework sent and earlier packs are left out; a question is used once per pack; empty area; save checks (empty, twice, one subject and year, approved only); a copy of each question is kept; Drive file recorded; teachers only for their own students; office yes; families and signed-out visitors no. |
| `99-extra-practice` | 29 | Build with AI extra practice (guide AI-09): its own draft, versions and approval beside the worksheet's; a worksheet question can't move into it; worksheet status shows both; AI log read or build; search labels "Extra"; a student sent the worksheet hasn't seen its extra practice (revision packs use it); practice-area skills from the worksheet only; a new PDF keeps extra practice in the bank but refuses approving an old-PDF draft; teachers yes, families and signed-out visitors no. |
| `100-student-revision-packs` | 26 | Revision packs in the student login (guide AI-08 section 9): a student and a family login see only their own packs; no answers, other accepted answers or mark schemes until staff show them; mark as done and not done; show/hide answers and delete for staff (and, in the database, the student's own teachers), never students or another batch's teacher; signed-out visitors no; delete returns the Drive file and removes its questions. |
| `101-revision-pack-tips` | 17 | Revision pack tips (guide AI-08 section 10): AI tips saved as tidied drafts with the model kept; only areas in the pack, at most 300 characters; students see only approved tips of their own pack (not a brother's or sister's) and can't write them; approving unchanged keeps them as the AI's, a changed tip counts as staff-written; AI never replaces an approved tip; an empty tip removes it; another batch's teacher can't; deleting the pack deletes its tips; signed-out visitors no. |
| `102-question-reports` | 50 | Report a problem with a question (guide AI-11): staff, the subject's teachers and students (own pack, by number) can report; reporting again updates the open report; four reasons, Something else needs a note; draft questions and other years' teachers refused; students can't read reports, only their own via `my_question_reports`; reported and kept-out questions are left out of new packs; Not a problem, Keep out of packs and Put back in packs (admins and the subject's teachers, not office staff); approving a version closes reports only on questions it changed or removed, and leaves Extra practice reports alone; deleting a pack keeps the report; signed-out visitors no. |
| `103-ai-marking` | 61 | AI first-pass marking (guide AI-12): starting a run only with the server's key (even an admin login is refused); no run without files or an approved answer key for the current PDF; one run at a time (4-minute lease), a stopped run recorded as an unclear outcome, the same files never checked twice after a hand-in, at most 10 runs; what the AI is given (key in order, homework code, subject, year, Drive ids, no names); finishing keeps a late answer for the audit but never shows it; staff and the class's teacher read runs, other teachers, families and others don't; saving lines checks every line against the run (marks out of, ? must be decided or hidden, known verdicts, each question once, own student only), marks edited lines `ai_edited`; students see only shown lines, only after a corrected sheet is sent, with what to practise; re-saved lines wait for the next send; an empty list removes them; deleting the homework removes runs and lines. |

The GitHub run also checks the app itself: **type check** (`tsc`), **unit tests** (`npm test`: the Lesson Tracker's dates and holidays and its Excel file, and the check-in from Google Meet: UK summer and winter times, brothers and sisters on one Google account, the time limit and backoff for Google, matching people across calls, when a class is final, the teacher's minutes and drop-outs, about 6 seconds, nothing to set up), **lint** and **build**, the same as `npm run build` on your computer. To run the unit tests yourself: `cd web` then `npm test`.

## 2. Running the tests

**On GitHub (the normal way).** Nothing to install.
- They run **by themselves on every push to `staging`**.
- To run them by hand: GitHub › your repository › **Actions** › **Automation tests** › **Run workflow** › choose `staging` › **Run workflow**.
- The result: a **green tick** means everything passed; a **red cross** means something failed. Click the run, then **Database tests**, to see every check by name. The run's **Summary** page has a table per file.

**On your computer (optional).** You need PostgreSQL 16 installed (it includes `psql`) and Git Bash. Then, in the project folder:
```bash
export PGUSER=postgres PGPASSWORD=<your local Postgres password>
bash "Automation Testing/run-database-tests.sh"
```
To run one area only, add part of its name, for example `bash "Automation Testing/run-database-tests.sh" teacher`.

To check the `Prod Sql` scripts (guide 13, section 4) instead of the migrations: `PROD_SQL=yes bash "Automation Testing/run-database-tests.sh"`. It then runs, one by one, the migrations dated after `20261111000003` (the last one inside `Prod Sql`), as Production will. The AI question bank tests are skipped then, because Prod Sql doesn't include it.

You can also ask Claude in this project to run them on the folder.

> ⚠️ Never point the tests at Supabase. They delete and rebuild their own database. The runner refuses unless `PGHOST` is this computer (`localhost`, `127.0.0.1` or a socket folder), refuses if `PGSERVICE` is set, and refuses a database name without "test" in it. For a test server in a Docker container, set `ALLOW_TEST_HOST=yes` (a Supabase address is still refused).

## 3. Before going live

Add this to the go-live routine (guide 13, section 5):

1. Push your last change to `staging` and wait for **Automation tests** to finish on GitHub › **Actions**.
2. **Only go live on a green tick.** If it's red, fix the problem on `staging` first.

The tests check the migration scripts in your folder. They don't check that a script has been run on Production, so the go-live list in guide 13 is still needed.

## 4. When a test fails

Each failed check says what was expected, for example:

```
✘ A teacher sees only the students in their batch
    got Kim,Lee,Max,Sam, expected Kim,Sam
```

There are two possible reasons:
- **The change broke something.** Fix the code or the script, push again, and check the run is green.
- **The behaviour was changed on purpose,** for example a new rule. Update that check in the same change, so the tests describe how the app should work now.

If a file says **"stopped with an unexpected error"**, a script or a check hit an error nobody expected. The message under it says where.

## 5. Setting it up (once)

1. Put the GitHub workflow file in place. GitHub only runs workflows from `.github/workflows/`, and Claude can't write into that folder on your computer, so the file is in `Automation Testing/setup/`. In PowerShell, in the project folder:
   ```powershell
   New-Item -ItemType Directory -Force .github\workflows
   Copy-Item "Automation Testing\setup\automation-tests.yml" .github\workflows\
   ```
   If you change the workflow later, change both copies (or delete the one in `setup/` once it is in place).
2. Commit `Automation Testing/` and `.github/workflows/automation-tests.yml` and push them to `staging`.
3. On GitHub, open **Actions**. If it asks, press **I understand my workflows, go ahead and enable them**. The first run starts with the push.
4. Optional, recommended: make GitHub refuse a merge into `main` until the tests pass. Go to **Settings › Branches › Add branch ruleset** (or **Add rule**) for `main`, tick **Require status checks to pass**, and choose **Database tests** and **App checks (types, lint, build)**. This only applies when going live through a pull request. With the `git merge` routine in guide 13, step 3 above is the check.

## 6. How it works

| File | What it does |
|---|---|
| `Automation Testing/run-database-tests.sh` | Creates an empty database called `pencilmaths_test`. Runs `database/supabase-stub.sql`, every migration in `supabase/migrations/` and `supabase/migrations/AI/` in date order, `supabase/seed.sql` and `database/helpers.sql`. Then runs each `database/*.test.sql` in its own transaction, which is rolled back, so each file starts from the same data. Prints ✔ or ✘ for each check, and ends with "All N checks passed" or the number that failed. Exit code 1 if anything failed. |
| `database/supabase-stub.sql` | Supabase's basics (the `anon`, `authenticated` and `service_role` roles, `auth.users`, `auth.uid()`), so the migrations run on plain Postgres. **Only for tests.** |
| `database/helpers.sql` | The check functions (`tests.eq`, `tests.ok`, `tests.throws`, `tests.lives`), and `tests.as('teacher1')` to sign in as a test person. |
| `database/fixtures.sql` | The test data: 3 staff, 3 teachers, 4 students and 3 batches, a family login, homework, files and Lesson library lessons. The header lists everyone and every id. |
| `.github/workflows/automation-tests.yml` (copy in `Automation Testing/setup/`) | The GitHub run: **Database tests** on a fresh Postgres 16, and **App checks** with `npm ci`, a security check of the app's libraries (`npm audit`, fails on a high or critical advisory, since 11 Nov), `tsc`, unit tests (`npm test`, since 18 Nov), lint and build (with placeholder settings; this build is never deployed). Node.js 22. |

Signing in as a test person works like Supabase: the test sets the signed-in user and the `authenticated` role, so every database rule applies exactly as in the app.

## 7. Adding a test

When you add a feature or a migration, add its checks in the same change, in the file for that area, or in a new `NN-area.test.sql`:

```sql
-- Sign in as someone from fixtures.sql: admin, office, former, teacher1, teacher2, teacher_left, family, lee, nobody, or null (not signed in).
select tests.as('teacher1');

-- Something should equal something (write the name as what should be true, in plain words).
select tests.eq((select count(*) from students), 2::bigint, 'A teacher sees only the students in their batch');

-- Something should be refused, with part of the error message.
select tests.throws($$select save_batch('{}')$$, 'Only staff', 'A teacher can''t add a batch');

-- Something should work.
select tests.lives($$select set_homework('40000000-0000-0000-0000-000000000001', '{"title": "Extra"}')$$, 'A teacher can set homework');

-- Change data behind the scenes, with no rules, then sign in again.
select tests.as_owner();
update batches set closed_on = current_date where code = 'TB-1';
```

Tips:
- Counts are `bigint`, so write the expected number as `2::bigint`.
- To check how many rows an update changed: `with c as (update … returning 1) select tests.eq(count(*), 0::bigint, '…') from c;`
- Inside `$$ … $$`, `:'name'` variables don't work. Use `format('select f(%L)', :'name')` instead.

## 8. What is not tested yet

- **Screens and clicks.** Browser tests (Playwright) of the main jobs, such as adding a student, creating a batch or marking homework, can go in `Automation Testing/browser/` later. They would run against Staging with test logins.
- **Google Drive and email.** Uploads, folders and invite emails need the real services. Check them by hand with guide 10.
- **Small code helpers,** such as spreadsheet reading and the marking tool's maths (architecture review F9, item 1).

So a short manual check from guide 10 is still worth doing before a big release.
