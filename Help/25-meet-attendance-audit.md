# 25. Google Meet join and attendance: audit and plan

Written 19 Nov 2026. Read-only: nothing was changed while writing it. It covers everything from a student or teacher pressing **Join class** to the mark saved on the attendance, for weekly classes and extra classes:

* the Join class buttons and the routes behind them,
* the Meet rooms and how their links are handed out,
* the live **In Meet** checks on the Class Schedule (staff and teacher),
* matching people in the call (Classroom list, **This is…**, phone and signed-out callers),
* saving and correcting attendance, and the Attendance page and student card that read it.

Part A is the audit. Part B is the latest plan for taking **Checked in** from Google Meet instead of from the button press, with teachers included.

**Status, 19 Nov 2026:** Part B is **built** (guide 21 section 15, Staging only), with the choices made that day: the Join class press counts only when Meet can't see the class, a teacher is late after 5 minutes, and no timer. The teacher's record is kept for record keeping, not to assess teachers (Google's Meet API guide says Meet data isn't for performance tracking or user evaluation). Done with it: **A1**, **A3**, **A5** and **A16**; **A11** in part (unit tests for the matching, `web/src/lib/liveClass.test.ts`) and **A10** in part (the weekly and extra class pages now ask Meet through one shared piece of code, `lib/meetCalls.ts`; the class window is still in two places). After the outside review of 19 Nov: brothers and sisters on one Google account are no longer linked by themselves or used to take back a press, a nightly Vercel Cron check (free plan) finishes every class, and each class's Google questions have one 10-second limit with the Live now cards loading on their own (guide 21 section 15, items 8 and 9). Still open: A2 (test on Staging), A4 (Google sign-in setting), A6 to A9, and A12 to A15.

How it was checked: by reading every file in the flow (the guide 21 and 24 code, the attendance, Meet rooms, extra classes and linking scripts), running the 855 database checks, and timing the attendance functions on a test database filled with **4 years of classes: 60 batches, 600 students, 12,678 classes and 126,780 marks**.

---

## Part A. Audit

### The short answer

The way it is built is sound for a centre of this size, and in several places it is better than usual:

* **The database is the lock.** Who may join, see, mark or link is decided by the database rules and functions, not only by the pages, and tests 65, 66, 71, 72 and 73 check those rules.
* **The class link is never on the page.** Students get it only from the server after pressing Join class.
* **Marks can be trusted.** The first press counts. A mark by staff or the teacher is final. Every change to a saved mark needs a reason and is kept in the history.
* **Nothing runs in the background.** No timers, no jobs, and nothing is written on each page refresh. Google is only asked while someone is looking, and its answer is reused for 20 seconds.
* **Holidays never count as absences**, because a day with no joins and no attendance has no record at all.
* **One time zone everywhere** (UK time) in the database and in the pages.

**The weak point is the design, not the code.** **Checked in** comes from pressing a button, not from being in the class. A student can press and never join, or join from a saved Meet link without pressing. Part B fixes that. Apart from that, there are three things to fix before Production relies on Meet, and a handful of smaller improvements.

Nothing found will slow the app down at its current size. The slowest things are the "All dates" views of attendance reports (a fraction of a second after 4 years of data), covered in A9.

### Findings

**Priority 1: before Production relies on Meet**

| # | Finding | Why it matters | Fix |
|---|---|---|---|
| A1 | **Checked in comes from the button press, not from being in the call.** The Meet link stays the same for a room, so a student who saved it can join without pressing. And a press opens the class but doesn't prove they stayed, or even joined. | The attendance can say Checked in for a student who wasn't there, and Has not checked in for one who was. | Part B: check in from Meet. Keep the press as its own column. |
| A2 | **Not yet checked on the real Google:** that the account number on the Classroom class list is the same as the one Meet reports. Automatic matching depends on it (guide 21 section 12). | If they differ, nobody is ever matched automatically. Every person then needs **This is…** once, and Part B's automatic check-in would only work after that. | Test it on Staging with one test teacher and one test student (guide 21 section 12, testing step 5) before building Part B. |
| A3 | **Calls to Google have no time limit.** If Google is slow to answer, the Class Schedule page, Join class (when the room's link is refreshed, every 6 hours) and the batch page's room buttons wait until Vercel stops the page. | One slow Google answer can make a page hang for many seconds, and a student pressing Join class waits too. | Give every Google request a time limit (about 8 seconds), and the sign-in request too (`lib/google/auth.ts`). On a timeout, the page says "Google Meet didn't answer" and the student still gets the class link saved before. |
| A4 | **The Google connection may stop every 7 days**, if the app's Google sign-in screen is set to *External* and *Testing* in Google Cloud. Google then makes refresh tokens expire after 7 days. | Every Meet and Classroom feature stops, with "The app couldn't sign in to Google", until a new token is made. | In Google Cloud › Google Auth Platform › Audience, check the app is **Internal** (Workspace) or **In production**, for both the Staging and the Production Google accounts. |

**Priority 2: improvements**

| # | Finding | Why it matters | Fix |
|---|---|---|---|
| A5 | **Only the room's latest call is read.** When everyone drops out at once (for example, the teacher's internet goes), Google ends the call, and the rejoin starts a new one. A call opened more than 30 minutes before the start doesn't count at all. | After a restart, people seen only in the first call disappear from **In Meet**. If the room was opened very early, the page says "Nobody has started the Meet call yet" all class. | Read every call in the room that overlaps the class time, from the check-in opening to the end, and combine them. Needed for Part B anyway. |
| A6 | **Meet rooms are open: anyone with the link can join** (decided on 14 Nov, so teachers on personal Gmail don't have to let students in). | A forwarded link lets strangers in. They show as unidentified guests, and nothing stops them. | Kept as decided. If it ever happens: **Recreate room** on the batch page closes the old link. Later, if teachers move to the Workspace, switch rooms to "trusted" (`MEET_ACCESS` in `lib/google/meet.ts`). |
| A7 | **The 20-second memory of Google's answer is per server copy.** On Vercel, several copies can run at once, and each asks Google separately. | Fine today. With many staff and teachers watching many classes at once, Google gets more questions than needed. | Nothing now. If it grows, keep the latest answer in a small database table shared by all copies. Part B's saved Meet times would make that easy. |
| A8 | **The whole Class Schedule page is rebuilt every 30 seconds** for each person watching: about 10 database reads per live class, plus Google. | Fine at this size (a few classes, a few viewers). It is the first thing to change if the page ever feels slow. | Later: refresh only the live cards from a small data address, not the whole page. |
| A9 | **Attendance reports read the whole date range, then pick the batch or student.** The database can't narrow its "marks this person may see" step early. | Timed with 4 years of data: the student card's **All** 0.27 s (12 weeks: 0.02 s), the Attendance page summary for **All** 0.36 s (4 weeks: 0.01 s), the **All Attendance** list for **All** 0.60 s (4 weeks: 0.02 s). Batch attendance 0.003 s, and a Join class press 0.008 s (the first press of the day, which also starts that day's attendance) or 0.001 s after that. It grows in step with the data. | Not urgent. Later, pass the batch, student and teacher into that step so it reads only their marks. |
| A10 | **The same rules live in two places.** The class times window (15 minutes before, 60 after, late after 10) is in the database and again in the code (`CLASS_WINDOW`). The weekly and extra class pages each have their own copy of the code that asks Meet. | If one copy is changed and the other isn't, the page says "class now" while the database refuses the check-in, or the two Meet panels behave differently. | One shared Meet module for weekly and extra classes. A test that fails if the two windows differ. |

**Priority 3: good practice**

| # | Finding | Fix |
|---|---|---|
| A11 | The matching logic (who in the call is which student, class states, "is this call for this class") is written to be tested on its own, but there are no tests for it. Only the database has tests. | Add small code tests for `lib/liveClass.ts`, run in the same GitHub check as the database tests. |
| A12 | Links made automatically from the Classroom class list aren't written to the link history (`google_link_events`). Only **This is…** and **Not them?** are. | Write a history row for those too, saying "Classroom list" as who made it. |
| A13 | Saved callers' names and part-hidden phone numbers (`meet_call_guests`), Google account emails from Classroom (`google_people`) and the link history are kept for ever. This is children's data. | Choose how long to keep them (for example, delete one-class caller links after 90 days), and mention Meet in the privacy notice for families. |
| A14 | Problems with Google are only written to the server log. Nobody is told when the Google connection stops working, until someone opens a page. | Error alerts (for example Sentry, already on the list in guide 17), or a daily check that emails staff when Google sign-in fails. |
| A15 | Opening `/extra-classes/<id>/meet` can create a Meet room (a change made by just opening an address). | Harmless today (only staff or the class's teacher, only that class's room). Better as a button, like **Create Meet room** for batches. |
| A16 | Teachers' joining isn't recorded anywhere once the class ends. It is only shown live (**teacher not detected**). | Part B, step 6. |

### What was checked and found fine

* **Security rules:** students and families can't see Meet rooms, links or other students. A teacher sees only their own open batches, their own students' links (without emails), and only links people in their own batch. Logins can't write the room, link or history tables directly. Checked by tests 65, 66, 71, 72 and 73.
* **Join class:** the database checks the class is the student's, the time, Present or Late, and first press wins, all in one step, so two presses at once can't make two marks. The student still gets into the class if saving the mark fails.
* **Indexes:** the queries used by Join class, the batch attendance, the Class Schedule and the links all use indexes (classes by batch and date, marks by class and student, links by student and teacher).
* **Google use:** the access token is reused for an hour. A busy Google (429) or a hiccup on a read is tried once more. The Classroom list is read only when someone in the call is unknown, and kept for 2 minutes. Meet links are refreshed at most every 6 hours.
* **Wording:** "No join detected" is never written as absent. The page never changes the attendance by itself.

### Suggested order

1. A2 (test the account numbers on Staging) and A4 (check the Google sign-in setting). These are settings and a test, no code.
2. A3 (time limits on Google calls). Small.
3. Part B, which includes A5 and A16.
4. Then A10, A11 and A12 together. Later, when needed: A7, A8, A9, A13, A14, A15.

---

## Part B. Latest plan: Checked in from Google Meet (students and teachers)

This is the plan as discussed on 19 Nov. **Built the same day** (guide 21 section 15), with these choices: (1) the press counts only when Meet can't see the class (no room made by the app, nobody started the room, or Google couldn't be reached); when Meet sees the call it decides, and a press-only check-in goes back to Has not checked in at the final check, with the press time kept; (2) a teacher is late after 5 minutes; (3) no timer, with a catch-up when the app is opened. Where the build differs from the plan below, guide 21 section 15 is right: a press still checks the student in straight away (**Checked in (button)**).

### 1. The idea

**Checked in** comes from Google Meet: the time Meet says the person joined the batch's (or extra class's) Meet call. Pressing Join class only opens the class. The press is still shown in its own column, **Pressed Join class**, as extra evidence.

### 2. What Meet gives the app

For every call in a room the app made, Google keeps who was in it, even after the call ends:

* each person: a Google account number (signed in), or the name they typed (not signed in), or a part-hidden number (phone),
* each stretch they were in the call (joined at, left at). Someone who drops out and comes back has two stretches.

Google keeps these call records for a limited time after the call (about 30 days in Google's documentation; to confirm on Staging), so the app must save what it needs.

### 3. When the app asks Meet (no timer)

There is no timer. The app asks Meet, and saves what it finds, whenever someone looks at a class:

* the batch page's attendance for that day (and an extra class's attendance),
* the Class Schedule's Live now and class details (staff and teacher),
* a **Refresh from Meet** button on the attendance, for staff and the teacher.

Present or Late is still exact, because it comes from Meet's join time, not from when the app asked. If nobody opens any of these pages, the class fills in the next time someone does, as long as Google still has the call. A timer can be added later (Supabase calling the app every few minutes during class times) if gaps show up.

### 4. Who counts as checked in

* **Students:** found in the call, matched by their linked Google account, or by a **This is…** link for that call (phone or signed-out). Their **first** join decides it: up to 10 minutes after the start is **Present**, later is **Late**. Shown as **Checked in** or **Checked in late** until the teacher saves the attendance, as today.
* **Never seen in the call:** stays **Has not checked in**, and counts as absent once the check-in time is over, as today.
* **Joined with an account the app doesn't know:** stays **Has not checked in**, and shows under Unidentified guests. As soon as someone picks **This is…**, they are checked in from their real join time.
* **The teacher's or staff's mark always wins.** Meet never changes a mark they saved.

### 5. Reconnects, early joins and restarts

* **Drops out and comes back:** the first join counts. Minutes in the call are added up across stretches, so the gap doesn't count.
* **Phone or signed-out caller rejoins:** Meet sees a new caller. The same name and the same way of joining, in the same call, count as the same person (built on 18 Nov).
* **Everyone drops at once and the call restarts:** every call in the room during the class time is read and combined (A5).
* **Joins early:** any join from the check-in opening (15 minutes before the start) counts, whenever the room was opened.

### 6. Teachers

Saved for every weekly and extra class: **first join, last leave, minutes in the call, and how many times they dropped out**. They are **on time** up to a number of minutes after the start (to choose; 0 suggested), otherwise **late**, and **did not join** if Meet never saw them. Shown on the class's attendance, with a teacher filter on the Attendance page for a monthly view. Staff can correct a teacher's record, with a reason, like student marks. A teacher sees only their own record. A teacher's Google account must be recognised, the same as students' (Classroom list, or one **This is…**).

### 7. Batches Meet can't see

A batch with a pasted Classroom link (no Meet room made by the app), or a moment when Google can't be reached, has no Meet information. What happens then is the choice on the card: the press counts as a fallback (recommended), or nothing does.

### 8. What gets built

* A new SQL script (Staging first): a table of Meet times per class and person (students and teacher), "Meet" as a new way a mark can be made, the teacher record and its corrections, all written only by the server, read with the same rules as attendance.
* The app: read every call of the class's room, combine reconnects, save, then mark Checked in. The time limit on Google calls (A3) goes in with it.
* The batch attendance, extra class attendance, Class Schedule and Attendance page show **Checked in (Meet) · 4:02 PM** and the teacher's line.
* Tests: matching, reconnects and restarts, staff marks winning, teacher rules, and the fallback.
* Guides 21 and 24 updated.

### 9. Before building

1. A2: confirm on Staging that people are recognised in Meet (if not, This is… is needed once per person, and the plan still works after that).
2. Your choices: press as fallback or not (card in the thread); minutes after the start a teacher counts as late (0 suggested); and whether "no timer" is fine to start with (recommended).
