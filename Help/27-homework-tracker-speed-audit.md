# 27. Homework Tracker: speed audit with lots of data

**Date:** 19 November 2026
**Question:** will the Homework Tracker (guide 26) slow down the app, or be slow to load and draw, once there are years of homework?
**Scope:** every database call the page makes (`20261120000001_homework_tracker.sql` and the three filter lists), the page itself in a real Next.js production build, the browser, and the effect on the rest of the app.
**Status:** fixes H1–H5 built in the folder on 19 Nov 2026, not committed, not run on Staging yet (same migration, which hasn't been run anywhere yet, so there is still one script to run).
**Section:** Process Improvement / Optimization (see the [Help index](README.md)).

---

## Summary

**Before the fixes:** fine with this year's data, but two views kept growing every year, with no limit:

- A student's **All their classes** listed every homework they ever had. After 5 years that is 1,500 rows and a **5.4 MB page**, 3.7 seconds to draw on a phone.
- A batch kept open from one school year to the next (year group moved up each September) put every year's Term 1 homework in one Term 1 tab: 461 columns, an **8.3 MB page**, 3.5 seconds on a phone.
- Even a normal batch tab sent about 1 MB, because Next.js sends a finished table twice (as the page, and again as React's copy of it).
- Two steps in the Student view read every homework in the database, so they would slow down as the business grows, not only as the student's history grows.

**After the fixes:** every view shows **one school year** (with a chooser for earlier years), the grid and the student table are sent as compact data, and the two full reads are gone:

| | Before (5 years of data) | After |
|---|---|---|
| Slowest database call (staff) | 123 ms | 53 ms |
| Biggest page | 8.3 MB (1.5 MB compressed) | 0.7 MB (85 KB compressed) |
| Normal batch tab | 0.9–1.1 MB (170–205 KB compressed) | 0.45 MB (about 50 KB compressed) |
| Slowest to draw, laptop / phone | 1.2 s / 3.7 s | 0.2 s / 0.85 s |
| Effect on the rest of the app | none | none |

The size of every view is now set by one school year of one batch (the Lesson library has about 95 lessons × 3 Hw, a batch has at most 12 students), so it stays the same in year 10 as in year 1.

---

## How it was measured

1. A local Postgres 16 copy built from every migration (nothing in your folder's database, Staging or Production was touched).
2. **Five school years** of made-up data, 2022-23 to this year (up to today), deliberately more than you will have:

| | Rows |
|---|---|
| Students | 1,764 (840 moving up a year group each September, 900 not in a batch, 20 in the long batch) |
| Batches | 404: each school year 60 Maths (10 year groups × 6) and 20 Science, plus one Maths batch kept open all 5 years |
| Lessons / Lesson library Hw | 952 / 2,854 (95 lessons a year group, 3 Hw each, all with worksheets) |
| Homework | 85,371 (285 from the library and 30 by hand per Maths batch a year, 40 per Science batch) |
| Homework results | 836,873 (10 students a batch; 2% never given, to test Not given) |
| Files | 1,198,816 (a worksheet each, 1–2 submitted pages, a corrected sheet for 60% of corrected work) |
| Marking pen marks | 121,707 (some saved but not sent) |
| Lesson Tracker | every Maths batch of this year, with a date for each class |

3. Each call timed 7 times as office staff and as a teacher (Tom), each time planned afresh as on a real page load. Plans read with `auto_explain`.
4. The two views built with **Next.js 15.5 in production mode** (`next build`, `next start`) from the database's real answers, and measured: page size, compressed size, server time.
5. Each page opened in Chromium as a laptop and as a mid-range phone (CPU slowed 4×), measuring when it was ready and how long the main thread was busy. These are on one computer, so the network is extra: about 0.1–0.3 s for 50–85 KB on 4G.

---

## Findings

### H1. All their classes grew without limit (High) — fixed

The Student view's **All their classes** returned every homework of every class the student had ever been in, with its files. A student in Maths and Science for 5 years: **1,513 rows**, 983 KB from the database, a **5.4 MB page** (1.3 MB compressed), ready after 1.1 s on a laptop and **3.7 s on a phone**. A student in the long batch (H2) for 5 years: 4.8 MB.

**Fix:** the Student view shows one **school year** (1 September to 31 August, as the Lesson Tracker). It opens on this school year while the student is in a class (otherwise their latest year), and a **School year** chooser lists the other years, each with a red number for homework still needing action (Overdue, Submitted or Not given). Tiles, rates, tabs and Needs action are for the year shown. A full year of two classes (355 homework) is now 672 KB (85 KB compressed), ready in 0.8 s on a phone.

### H2. A batch kept across school years mixed every year in one tab (High) — fixed

Each Lesson library Hw can be given to a batch only once, so a batch that stays open while its year group moves up (Year 5 → 6 → …) collects each year's Term 1 homework under the same **Term 1** tab: after 5 years, **461 columns** × 16 students, a **8.3 MB page** (1.5 MB compressed), ready after 1.2 s on a laptop and 3.5 s on a phone. The "whole year" Done / On time / Mark were really "whole life of the batch".

**Fix:** the Batch view shows one school year too. It opens on this school year while the batch is open (a closed batch: the year of its newest homework); the chooser lists the years it has homework in. The term tabs, the students (who was in the batch that year), the tiles and the rates are for that year. Upcoming shows only for this school year. That batch's Term 1 is now 96 columns, 612–714 KB (about 60 KB compressed).

If you start a new batch each September instead, nothing changes for you: the chooser only appears when there is more than one year.

### H3. The grid and the table were sent twice (Medium) — fixed

Next.js sends a server-drawn page twice: as HTML and as React's copy of it (escaped inside a script, roughly twice the size of the HTML). A grid cell cost about 770 bytes (a long link, a tooltip, and the same tooltip again as `aria-label`); a student table row about 3.4 KB. A normal full term tab (10 students × 96 homework) was 1.1 MB (205 KB compressed).

**Fix:** the grid (`BatchGrid.tsx`) and the student table (`StudentTable.tsx`) are now client components that receive the compact data (about 60 bytes a cell) and draw it, so only the HTML and the small data are sent. The cells lost the duplicated `aria-label` (the row heading tells a screen reader whose cell it is) and don't prefetch. In "This batch" the Batch page button moved from every row to the header. The same tab is now 446 KB (52 KB compressed); the browser bundle grew by 3.5 KB.

### H4. Two steps read every homework in the database (Medium) — fixed

In the Student view, the check "any homework given in a batch they are no longer enrolled in?" and the read of each class's homework both made Postgres read **all 85,371 homework** (10–25 ms here), because one plan has to suit both "one batch" and "all classes". Unlike the rest of the page, that cost grows with the whole business.

**Fix:** the check looks up each of the student's own results by id (or, for one batch, just asks whether there is any), and each class is read through the batch index. Student view (one batch): 41 ms → 24 ms, and it now grows only with that student's own history.

### H5. Upcoming was sent with every view (Low) — fixed

Upcoming (about 200 items, 66 KB from the database) was worked out and sent for every view, including closed batches and past years. It is now only for this school year, which is when it means something.

### H6. Database times (Info)

All staff calls after the fixes, median of 7, on the 5-year data:

| Call | Before | After | Answer |
|---|---|---|---|
| Student, this batch | 41 ms | 24 ms | 115 KB |
| Student, all their classes (this year) | 107 ms (all 5 years) | 40 ms | 123 KB |
| Student, all their classes, a full earlier year | — | 53 ms | 216 KB |
| Batch, this year | 18 ms | 19 ms | 123 KB |
| Batch, last year, Term 1 | 24 ms | 23 ms | 79 KB |
| Long batch, Term 1 | 123 ms (all 5 years) | 26–30 ms | 100–159 KB |
| Filters: batches of a year, members of a batch, the student's name | under 1 ms | under 1 ms | 1–7 KB |

`jit = off` still matters (guide 18, D5): without it the batch call took 2.7 s on the first build. The plans now grow with the batch or the student, not with the database. The page's three calls run side by side, so a page waits for the slowest one.

### H7. Teachers (Info) — fixed 22 Nov 2026

The page is for staff only, but the functions apply each person's own rules. As Tom, calls took 4–90 ms (the teacher rules list every result in his batches, as elsewhere in the app). One thing to fix before opening the page to teachers (guide 26 section 8): in a batch whose year group was moved up, a teacher's rules only show this year group's lessons, so last year's Lesson library homework shows under **Other homework** for them.

**Since 22 Nov 2026** teachers have the page (guide 26 section 9). `20261124000001_homework_tracker_teachers.sql` fixes the Other homework problem (`homework_tracker_lessons()`), reads the student's results and files once in the Student view, and gives `my_batch_ids()` a realistic row estimate (Postgres guessed 1,000 rows, so the teacher rule on results read all 85,371 homework each time: 15–19 ms). As Tom on the same data, median of 7: Batch view 35–56 ms (was 40–62), Student view 55–85 ms (was 78–93); staff 15–40 ms, unchanged.

### H8. The rest of the app is unaffected (Info)

- No triggers, no new tables, no changed queries: the functions only run when someone opens the Homework Tracker.
- The two new indexes are on `enrolments` (4,000 rows here): the batch page's current members and a student's classes read the same or faster (0.2 ms); enrolling costs about 6 microseconds more per row (500 enrolments: 9 → 12 ms).
- Links on the page don't fire extra page loads (no prefetch from the grid; 2–3 background requests per page at most).

---

## What was changed

| File | Change |
|---|---|
| `supabase/migrations/20261120000001_homework_tracker.sql` | `homework_school_year(date)`; `homework_tracker_student(student, batch, year)` and `homework_tracker_batch(batch, term, year)` with the school year (null = the default above, 0 = every year, for an Excel download later and the tests); `years` in both answers; Upcoming only this year; H4 (no full reads). Removes the earlier two-argument versions if they were run. Still safe to run twice |
| `Automation Testing/database/76-homework-tracker.test.sql` | Now 46 checks: the earlier checks ask for every year, so they pass on any date (even early September); 11 new school year checks |
| `web/src/app/(portal)/homework-tracker/BatchGrid.tsx`, `StudentTable.tsx` | New: the grid and the table as client components (H3) |
| `BatchView.tsx`, `StudentView.tsx`, `parts.tsx` | School year chooser (`SchoolYears`), tiles and Upcoming for this year only, classes of the year in the header |
| `query.ts`, `page.tsx`, `tracker.module.css` | `?sy=2025` in the address; passed to both calls; chooser styles |
| `web/src/lib/homework/tracker.ts`, `tracker.test.ts` | `schoolYearOf`, `schoolYearLabel` ("2026-27"), `schoolYearChoices`; 9 unit tests |

Checked here: all 1,028 database checks pass, 9 unit tests pass, type check and lint of these files pass, and both views build and run in a Next.js production build with no console errors. Not yet: the full `npm test`, `npm run build` and the `PROD_SQL=yes` run on your computer or GitHub.

## How to test on Staging

| Do this | Expected |
|---|---|
| Run `20261120000001_homework_tracker.sql` (twice) | Success both times |
| A batch with homework only this school year | No School year chooser; everything as before |
| A student who was in a batch last school year too, **All their classes** | School year chooser (2026-27 (now), 2025-26); last year's homework only under 2025-26, with its own tiles and rates; red number = still needing action |
| A closed batch from last year | Opens on its last school year, no Upcoming tile or list |
| A grid cell, then the student's name | Opens the student on that homework / the student's view, same school year |
| Phone width | Chooser scrolls sideways if long; table as cards |

## What to watch later

- **Excel download** (guide 26 section 8): use year 0 (every year) in the database and write the file on the server; don't draw years of rows on the page.
- If batches regularly reach the 12-student limit with 100+ homework a term, the grid is about 1,200 cells: still under 1 MB, ready in under a second on a phone.
- Overdue and Submitted homework from earlier years still show their full wait ("waiting 881 days"); correct, but if it gets in the way it could say "never submitted" for a closed year instead.
