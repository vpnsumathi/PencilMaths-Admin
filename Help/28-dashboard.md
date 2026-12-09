# PencilMaths-Admin — Help: Dashboard

> The landing page, rebuilt on 20 November 2026. It answers three questions in order: **what is happening today**, **what needs me now**, and **how is the school doing this week**. Every number links to the page that sorts it out. It is fast because the database sends two small ready-made answers instead of rows.

| | |
|---|---|
| **Last updated** | 20 November 2026 |
| **Where** | Side menu › **Dashboard** (`/`), the first page after login |
| **Who** | Admins and office staff see the whole school. A teacher sees the same page filled only with their own batches, students and extra classes |
| **Database** | `supabase/migrations/20261121000001_dashboard_summary.sql`: two read-only functions, no new tables, no new indexes. Run on **Staging** first, after `20261120000001_homework_tracker.sql` |
| **Plan** | [Dashboard redesign plan](https://claude.ai/artifact/6ssLPn95MfTzw2LafKJgwe) (19 Nov 2026; its section "Changes after the outside review" is what was built) |
| **Tests** | `Automation Testing/database/77-dashboard-summary.test.sql` (47 checks), `web/src/app/(portal)/_dashboard/model.test.ts` (19 unit tests, run by `npm test`) |

## Contents

1. [What is on the page](#1-what-is-on-the-page)
2. [Today band](#2-today-band)
3. [This week tiles](#3-this-week-tiles)
4. [Needs you](#4-needs-you)
5. [At a glance](#5-at-a-glance)
6. [What a teacher sees](#6-what-a-teacher-sees)
7. [How the numbers are counted](#7-how-the-numbers-are-counted)
8. [Code](#8-code)
9. [Speed, and how it was measured](#9-speed-and-how-it-was-measured)
10. [Testing on Staging](#10-testing-on-staging)

---

## 1. What is on the page

From top to bottom:

| Part | Shows | Links to |
|---|---|---|
| **Header** | The date, when the page was made ("updated 5:45 PM"), Good morning / afternoon / evening. Staff get **Add student**, **Add enquiry**, **Create extra class** | The three new-item pages |
| **Today band** (dark) | Classes today, a timeline, Attendance not taken, **Live now**, **Next up** | Class Schedule, the class, Attendance |
| **This week** tiles | Students, Attendance this week, Homework on time, Open enquiries (staff), each with a 6-week trend line | Students, Attendance (this week), Homework Tracker, Enquiries |
| **Needs you** | The 5 most urgent groups of things to do, with chips to show one area | The page that sorts each one out |
| **At a glance** | Enquiry stages, batch places, this week so far | Batches |

The subject and year group charts moved to the **Students** page (a folded section, "Students by subject and year group", under the table).

## 2. Today band

- **The line at the top:** classes today, how many are done, on now and to come, and when Meet was last checked.
- **Timeline:** one bar per half hour from the first class to the last, its height = the number of classes. Grey = done, green = now, blue = to come. "Now" marks the time.
- **Attendance not taken** (red): classes that finished today with no Attendance, each a link to the class.
- **Live now:** classes that have started and haven't ended (the same 15 minutes before to 60 minutes after window as Join class, guide 21). The 3 cards show problems first (teacher not seen, under half the class checked in after 10 minutes, Meet check error, no Meet room), then the rest. Up to 6 small tiles follow in one row, then **See all N →** to the Class Schedule. Each card and tile opens the class: a batch class on the Class Schedule, an extra class on its own page.
- **Next up:** only the next start time, with its classes as chips, and **View more** for the rest of today.
- **A teacher** also sees their **Next class** box with **Join class** inside the band.

**Live now never asks Google while the page is made.** It shows what the Meet check-in last saved (guide 21, section 15). After the page has been sent, the server asks Meet about live classes whose last check is over 2 minutes old (at most 10), so the next page open is up to date.

## 3. This week tiles

The big number is this week so far (Monday to today). The small ▲ / ▼ compares it with the same days last week. The trend line is the last 6 **complete** weeks (Monday to Sunday), so a half-finished week never looks like a drop.

| Tile | Big number | Lines under it |
|---|---|---|
| **Students** (teacher: **My students**) | Current students (active + trial) | Active and trial; new and left in the last 28 days |
| **Attendance this week** | Present or late, as a % of recorded marks | How many marks and % late; "Attendance recorded for X of Y expected classes" (amber when some are missing) |
| **Homework on time** | % of homework due so far this week that came in on time | How many were due; To mark and Overdue |
| **Open enquiries** (staff) | Open enquiries | New this week; % converted this school year (enrolled out of decided) |

## 4. Needs you

Each group has a coloured dot (red, amber, blue), a count, the first 3 items and a link to the page that shows them all. Groups with nothing in them are left out. They are sorted by colour, then by the oldest item, so the most urgent is always first. The first **5 groups** show; **See more** lists the rest by name. The chips **All · Classes · Homework · Students** show one area (the address becomes `/?show=classes#needs`, so it works with the Back button and can be bookmarked).

| Group | Colour | Area | Who | Opens |
|---|---|---|---|---|
| Attendance not taken | red | Classes | all | Attendance › Needs attention |
| Falling behind on homework (2 or more overdue) | red | Homework | all | Homework Tracker |
| Absent 3 classes in a row | red | Students | staff | Attendance |
| Meet check to review | amber | Classes | staff | Attendance |
| Teacher late or not in the call (2 or more in 7 days) | amber | Classes | staff | Attendance › Teachers |
| To mark | amber | Homework | all | Homework Tracker |
| Lesson Tracker behind | amber | Classes | all | Batches |
| Extra classes (Attendance to take, room to set up) | amber | Classes | staff | Extra classes |
| Student setup (no class yet, no teacher) | amber | Students | staff | Students |
| Corrected, not sent | blue | Homework | all | Homework Tracker |
| Enquiry waiting (7 days with no change) | blue | Students | staff | Enquiries |
| Batch full | blue | Students | staff | Batches |

**WhatsApp nudge** (staff only) is on each student in Falling behind on homework. It works as before (guide 03, section 8.1): it opens WhatsApp with a ready reminder, and nothing is sent until you press send in WhatsApp.

## 5. At a glance

- **Enquiry stages** (staff): one bar split by stage (New, Assessment sent, Assessment returned, Results shared, Confirmed), with the counts.
- **Batch places** (staff): places used out of all places in open batches, and the batches that are 90% full or more.
- **This week so far** (teacher: **Your week so far**): classes with Attendance, homework Submitted, homework Corrected.

## 6. What a teacher sees

The same page with only their own batches, students and extra classes: Today band with their Next class and Join class, the tiles (My students, Attendance, Homework), Needs you (Attendance not taken, Falling behind, To mark, Lesson Tracker behind, Corrected, not sent) and Your week so far. No quick actions, no enquiries, no batch places, no other teachers, no parents' phone numbers and no WhatsApp nudge. Their extra classes to mark and what the office changed (guide 24) still show under the band.

The database decides this, not the page: both functions check who is asking (`is_staff()`, `current_teacher_id()`) and never take a teacher from the browser.

## 7. How the numbers are counted

The rules match the other pages, so a number on the Dashboard is the same number you find when you click it.

| Number | Rule |
|---|---|
| Attendance % | (present + late) ÷ recorded marks, from `attendance_rows`, as on the Attendance page |
| Expected / recorded classes | Classes that should have happened and have finished (`expected_classes`), and how many have Attendance |
| Homework on time | Homework due from Monday up to today (not Excused) that came in on or before its due date (`homework_in_on`, as in the Homework Tracker) |
| Overdue | Assigned, due date passed, set this school year, in an open batch the student is still in |
| To mark | Submitted, not Corrected, student hasn't left, and not saved with Save & close (that is "Corrected, not sent") |
| Absent 3 in a row | 3 or more absences in a row in one batch, from recorded marks in the last 6 weeks, student still in that batch. A class with no Attendance is unknown: it neither counts nor breaks the run |
| Teacher late | Late, not seen or absent in 2 or more classes in the last 7 days (the teacher's Meet record, guide 21 section 15). Record keeping only |
| Lesson Tracker behind | Classes whose planned date has passed and whose lessons aren't all completed |
| Trends | Complete Monday to Sunday weeks; this week is shown on its own as "so far" |
| School year | 1 September to 31 August (`homework_school_year`) |

## 8. Code

| File | Job |
|---|---|
| `supabase/migrations/20261121000001_dashboard_summary.sql` | `dashboard_today()` and `dashboard_summary()`, each returning one JSON answer |
| `(portal)/page.tsx` | Starts both database calls, sends the header at once, then Today and Summary inside their own `<Suspense>` |
| `(portal)/dashboard.module.css` | All Dashboard styles (band, tiles, cards, Needs you, At a glance, loading shapes; phone, tablet and wide screens) |
| `_dashboard/load.ts` | `loadToday()`, `loadSummary()`; "Not set up yet" when the SQL script hasn't run |
| `_dashboard/model.ts` | Plain functions with no React or database: live status, which classes show in Live now, Next up, the timeline, the Needs you ranking and wording, percentages. Tested by `model.test.ts` |
| `_dashboard/Today.tsx` | The Today band and its loading shape |
| `_dashboard/Summary.tsx` | Tiles with the trend lines (plain SVG), Needs you, At a glance, and their loading shape |
| `_dashboard/NudgeButton.tsx` | The WhatsApp nudge (the only browser code on the page) |
| `_dashboard/NextClass.tsx`, `TeacherExtras.tsx`, `teacher.module.css` | The teacher's Next class box and extra classes (unchanged, own styles now) |
| `_dashboard/homework.ts` | Only `whatsappNumber()` now (also used by the Class Schedule and extra classes) |
| `students/StudentCharts.tsx`, `students/BarChart.tsx`, `students/charts.module.css` | The subject and year group charts, moved to the Students page |

Removed: `_dashboard/data.ts`, `HomeworkPanel.tsx`, `Sparkline.tsx` (the old Dashboard's queries and Homework section).

**Why it is fast, briefly:**
- The page never fetches rows. Each function counts in the database and sends only the counts and the first 3 items of each group (about 8 KB each).
- Both calls start at the same time, before the login check finishes waiting, and each part of the page waits only for its own answer. The header shows at once, with grey shapes the same size as the parts, so nothing jumps.
- Every part is limited to a fixed window (today, 7 days, 6 weeks or this school year), so the page stays the same speed as the years go by.
- No Google call while the page is made; no chart library; plain server-made HTML.
- `jit = off` on both functions (Postgres's compiler costs more than it saves on queries this size, guide 27).

## 9. Speed, and how it was measured

Measured on 20 Nov 2026 on a local Postgres 16 with **5 school years of made-up data** (2022-23 to today): 2,000 students (800 current), 380 batches, 28,944 classes, 289,440 Attendance marks, 86,832 homework, 868,320 homework results, 600 extra classes, 2,500 enquiries. Each function was run 20 times as an office login and as a teacher, timed with `explain analyze` and `\timing`.

| Call | Time | Answer size |
|---|---|---|
| `dashboard_today()` | 4–6 ms | 8.5 KB (busy day) |
| `dashboard_summary()` as office staff | 125–180 ms | 7.3 KB |
| `dashboard_summary()` as a teacher | about 40 ms | smaller |

The page itself, in a Next.js production build with a busy day (30 classes, 9 live): 78 KB of HTML (10 KB compressed), 4 KB of page JavaScript. No sideways scrolling on a phone.

**The old Dashboard on the same data** fetched 800 students, 2,500 enquiries and about 11,000 homework rows (about 1.7 MB) and counted them in the server. Three of its reads were over Supabase's 1,000-row limit, so on a school this size its counts would have been wrong.

No new indexes were needed: the slowest part is reading this school year's homework results through the existing indexes (guide 18).

## 10. Testing on Staging

| Step | Expected |
|---|---|
| Run `20261121000001_dashboard_summary.sql` on Staging (after `20261120000001_homework_tracker.sql`) | Success; run it again: still success |
| Before running it, open the Dashboard | The header shows and a "Not set up yet" note where the parts go |
| Log in as office, open the Dashboard | Today band, 4 tiles, Needs you, At a glance. Each tile and group link opens the right page |
| Click the **Classes** chip, then **All** | Only classes groups, then the top 5 again. Back returns to the last view |
| During a class with a Meet room | It shows in Live now; open the Dashboard again after 2 minutes and "Meet last checked" moves on |
| Take Attendance for a finished class | It leaves Attendance not taken on the next page open |
| **WhatsApp nudge** on a student falling behind | WhatsApp opens with the reminder (nothing sent) |
| Log in as a teacher | Only their batches; Next class and Join class in the band; no enquiries, places, nudges or quick actions |
| Phone width | Everything in one column, no sideways scrolling |
| Students page | "Students by subject and year group" folded under the table |
