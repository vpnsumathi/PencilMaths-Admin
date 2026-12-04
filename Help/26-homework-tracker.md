# PencilMaths-Admin — Help: Homework Tracker

> One page where admins and office staff pick a Year, a Batch and a Student (and teachers one of their own batches) and see every homework: Assigned, Submitted, Corrected, what is overdue, what was never given, and what is coming next from the Lesson Tracker. For reviewing and checking; nothing on the page changes data.

| | |
|---|---|
| **Last updated** | 22 November 2026 (teachers, section 9) |
| **Where** | Side menu › **Homework Tracker** (`/homework-tracker`), for staff and teachers. Also: batch page header button, student page header button (the teacher's student page too), dashboard **Students falling behind** › **Homework** |
| **Who** | Admins and office staff: every batch. Teachers (since 22 Nov 2026): only their own open batches, the students in them now, and those students' homework in those batches (section 9) |
| **Database** | `supabase/migrations/20261120000001_homework_tracker.sql`: read-only functions and two indexes, no new tables. Then `20261124000001_homework_tracker_teachers.sql` for teachers (section 9). Run on **Staging** first |
| **Design** | [Homework Tracker design](https://claude.ai/artifact/XdsCwyerdsZUqnSTKZKjMA) (19 Nov 2026) |
| **Speed** | One school year at a time; checked with 5 years of test data in [guide 27](27-homework-tracker-speed-audit.md) |

---

## Contents

1. [Using the page](#1-using-the-page)
2. [Statuses and rules](#2-statuses-and-rules)
3. [Upcoming, from the Lesson Tracker](#3-upcoming-from-the-lesson-tracker)
4. [Database](#4-database)
5. [Files](#5-files)
6. [Speed](#6-speed)
7. [How to test (Staging)](#7-how-to-test-staging)
8. [Later](#8-later)
9. [Teachers and security](#9-teachers-and-security)

---

## 1. Using the page

**Filters.** Year › Batch › Student. Choosing one shows the result straight away (a new Year clears Batch and Student; a new Batch clears Student). Batches list open ones first, then a **Closed** group. Students list current members first, then **Left this batch**. The view is in the address (`?year=5&batch=…&student=…`), so a view can be bookmarked or sent to a colleague, and Back works. **Clear** starts again.

**School year.** Both views show one school year (1 September to 31 August). They open on this school year (a closed batch, or a student no longer in a class: their latest year). When there is homework in other years, a **School year** chooser appears under the header (2026-27 (now) · 2025-26 · …); in the Student view a red number on a year = homework there still needing action (Overdue, Submitted or Not given). Tiles, tabs, rates and the grid are all for the year shown, and the year is in the address (`&sy=2025`). This keeps every page the same size however many years there are (guide 27).

**Batch view** (Year + Batch, Student = *All students*):
- Header: batch, teacher, students now, whether the Lesson Tracker is set, **Open batch page**.
- Tiles for the students in the batch now, across the school year's homework (an earlier year: everyone who was in the batch then): Assigned (not due yet), Overdue, Submitted (with how long the oldest has waited), Corrected, Not given, Upcoming in the next 14 days (and how many were never sent; this school year only).
- A tab per term (**Term 1**, **Term 2**, **Term 3**: homework from the Lesson library) and **Other homework** (set by hand). It opens on the tab of the newest homework.
- The grid: one row per student (anyone in the batch during the school year), one column per homework, newest on the left. Each cell is a letter and a colour: **A** Assigned, **O** Overdue, **S** Submitted, **C** Corrected, **E** Excused, **!** Not given (dashed red), an orange ring = marked but not sent yet, **·** = set before they joined (or after they left). Pointing at a cell shows the mark and dates; clicking it opens that homework in the Student view. **Done**, **On time** and **Mark** on the right are for the whole school year shown.

**Student view** (Student chosen):
- Header: name, code, year, their classes in the school year shown (left ones with the date), the dates they have been in this batch; **This batch / All their classes**; **Batch page** (This batch); **Student page**.
- Tiles (each opens its list): Assigned, Overdue, Submitted, Corrected, Excused, Not given, Upcoming (this school year only). Under them: **Completed**, **On time**, **Average mark**, **Corrected after** (average days from Submitted to Corrected). Green from 80%, red under 60%.
- Tabs: **Needs action** (Overdue, Submitted waiting for correction, Not given, corrected but not sent; the page opens here when there is anything in it) · All · Assigned (includes Overdue) · Submitted · Corrected · Excused · Not given · Upcoming.
- The table, newest first with a heading per month: Homework (lesson code and Hw slot when from the Lesson library), Set · Due, Status (and "3 days overdue" / "waiting 2 days"), Submitted (On time / Late by N days; "on paper" when corrected without an upload), Corrected (and "after N days"), Mark (16 / 20 (80%)), Files (Worksheet, Submitted, Corrected sheet: the app fetches the file from Drive; if Drive won't give it to the app, it opens in Google Drive instead, as on the batch page), **🖊️ Mark** for Submitted work, and **Batch page** on each row in All their classes.
- Homework set before the student joined is not listed; a line under the table says how many there were. **Give homework** on the batch page gives one.
- On a phone the table becomes one card per homework, and the grid scrolls sideways with names fixed.

## 2. Statuses and rules

The same words and rules as the rest of the app (guide 09 section 2, dashboard guide 03 section 8.1). The rules are worked out in the database, so every number on the page comes from one place.

| Shown as | Rule | Database |
|---|---|---|
| Assigned | Given, nothing submitted, not past its due date | `pending` |
| Overdue | Assigned and the due date has passed. **No due date = never overdue** (decided 19 Nov 2026, same as the dashboard) | `pending`, `due_on < today` |
| Submitted | Files submitted, waiting for correction | `received` |
| Corrected | Mark entered or corrected sheet sent | `marked` |
| Corrected, not sent | Saved with **Save & close** on the marking page, not sent yet | `homework_markups.draft_file_id` |
| Excused | Left out of every rate | `excused` |
| Not given | Set for the batch while the student was in it (by their enrolment dates), but they have no result row: an audit gap | no `homework_results` row |

**Rates** (Excused left out):
- **Completed** = Submitted + Corrected, out of homework that is done or past its due date (homework not yet due isn't counted, nor is Assigned work with no due date).
- **On time** = in on or before the due date (`received_on`, or `marked_on` for paper homework corrected without an upload), out of work in that had a due date.
- **Average mark** = mean of mark / maximum for corrected homework with a maximum mark.

"Today" is the UK date. Who corrected a homework is not recorded (not needed for now, 19 Nov 2026).

## 3. Upcoming, from the Lesson Tracker

Lesson library homework (Hw-1/2/3) is sent when the teacher presses **Mark completed** on a lesson, so each one is expected on its lesson's planned date in the Lesson Tracker (guide 14 section 12). Upcoming lists every Hw of the batch's active plan lessons that the batch hasn't been given yet:

| Shown as | Meaning |
|---|---|
| Expected 23-Nov-2026 Mon | Lesson not completed yet; its planned date |
| Lesson behind plan: planned … | The planned date has passed and the lesson isn't completed (red) |
| **Not sent** (own list, at the top) | The lesson is completed, but this Hw wasn't ticked, so the class never got it |
| Worksheet missing | No worksheet uploaded in the Lesson library yet, so it can't be sent on the day |
| No date yet | The batch has no Lesson Tracker: the next lessons of the plan, in order |

The next 14 days are shown, with **Show the rest of the year**. Homework set by hand can't be upcoming. Upcoming shows only in this school year's view, and in the Student view only for the classes the student is in now.

## 4. Database

`20261120000001_homework_tracker.sql` (run after `20261119000002_meet_check_in.sql`; safe to run twice):

| Part | Job |
|---|---|
| `enrolments_student_idx`, `enrolments_batch_all_idx` | A student's past classes (guide 19 P9) and a batch's past members (the old index covers current members only) |
| `homework_state(status, due, today)`, `homework_in_on(...)` | The rules of section 2 in one place |
| `homework_school_year(date)` | The school year a date is in (1 September to 31 August; 2026 = 2026-27) |
| `homework_tracker_upcoming(batch)` | Section 3 |
| `homework_tracker_student(student, batch, year)` | The Student view in one JSON answer: the year shown and the years with homework (with how many need action), classes, rows with files, the count set before joining, totals, Upcoming (this school year only). `batch` empty = all their classes; `year` empty = the default in section 1, 0 = every year (for an export and the tests, never the page) |
| `homework_tracker_batch(batch, term, year)` | The Batch view: the year shown and the years with homework, students with the year's totals, the term's homework, compact cells `[sheet, student, state, mark, in, corrected, draft]`, tiles, Upcoming (this school year only). `term` 0 = other homework, empty = the newest homework's term; `year` as above |

All are `security invoker` (the signed-in person's own rules apply: staff every batch, a teacher only their own, students and families nothing), read only, and set `jit = off` (see section 6). Nothing new can be written. An earlier version without the school year is removed if it was run.

`20261124000001_homework_tracker_teachers.sql` (22 Nov 2026; run after `20261123000001_student_home.sql`; safe to run twice) replaces the two view functions with the same answers plus the teacher fixes of section 9: `homework_tracker_lessons(homework ids)` for the lesson details, the Student view reading results and files once, and a better row estimate for `my_batch_ids()` (the list every teacher rule uses), so teacher rules read only the teacher's own batches' homework instead of every homework.

Tests: `Automation Testing/database/76-homework-tracker.test.sql` (67 checks, 21 of them for teachers).

## 5. Files

| File | Job |
|---|---|
| `web/src/app/(portal)/homework-tracker/page.tsx` | The page: filters and the four calls side by side |
| `homework-tracker/query.ts` | Reading and building the address |
| `homework-tracker/BatchView.tsx`, `StudentView.tsx`, `parts.tsx` | The two views, the School year chooser, the status badge and the Upcoming list |
| `homework-tracker/BatchGrid.tsx`, `StudentTable.tsx` | The grid and the student table, as client components so the page sends their data once instead of the finished table twice (guide 27, H3) |
| `homework-tracker/AutoSubmit.tsx` | Shows the result as soon as a filter changes |
| `homework-tracker/tracker.module.css` | Status colours, grid cells, student table (filters, tiles and tabs reuse the Attendance page's styles) |
| `web/src/lib/homework/tracker.ts`, `tracker.test.ts` | Labels, dates (16-Nov-2026 Mon), school years (2026-27), on time / late, filters, Upcoming split, grid layout. `npm test` |
| `web/src/app/(portal)/files/[id]/route.ts`, `web/src/lib/google/drive.ts` | Opens a Worksheet / Submitted / Corrected link (shared with the marking page): the server fetches the file from the PencilMaths Drive. If that fails, staff are sent to the file in Google Drive (their own Google sign-in, as the batch page's links), and the log line `staff file download failed:` gives Google's reason (22 Nov 2026) |
| `components/AppShell.tsx`, `components/icons.tsx` | Menu link and icon (staff menu, and the teacher menu since 22 Nov 2026) |
| `batches/[id]/page.tsx`, `students/[id]/page.tsx`, `_dashboard/HomeworkPanel.tsx`, `dashboard.module.css` | The ways in (the batch page button and the teacher's student page button show for teachers too) |

## 6. Speed

Each view is one database call returning one small answer for one school year, so the page never meets Supabase's 1,000-row limit, never asks Google Drive anything (files open only when clicked), and stays the same size however many years of homework there are. Audited on 19 Nov 2026 with 5 school years of test data (837,000 results, 1.2 million files): every staff call 19–53 ms, the biggest page 0.7 MB (85 KB compressed), ready in 0.2 s on a laptop and under 0.85 s on a slow phone. Before the school year and the other fixes, a student's 5-year history was a 5.4 MB page (3.7 s on a phone). `jit = off` keeps the batch call from taking 2.7 s (guide 18, D5). Details, method and timings: [guide 27](27-homework-tracker-speed-audit.md).

## 7. How to test (Staging)

| Do this | Expected |
|---|---|
| Run `20261120000001_homework_tracker.sql` on Staging | Success (and again: still success) |
| Open **Homework Tracker** before running it | "The database is not ready for the Homework Tracker yet" |
| Year 5 › a batch | Batch view: tiles, term tabs, grid; colours as the legend |
| Point at a cell, then click it | Tooltip with the mark and dates; the Student view opens on that row (highlighted) |
| Choose a student | Student view; **Needs action** opens first if anything needs it |
| A student who joined after some homework was set | Those aren't listed; "N homework were set before … joined" |
| Delete a student's result row for one homework in the SQL editor (test data only) | It shows as **Not given** and in the Not given tile |
| A homework with no due date, never submitted | Assigned, never Overdue |
| Batch with a Lesson Tracker | Upcoming shows Expected dates; a lesson past its date and not completed shows "Lesson behind plan" |
| Mark a lesson completed with Hw-2 unticked | Hw-2 moves to **Not sent** |
| **This batch / All their classes** for a student in two subjects | All their classes lists both, with the class code on each row |
| Student page › **Homework Tracker**; dashboard › **Homework** | Opens that student (All their classes / Needs action) |
| Sign in as a teacher, open `/homework-tracker` | Sent to the dashboard; no menu link |
| Phone width | Table as cards; grid scrolls sideways |
| A student who was in a batch last school year too, **All their classes** | **School year** chooser; 2025-26 shows only last year's homework, tiles and rates; a red number = still needing action |
| A closed batch from last year | Opens on its last school year, no Upcoming |
| Student view › **Worksheet** on any row | The worksheet opens in a new tab (as a file, or in Google Drive); never "Could not open the file from Google Drive" for staff |
| Run `20261124000001_homework_tracker_teachers.sql` (twice) | Success both times |
| Sign in as a teacher with one batch, open **Homework Tracker** in the menu | Their batch opens straight away; no Year list; the header says **Your batch** |
| A teacher with two or more batches | **Your batch** lists only their open batches, each with its year; no other teacher's |
| As the teacher, **Student** list, then a student who also has a class with another teacher › **All your batches** | Only students in the batch now; only this teacher's batches and homework for that student |
| As the teacher, paste the address of another teacher's batch, then of a student not in their batches | "This is not one of your open batches." / "This student is not in any of your batches." |
| As the teacher, a grid cell › **🖊️ Mark**, **Worksheet**, **Batch page**, **Student page** | Each opens (marking, the file through the app, their batch page, their short student page) |
| Teacher's batch page and teacher's student page | Both have a **Homework Tracker** button |

## 8. Later

Download Excel of the current view (or every year: ask the database for year 0 and write the file on the server, guide 27); a print layout for parents' evenings; a "Corrected by" record (`marked_by`) if audits need it; search by name from the filter bar.

## 9. Teachers and security

Since 22 November 2026 teachers have **Homework Tracker** in their menu too.

**What a teacher sees.** **Your batch** lists their own open batches, each with its year (no Year list). A teacher with one batch goes straight to it. The **Student** list has the students in that batch now. The Batch view and Student view are the same as for staff, except that **All your batches** replaces **All their classes**: it lists only the teacher's own batches with that student. **🖊️ Mark**, **Worksheet** / **Submitted** / **Corrected**, **Batch page** and **Student page** open pages the teacher can already use.

**What a teacher doesn't see.** Other teachers' batches; closed batches (as everywhere else for teachers); students who have left their batch, and those students' homework; a student's classes and homework with other teachers; the Lesson library of other year groups (except the lesson code of homework already given to their batch).

**How it is kept safe, layer by layer:**

| Layer | How |
|---|---|
| Who can open the page | The portal lets in only active staff and teachers (students and families go to `/me`, others to No access). The page itself checks `requireStaffOrTeacher`. |
| What data comes back | The page reads only through the signed-in person's own Supabase connection, never the secret key. The tracker functions are `security invoker`, so Postgres applies the teacher rules from guide 15 to every row: batches (their own open batches), enrolments (current members only), students (in their batches), homework, results, pen marks and files (their batches' homework, current students only). The page's own batch and student lists use the same rules. |
| Changing the address | Another batch's or student's id in the address gets nothing from the database. The page says "This is not one of your open batches." or "This student is not in any of your batches." |
| The one exception | `homework_tracker_lessons()` reads the Lesson library past the teacher's year group rule. It exists because in a batch moved up a year group, last year's Lesson library homework lost its lesson code and term for the teacher (guide 27, H7). It is `security definer` but checks each homework itself (staff: any; a teacher: only homework of their own open batches; anyone else: none) and returns only those homework's lesson code, term and Hw slot. |
| Files | Worksheet, Submitted and Corrected open through `/files/<id>`, which uses the same rules. Teachers are never sent to the PencilMaths Google Drive. |
| Changes | The page is read only. Marking and giving homework stay on the batch page, with their own checks. |
| Tests | Database test 76, 21 teacher checks: a student shared with another teacher, a student who left, another teacher's batch, their own closed batch, Upcoming, files, lesson details, a teacher who has left, a student login and someone not signed in. |

**Speed for teachers** (5 years of test data, guide 27): Batch view 35–56 ms, Student view 55–85 ms, against 15–40 ms for staff, because the teacher rules check each row. The worst case is a batch kept open for 5 years. The same script gives `my_batch_ids()` a realistic row estimate, so teacher rules use the batch index instead of reading all 85,000 homework. That saves 15–19 ms each time a query checks results, pen marks or files, on every teacher page, not only this one.
