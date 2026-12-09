# PencilMaths-Admin — Help: Lesson planner

> Each year's lesson plan (terms, modules, lessons and three homework worksheets per lesson) lives in the **Lesson library**.
> On a class's batch page, teachers pick a term and module, move lessons through Not started → In progress → Completed,
> and completing a lesson sends the chosen worksheets to every student. Staff mark them and can upload a corrected sheet.

| | |
|---|---|
| **Last updated** | 22 November 2026 (Deleting from the Lesson library, section 13) |
| **Pages** | `/lesson-library` and `/lesson-library/<lesson>` (admin), batch page › **Lesson plan**, student **My homework** |
| **Database script** | `supabase/migrations/20261024000001_lesson_planner.sql`; Lesson Tracker `20261119000001_lesson_tracker.sql`; deleting `20261125000001_lesson_library_delete.sql` (Staging first, Prod at go-live) |
| **Source files** | `Lesson planner/Term Lesson Plan - Year 5.xlsx` and `Lesson planner/Year 5 Term 1 worksheets/` |
| **Plan** | `plans/lesson-planner.md` and `plans/lesson-tracker.md` in the Claude project |

---

## Contents

1. [The whole flow](#1-the-whole-flow)
2. [Set-up (once per year group)](#2-set-up-once-per-year-group)
3. [Teaching: the batch page](#3-teaching-the-batch-page)
4. [Marking and corrected sheets](#4-marking-and-corrected-sheets)
5. [Database](#5-database)
6. [Files and code](#6-files-and-code)
7. [How to test](#7-how-to-test)
8. [Troubleshooting](#8-troubleshooting)
9. [Batch page layout](#9-batch-page-layout)
10. [Change history](#10-change-history)
11. [Later](#11-later)
12. [Lesson Tracker: a date for every class](#12-lesson-tracker-a-date-for-every-class)
13. [Deleting from the Lesson library](#13-deleting-from-the-lesson-library)

---

## 1. The whole flow

```
Admin: Lesson library ─ import spreadsheet ─ upload worksheets (Y5 - A001.pdf …)
                                   │
Teacher: batch page › Term › Module › lesson: Start → Mark completed
                                   │  pop-up: tick Hw-1 / Hw-2 / Hw-3, dates, mark → Send
                                   ▼
Student: My homework › To hand in › 📄 worksheet › Hand in (photos/files → one PDF)
                                   │
Staff: batch page › Upload Homework › File 1 › mark + corrected sheet › Save
                                   ▼
Student: My homework › Marked › ✅ mark · 📎 their file · ✏️ corrected sheet
```

---

## 2. Set-up (once per year group)

1. Run `20261024000001_lesson_planner.sql` in the **Staging** Supabase SQL Editor (after `20261023000001`).
2. Sign in as an **admin** › sidebar **Lesson library**.
3. **Import a lesson plan:** Subject **Maths**, Year **5**, choose `Term Lesson Plan - Year 5.xlsx` › **Import**.
   - It reads the sheets named **Term 1/2/3**, the row with the **Lesson Code** heading, and every lesson under it.
   - Year 5 gives: 3 terms, 8 modules, 95 lessons, 285 homework codes.
   - Codes are saved without spaces: `Y5 - T1L1` → `Y5-T1L1`.
   - Lesson codes must start with the year: `Y5-` for Year 5, **`GH-`** for GCSE - H and **`GF-`** for GCSE - F (since 8 Nov 2026; Year 11–13 lessons were removed). GCSE worksheets go to `Homework library/Maths GCSE - H` (or `GCSE - F`).
   - Importing again (after editing the spreadsheet) updates names, modules and order and adds new lessons. Nothing is deleted. If a lesson's Hw code changes, that slot's worksheet is cleared so the right one can be uploaded.
4. **Upload worksheets:** choose all PDFs in `Year 5 Term 1 worksheets` at once › **Upload**. Each file name is its code (`Y5 - A001.pdf` → `Y5-A001`). They go to Google Drive › `PencilMaths/Homework library/Maths Year 5`. A file uploaded again replaces the old one.
5. The table below shows each lesson's Hw-1/2/3 as **✅** (worksheet ready, click to open) or **⚠️** (no worksheet yet).

> Worksheets must be uploaded through this page. The app's Google access only reaches files it uploaded itself, so PDFs copied into Drive by hand can't be sent.

---

## 3. Teaching: the batch page

Any class whose **subject and year** are in the library (e.g. a Maths Year 5 batch) shows the new **Lesson plan**. Other classes keep the old topic list.

- **Term** and **Module** dropdowns. The page opens on where the class is: the lesson in progress, otherwise the next one not completed.
- A line shows progress: "Term 1: 3 of 31 lessons completed. Now on Y5-T1L4 …".
- Each lesson shows its code, name, Hw codes (⚠️ = no worksheet), what was already sent, its status and buttons:

| Status | Buttons |
|---|---|
| Not started (grey) | **Start** |
| In progress (**solid green label, row shaded green**) | **Mark completed**, **Undo** (back to Not started) |
| Completed (with date) | **Undo** (back to In progress; homework already sent stays) |

**Mark completed** pop-up:
- Hw-1, Hw-2, Hw-3 with **View**. Hw-1 is ticked. Tick any you want to send.
- A sheet without a worksheet, or already sent to this class, can't be ticked.
- Each ticked homework has its own **out of** box (the maximum mark, 10 to start with), so Hw-1 can be out of 10 and Hw-2 out of 20. Leave a box empty for no maximum mark.
- **Set on** (today) and **Due on** (+5 days) are shared by all the ticked homework.
- **Complete and send** creates one homework per ticked sheet, titled e.g. `Digits and their places · Hw-1 (Y5-A001)`, with the worksheet attached, for every student in the class now. With nothing ticked, the lesson is just marked completed.

### 3.1 Students who join late: giving past homework

Homework only goes to the students in the class **when it is set**. A student who joins later gets every homework from then on, but none of the older ones, unless staff give it to them:

- **For one student, several homework at once:** in the **Students** box, a student who is missing older homework has **Give past homework (3)** (the number of homework they don't have). It opens a pop-up listing that homework with **all ticked**. Untick any they shouldn't do › **Give ticked homework**. They appear under the student's **To hand in** straight away, with their worksheets.
- **For one homework:** open it under **Upload Homework**. Below the table, **Not given to** lists students who joined after it was set, each with **Give homework**.

Either way, the student then appears in that homework's table as **Not handed in**, and the button disappears once they have everything.

---

## 4. Marking and corrected sheets

Batch page › **Upload Homework** › open a homework (the latest active one is already open):
- **File 1, File 2…**: the student's hand-in (opens in Google Drive, download from there).
- Enter the **mark**, optionally choose the **corrected sheet** (PDF or photo) in the box next to it, then **Save** (one button saves both). Or **Excuse**.
- The corrected sheet goes into the student's Drive `Homework` folder as `2026-10-24 18.30 <title> - corrected.pdf` and shows as **✏️ Corrected** in the Files column.
- For a homework already marked, choose a file and **Save** with the mark box left as it is (or empty) to add a corrected sheet.

The student sees the mark on their dashboard under **Recently marked** (for 14 days) and on **My homework › Marked**, with the corrected sheet under "Corrected by your teacher".

> Saving the mark is what makes it **Marked**. A corrected sheet on its own doesn't mark the homework.

---

## 5. Database

| Table | Holds |
|---|---|
| `lessons` | subject, year, term (1–3), module, `code` (unique, `Y5-T1L1`), name, position in the term |
| `lesson_homework` | 3 per lesson: `slot` (1–3), `code` (unique, `Y5-A001`), `drive_file_id`, `url`, `file_name` |
| `batch_lessons` | per class and lesson: `status` (not_started / in_progress / complete), `started_on`, `completed_on`. No row = Not started |
| `homework_sheets.lesson_homework_id` | which library sheet a homework came from; unique per batch, so it is never sent twice |
| `file_links` owner_type `homework_correction` | a corrected sheet: `owner_id` = homework, `student_id` = student |

- **Rules:** all staff read the library; only admins change it. All staff can change `batch_lessons`.
- **`import_lessons(subject, year, lessons)`**: admin only; adds or updates lessons by code and their homework slots in one go.
- **`my_homework()`** now also returns `corrected`; **`my_homework_file()`** lets a student open their own corrected sheets.

---

## 6. Files and code

| File | Job |
|---|---|
| `supabase/migrations/20261024000001_lesson_planner.sql` | Tables, rules, `import_lessons`, student functions |
| `web/src/lib/lessons/xlsx.ts` | Small `.xlsx` reader (unzips the file and reads cells; no extra library) |
| `web/src/lib/lessons/plan.ts` | Reads the Term sheets into lessons; checks for missing or repeated codes; `cleanCode` |
| `web/src/app/(portal)/lesson-library/page.tsx` | Lesson library page: import form, upload box, library table by term |
| `web/src/app/(portal)/lesson-library/actions.ts` | `importLessonPlan`, `uploadWorksheet` (one file per call, matched by name) |
| `web/src/app/(portal)/lesson-library/WorksheetUpload.tsx` | Sends the chosen files one at a time and shows ✅ / ⚠️ for each |
| `web/src/app/(portal)/batches/LessonPlanner.tsx` | Batch page lesson plan: works out the current lesson, lists the chosen module |
| `web/src/app/(portal)/batches/PlannerPicker.tsx` | Term and Module dropdowns (change the address `?term=1&module=…`) |
| `web/src/app/(portal)/batches/CompleteLesson.tsx` | Mark completed pop-up with Hw-1/2/3 ticks |
| `web/src/app/(portal)/batches/actions.ts` | `setLessonStatus`, `completeLesson`; `markHomework` (mark + optional corrected sheet via `saveCorrection`); `giveHomework` (one or more past homework to one student) |
| `web/src/app/(portal)/batches/HomeworkSection.tsx` | **Upload Homework** section: latest active homework open and highlighted, ✏️ Corrected links, mark + corrected sheet form, **Not given to** |
| `web/src/app/(portal)/batches/GivePastHomework.tsx` | **Give past homework (N)** pop-up next to a student |
| `web/src/app/(portal)/batches/[id]/page.tsx` | Lesson planner for library classes (old list otherwise), green **📘 Homework** button, past homework per student |
| `web/src/app/(portal)/batches/BatchForm.tsx` | **Save** button inside the Weekly class times box |
| `web/src/components/ui.module.css`, `StatusBadge.tsx` | Green In progress label and row, latest homework highlight, green button, section header bars |
| `web/src/app/(student)/me/homework/page.tsx` | "Corrected by your teacher" files |
| `web/src/components/AppShell.tsx` | **Lesson library** link for admins |
| `web/src/lib/form.ts` | `redirectWith` works with addresses that already have `?term=…` |

---

## 7. How to test

| Do this | Expected |
|---|---|
| Lesson library › import the Year 5 spreadsheet | "Imported Year 5: 3 term(s), 8 modules, 95 lessons … 285 homework codes" |
| Import it again | Same numbers, "0 new, 95 updated" |
| Upload the 21 PDFs | 21 ✅; Term 1 lessons 1–7 show ✅ for all three sheets; the rest ⚠️ |
| Upload a file called `Notes.pdf` | ⚠️ "No homework with code NOTES" |
| Maths Year 5 batch page | **Lesson plan** with Term 1 › Understanding Numbers; Y5-T1L1 to L4 |
| Change Module to Negative Numbers | Lessons L5–L7 |
| **Start** Y5-T1L1 | In progress, **Mark completed** appears |
| **Mark completed** | Pop-up: Hw-1 Y5-A001 ticked, View links work |
| Tick Hw-2 too, set Hw-1 out of 10 and Hw-2 out of 20 › Send | "Homework Y5-A001, Y5-A002 sent to N student(s)"; lesson Completed with today's date; two homework in the Homework section, "out of 10" and "out of 20" |
| Student login › My homework | Both under To hand in, each with 📄 Y5-A001.pdf / Y5-A002.pdf that opens |
| Hand in, then staff enter a mark, choose the corrected sheet and **Save** | "Mark and corrected sheet saved"; ✏️ Corrected in the Files column |
| Student dashboard | The homework under **Recently marked** with its mark |
| Student › Marked | Mark, their file and "Corrected by your teacher" ✏️ file that opens |
| **Undo** then **Mark completed** again | Hw-1 and Hw-2 show "already sent"; Hw-3 can still be sent |
| A lesson with ⚠️ sheets | Those can't be ticked |
| A Science batch | Old topic list as before |
| Batch page **📘 Homework** button | Jumps to the latest active homework, open and highlighted green with a **Latest** label; others collapsed |
| Add a new student to a batch that has 3 homework | **Give past homework (3)** next to them in Students |
| Open it, untick one › **Give ticked homework** | "2 homework given…"; button now says (1); the student sees 2 under To hand in |

---

## 8. Troubleshooting

| Problem | Fix |
|---|---|
| "Nothing imported. … no "Lesson Code" heading found." | The Term sheet needs a heading row with Module, Lesson Code, Lesson, Hw - 1, Hw - 2, Hw - 3 |
| "Lesson Y6-… isn't a Year 5 code" | Wrong year chosen for that spreadsheet |
| "a homework code is already used by another lesson" | The same Hw code is on two lessons (across years too); fix the spreadsheet |
| Worksheet "No homework with code …" | Rename the file to its code (`Y5 - A001.pdf`), or import the plan first |
| Batch page still shows the old topic list | The batch's subject/year has no library yet, or the script wasn't run |
| "has no worksheet yet" when sending | Upload that PDF in the Lesson library |
| Student can't open the worksheet | It was copied into Drive by hand; upload it through the Lesson library |
| "Could not upload the corrected sheet" | Check Google Drive is connected (Google Drive page) and the file is under 4 MB |

---

## 9. Batch page layout

From the top:
1. Title, e.g. **B-001 · Maths · Year 5**, with a green **📘 Homework** button that jumps to the latest active homework.
2. **Batch** details and **Weekly class times (UK time)**, with **Save** and **Cancel** at the bottom of the class times box (saves both boxes).
3. **Students**, with **Give past homework** where needed.
4. **Lesson plan** (term and module planner, or the old topic list).
5. **Upload Homework**: set a homework by hand, then one block per homework, newest first. The **latest active** one (the newest that someone still has to hand in or have marked; otherwise the newest) is open, green and labelled **Latest**. The rest are collapsed; click a title to open it.

Every section heading is a header bar: soft purple tint, purple stripe on the left, bold text.

---

## 10. Change history

| Date | Change |
|---|---|
| 24 Oct 2026 | Lesson library, batch lesson planner, Mark completed with Hw-1/2/3, corrected sheets |
| 25 Oct 2026 | In progress lessons in green |
| 25 Oct 2026 | Mark and corrected sheet saved with one **Save**, so marked homework shows under the student's **Recently marked** |
| 25 Oct 2026 | Homework section renamed **Upload Homework**; latest active homework open and highlighted; **📘 Homework** button |
| 25 Oct 2026 | Section headings shown as header bars; class times **Save** button moved inside its box |
| 25 Oct 2026 | **Give past homework** for students who joined late |
| 5 Nov 2026 | Mark completed: a separate maximum mark for each ticked homework (`20261105000002_lesson_homework_marks.sql`) |
| 18 Nov 2026 | **Lesson Tracker** (section 12): Class No. column, Set Lesson Tracker, Lesson plan with dates page, Excel download; removed lessons are kept as "removed from the plan" (`20261119000001_lesson_tracker.sql`) |

---

## 11. Later

- Revisions, tests and reports from `Copy of Year 5 - LT - Model.xlsx` (class numbers and dates are done: section 12).
- Lesson Tracker: more holidays (half terms, bank holidays) if needed.
- Email and WhatsApp messages when homework is sent or marked.
- Other years and subjects: same spreadsheet layout, imported the same way.

---

## 12. Lesson Tracker: a date for every class

An admin gives every class of a batch's lesson plan a date in one go. Teachers and staff then see, lesson by lesson, when it was planned and whether the class is early, on time, late or overdue.

### 12.1 The spreadsheet: Class No.

- Each Term sheet gets a **Class No.** column (anywhere in the heading row). Values like `Class 1`, `class 01` or `1`.
- Lessons with the **same Class No.** are taught in one class and share one date.
- A lesson with **no Class No.** gets no date and uses no class (for example extra revision rows).
- Class numbers start again in each term. Import warns (but still imports) when a number goes backwards or skips (for example "no lesson has Class 2–3"); a value that isn't a number stops the import.
- Import the spreadsheet again in the **Lesson library** as before. The message says how many lessons have a Class No. A lesson that is no longer in the spreadsheet is **not deleted**: it is marked *removed from the plan*, so a class that already worked on it keeps its progress and homework.

### 12.2 Set Lesson Tracker (admins)

Batch page › **Lesson plan with dates** › **Set Lesson Tracker** (it says **Reset Lesson Tracker** once set). For a new batch, **New batch** › **Create batch and set Lesson Tracker** (admins) creates the batch and opens this pop-up straight away.

The batch must have **weekly class times**: without them the button is greyed out (and **Create batch and set Lesson Tracker** asks for at least one). Only the days of those class times can be ticked as teaching days; the app and the database both refuse any other day.

1. **Start date**: always chosen by you. It starts as the batch's start date, with **Use that** / **Use today** shortcuts.
2. **Teaching days**: the days of the batch's weekly class times, all ticked to begin with; untick one to leave it out.
3. If the class has already completed some lessons, choose:
   - **The whole year from the start date**: every class gets a date; the completed ones are compared with their dates (Early / On time / Late).
   - **Only the classes not yet done**: completed classes are left out ("Done before the tracker"); the rest start from the start date.
4. The **Preview** shows how many classes are planned, the first and last date, the holidays skipped, lessons with no Class No., and any classes that **don't fit before 21 July**. Saving is blocked while classes don't fit, unless you tick **Save anyway** (they stay without a date).
5. **Set Lesson Tracker** saves it. **Remove tracker** (in the same pop-up) deletes the dates only; lessons, progress and homework stay.

**Rules:** the first class is on the first ticked weekday on or after the start date; then one class per teaching day, Term 1 Class 1, 2, 3 … then Term 2 Class 1 …, with nothing skipped or repeated. No classes from **21 December to 1 January**, from **Maundy Thursday to Easter Sunday** (worked out for each year), or **from 21 July** (end of the school year). Dates show as **16-Nov-2026 Monday**.

### 12.3 Seeing it

| Where | Who | Shows |
|---|---|---|
| Batch page › header button **Lesson plan with dates** | Admins, office staff, the batch's teacher | The whole plan, every term: Module, Lesson Code, Lesson, Class No., Planned date, Status, Completed on, and a label: **Early by N days**, **On time**, **Late by N days**, **Overdue** (date passed, not completed), **Due today** |
| Batch page › **Lesson plan** section | Same | The tracker summary line and a link to the page above; each lesson shows its class and planned date, and the label |
| Student login › **Lesson Plan** tab (`/me/lesson-plan`; **Plan** on phones) | Students, and a family login for the child chosen in the top bar | Their own class's plan, one table per term: Module, Lesson, Planned date, Status, Completed on. A tab per subject when they are in more than one class. Before the tracker is set: the lessons without dates. A lesson removed from the plan shows only if the class worked on it |
| **Download Excel** on the Lesson plan with dates page | Admins | Summary sheet, then one sheet per term in the template's layout (Module · Lesson Code · Lesson · Hw - 1 · Hw - 2 · Hw - 3 · Class No.) plus Planned date · Status · Completed on · Tracker. The dates are real Excel dates (`dd-mmm-yyyy dddd`), so they sort and filter |

**Term tabs:** on the Lesson plan with dates page and the student Lesson Plan tab each term is a tab (**Term 1 4/31** = 4 of 31 lessons completed), so nobody has to scroll through the whole year. The page opens on the term of the class's next lesson; the address remembers the chosen tab (`?term=2`).

**Colours:** a completed lesson is **green** when it was completed early or on its planned date, and **red** when it was completed after it (Late) or is Overdue. The same colours are used on the batch page and in the Excel file.

If the lesson plan is imported again after the tracker was set and a class gained, lost or moved lessons, the page says *"The lesson plan changed after the tracker was set"* and marks those lessons; press **Reset Lesson Tracker**.

### 12.4 Database (`20261119000001_lesson_tracker.sql`)

| Part | Job |
|---|---|
| `lessons.class_no`, `lessons.active` | Class No. from the spreadsheet; `active = false` = removed from the plan |
| `batch_trackers` | One per batch: start date, teaching days, plan (`whole_year` / `remaining`), who set it and when |
| `batch_class_dates` | One row per class: term, Class No., `planned` / `unplaced` / `done_before`, date, and the lessons it held when set (to spot plan changes) |
| `set_lesson_tracker(...)` | Admin only, one transaction. Rebuilds the class list from the plan itself and refuses anything that doesn't match it; checks every date is the right teaching day in order (not a holiday, not another weekday, not from 21 July); then replaces the old tracker. A refused save leaves the old tracker as it was |
| `clear_lesson_tracker(batch)` | Admin only: removes the tracker |
| `easter_sunday`, `lesson_tracker_days` | The same holiday rules as the app, so the database checks what the app worked out |
| `import_lessons` | Now saves Class No. and marks missing lessons removed |
| `my_lesson_plan()` | For the student's Lesson Plan tab: the plan, progress and dates of the classes the signed-in student is in now. Only their own classes (staff, teachers and other logins get an empty list); no homework codes or Drive files |
| Rules | Staff read every tracker; a teacher reads only their own open batches'; nobody writes the tables directly |

The pages work before the script is run: they hide the tracker and show "The database is not ready for the Lesson Tracker yet".

### 12.5 Files

| File | Job |
|---|---|
| `web/src/lib/lessons/tracker.ts` | Planner and holiday rules (no database), labels, reading a saved tracker. Tests: `tracker.test.ts` |
| `web/src/lib/lessons/trackerData.ts` | Loads lessons, progress and tracker for a batch (three small queries side by side) |
| `web/src/lib/lessons/trackerExcel.ts` | The Excel workbook (library `write-excel-file`). Tests: `trackerExcel.test.ts` read the file back |
| `web/src/lib/lessons/plan.ts` | Reads the Class No. column |
| `web/src/app/(portal)/batches/SetLessonTracker.tsx`, `trackerActions.ts` | The pop-up with preview, and the Save / Remove actions |
| `web/src/app/(portal)/batches/[id]/lesson-tracker/page.tsx` | Lesson plan with dates page |
| `web/src/app/(portal)/batches/[id]/lesson-tracker/excel/route.ts` | Download Excel |
| `web/src/app/(portal)/batches/LessonPlanner.tsx`, `[id]/page.tsx` | Dates on the batch page, header button |
| `web/src/app/(student)/me/lesson-plan/page.tsx`, `StudentNav.tsx` | Student **Lesson Plan** tab (rows worked out by `studentPlanRows` in `tracker.ts`) |
| `Automation Testing/database/74-lesson-tracker.test.sql` | Database tests |

Unit tests: `cd web && npm test` (about 6 seconds; also run by the GitHub check).

### 12.6 How to test (Staging)

| Do this | Expected |
|---|---|
| Run `20261119000001_lesson_tracker.sql` on Staging | Success |
| New batch (admin) with no class times › **Create batch and set Lesson Tracker** | "Add at least one weekly class time…" |
| New Maths Year 5 batch with Mon and Thu class times › **Create batch and set Lesson Tracker** | Batch created; Lesson plan with dates opens with Set Lesson Tracker already open, Mon and Thu ticked, other days greyed |
| Lesson library › import the Year 5 sheet with the Class No. column | "… N lessons have a Class No."; the Class No. column filled in |
| Maths Year 5 batch › **Lesson plan with dates** | Every term listed; "No Lesson Tracker yet" |
| **Set Lesson Tracker**: start 16 Nov 2026, Mon + Thu | Preview: first class 16-Nov-2026 Monday, second 19-Nov-2026 Thursday; skips Christmas and Easter |
| Save | "Lesson Tracker set: N classes from … to …"; lessons sharing a Class No. have the same date |
| Look at 21 Dec 2026–1 Jan 2027 and 25–28 Mar 2027 | No class on those days |
| Start a lesson and mark it completed after its date | "Late by N days"; before its date: "Early by N days" |
| A lesson whose date has passed and isn't completed | "Overdue" |
| Sign in as the batch's teacher | Header button and dates visible; no Set / Reset / Download buttons |
| **Download Excel**, open in Excel (or LibreOffice) | Summary + Term sheets; Planned date shows like 16-Nov-2026 Monday and sorts as a date; header row stays in view |
| Remove a lesson from the spreadsheet and import again | "1 removed"; the lesson greyed "(removed from the plan)"; "The lesson plan changed …" on the tracker page |
| **Reset Lesson Tracker** › **Remove tracker** | Dates gone; lesson progress unchanged |
| Student login (in that batch) › **Lesson Plan** | Every term, Module / Lesson / Planned date / Status / Completed on; Completed green on or before its date, red after it |
| Student in a batch without a tracker | The lessons, with "Planned dates will appear here once your teacher has planned the year" |
| Student in two subjects | A tab per subject |
| Student not in any class | "You aren't in a class yet…" |
| Family login › switch child | The other child's class plan |

---

## 13. Deleting from the Lesson library

Admins can delete a lesson, a single homework code, a worksheet, or a whole subject + year plan. **The rule: history wins.**
Something can be deleted only while no class has used it, so no class, student, mark or report ever loses what it had.

### 13.1 What counts as "used"

| A lesson is used when… | Where it shows |
|---|---|
| a class has **started or completed** it (a lesson moved back to Not started doesn't count) | batch page › Lesson plan |
| one of its homework codes has been **sent** to a class, open or closed | Homework, Homework Tracker, students' My homework |
| a **class note** is about it | class notes |
| a **Lesson Tracker** has it in its saved dates | Lesson plan with dates, Dashboard "Lesson Tracker behind", student home |
| the **AI question bank** has worked on one of its worksheets (only where the AI scripts have run) | question bank |

A used lesson stays. To take it out of the plan, leave it out of the spreadsheet and import again: it shows as
"Removed from the plan" and keeps its history (as before).

### 13.2 What an admin can do

| Where | Button | When it shows | What happens |
|---|---|---|---|
| Lesson library › click a lesson's **code** | (opens the lesson's page) | always | Its homework codes, worksheets, which classes they were sent to, and **Where classes have used it** |
| Lesson page › a homework row | **Remove worksheet** | the code has a worksheet | The worksheet comes off the code. Homework already sent keeps its own link, so it still opens and the file stays in Drive; otherwise the file goes to the Google Drive bin. Upload a new one before sending the code again |
| Lesson page › a homework row | **Delete code** | the code was never sent | The homework code goes; its worksheet goes to the Drive bin |
| Lesson page › bottom | **Delete lesson** | no class has used the lesson | The lesson and its homework codes go; worksheets nothing else uses go to the Drive bin. When the lesson is used, this box says why instead |
| Lesson library › bottom | **Delete plan** (tick the box first) | no lesson of that subject + year has been used | Every term of that plan goes. When some are used, the box says how many and which classes |
| Lesson library › **Upload worksheets** | (upload again) | — | The new file replaces the old one; the old file now goes to the Drive bin unless sent homework still uses it |
| Lesson library › **Import** | (import again) | — | An **emptied Hw cell** now removes that homework code if it was never sent. A **sent** code is kept, also when its cell now says another code (renaming it made the Homework Tracker and "already sent" show the new code for homework that went out under the old one). The message lists both |

Good to know:
- A deleted lesson or code that is **still in the spreadsheet** comes back at the next import (as new, with no worksheet).
- Files go to the **Google Drive bin**, where they can be restored for 30 days. A file the app can't move (made under
  another Google connection, or already gone) is counted in the message and stays in Drive › PencilMaths › Homework library.
- Each delete is checked again by the database at the moment it happens, so a page left open can't delete a lesson a
  teacher has just completed. If a teacher completes the lesson at the very same moment, one of the two waits for the
  other: either the delete is refused, or Mark completed says "Could not complete the lesson. Nothing was sent."
- Only admins see these pages and buttons; the database refuses anyone else.

### 13.3 Database (`20261125000001_lesson_library_delete.sql`)

| Function | Does |
|---|---|
| `lesson_usage(lesson ids)` | Per lesson: progress, every homework code with the classes it was sent to, class notes, Lesson Trackers, and `used` |
| `delete_lesson(lesson)`, `delete_lesson_homework(code)`, `delete_lesson_plan(subject, year)` | Delete when unused; otherwise return the usage and change nothing |
| `remove_lesson_worksheet(code)` | Takes the worksheet off |
| `lesson_files_unused(file ids)` | Of these Drive files, the ones nothing points at any more (no homework file link, no library worksheet) |
| `import_lessons(...)` | As before, plus the emptied-cell and sent-code rules above |

Each returns `bin`: the Drive files nothing uses any more; the app moves them to the Drive bin (`trashFiles` in
`lib/google/drive.ts`). Two new indexes (`homework_sheets(lesson_homework_id)`, `batch_lessons(lesson_id)`) keep the checks fast.
Run after `20261124000001_homework_tracker_teachers.sql`; safe to run twice. Before it runs, the lesson page says
"Not set up yet" and shows no delete buttons; importing and uploading work as before.

### 13.4 Files

| File | What it does |
|---|---|
| `web/src/app/(portal)/lesson-library/[id]/page.tsx` | The lesson's page: homework, usage, Remove worksheet / Delete code / Delete lesson |
| `web/src/app/(portal)/lesson-library/page.tsx` | Code links and **Delete plan** |
| `web/src/app/(portal)/lesson-library/actions.ts` | `deleteLesson`, `deleteLessonHomework`, `removeWorksheet`, `deleteLessonPlan`; import and upload bin unused files |
| `web/src/lib/lessons/library.ts` (+ `library.test.ts`) | The "why it can't be deleted" lines and message wording |
| `Automation Testing/database/81-lesson-library-delete.test.sql` | 47 database checks |

### 13.5 How to test (Staging)

| Do this | Expected |
|---|---|
| Run `20261125000001_lesson_library_delete.sql` on Staging | Success |
| Lesson library › click a lesson code no class has used | "No class has used this lesson yet."; **Delete lesson** at the bottom |
| **Delete lesson** › OK | Back on the library: "Deleted … N worksheet files moved to the Google Drive bin." The files are in Drive's Bin |
| Open a lesson a batch has completed | Where classes have used it lists the batch; the bottom box explains why it can't be deleted; no Delete lesson |
| Same lesson › **Remove worksheet** on a sent code | "The file stays in Google Drive because homework already sent uses it"; the batch's homework still opens the worksheet |
| A code never sent › **Delete code** | "Deleted homework code …" |
| Library bottom, a plan a batch has used | "can't be deleted: N of M lessons have been used by B-…" |
| A plan nobody used (e.g. import a test year) › tick › **Delete plan** | "Deleted the … plan: N lessons and M homework codes." The plan is gone from the list |
| Empty an Hw cell of an unsent code in the spreadsheet › import | "1 homework code with an empty cell was removed." |
| Change a sent code in the spreadsheet › import | "Kept because already sent: …"; the library still shows the old code |
| Office (non-admin) login › open `/lesson-library/<id>` | Sent to the dashboard |
