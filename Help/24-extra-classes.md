# 24. Extra classes

Built 15 Nov 2026. **Staging only** until go-live.

An **extra class** is a one-off class on a set date for one or more students, outside their weekly batch: a catch-up for a missed class, extra practice or exam prep. Staff book it for a student with a teacher and a time; it gets its own Google Meet room and its own attendance, and it shows on the student's, the teacher's and the family's pages. Everything that happens to it is kept in a history nobody can change.

Design and decisions: the Claude Doc "Extra classes for one student: design" (14 Nov 2026), option C.

**Since 19 Nov 2026:** students in an extra class are checked in by joining its Google Meet call, and the teacher's join is recorded, the same as weekly classes (guide 21 section 15). The class page has a **Google Meet** box above its attendance.

---

## 1. Setting it up (once, on Staging)

1. In the Supabase **Staging** project, open **SQL Editor**, paste `supabase/migrations/20261115000001_extra_classes.sql` and press **Run**. It needs `20261114000001_meet_rooms.sql` (and everything before it) to have run first. It is safe to run twice.
2. Nothing new in Google: the Meet permission added on 14 Nov (`meetings.space.created`, guide 21 section 12) already lets the app make rooms for extra classes. Nothing new in `.env.local` or Vercel.
3. Commit and push the code to the `staging` branch. Vercel redeploys Staging on its own.

Until the script has run, the Extra classes page, the extra class form and the student page card say "The database is not ready for extra classes yet". Everything else works as before.

## 2. Creating an extra class (staff)

Two ways in, both opening the same form:

* **Students** › the student › **Extra classes** card › **Create extra class** (the student is filled in).
* Menu › **Extra classes** › **Create extra class** (choose the student first).

The form:

| Field | What to fill in |
|---|---|
| **Student** | Search by name or code and choose. **Add another student** for a small group: there is no limit. Once a subject is chosen, only students who take it now are listed. |
| **Makes up for** (each student) | Optional: one of that student's missed classes in the subject in the last 8 weeks. This makes it a catch-up for that class (shown on the class, in the list and in the CSV). |
| **Subject** | One of the subjects every chosen student takes now (chosen for you when there is only one). |
| **Teacher** | The teacher of the first student's batch in that subject is suggested; any teacher who hasn't left can be chosen. |
| **Date**, **Start time (UK)**, **Length** | 30, 45, 60, 90 or 120 minutes (60 unless you change it). |
| **Type** | Catch-up, Extra practice, Exam prep or Other. |
| **Note** | Optional, up to 500 characters: what to cover. Staff and the teacher always see it. Tick **Show the note to the family** to show it in the student login too. |

**Clash check.** While you fill in the form, the **Clash check** box says whether the time works:

| Check | Result |
|---|---|
| The teacher has another extra class that overlaps | Refused: "Tom One already has extra class X-003 (Sam One) on Mon 17 Nov 2026, 16:30–17:15. Choose another time or another teacher." |
| The teacher has a weekly batch class on that weekday at the same start time | Refused (the same rule as batch times, guide 03) |
| The teacher has a weekly batch class that overlaps (weekly classes are taken as 60 minutes) | Warning |
| The teacher is on leave | Warning |
| A student has another extra class that overlaps | Refused |
| A student has their own weekly class then | Warning |
| A student or the teacher has left | Refused |
| The time has passed | Refused: use **Record a past extra class** |

Closed batches and cancelled extra classes don't count.

**The other way round:** saving a batch's weekly class time (batch form, Bulk import or SQL) is refused when the time starts during one of the teacher's upcoming extra classes on that weekday: "Tom One has extra class X-003 on Wed 25 Nov 17:00–18:00, so a Wednesday class at 17:30 would start during it. Choose another time, or move the extra class first." The same applies when a batch is given to another teacher or reopened.

A warning can be overridden with **Create anyway**; the warning text is kept in the class's history. **Create extra class** stays greyed out while something is refused, until **Create anyway** is ticked, or until a needed reason is given. The database checks everything again when you press it, under a lock, so two people booking the same teacher at the same moment can't both get through.

After saving you land on the class's page (for example **X-012**). The class's **Meet room** is made straight away. If Google can't be reached, the page says so; press **Make Meet room** later, or it is made by itself when someone first presses Join class.

### Record a past extra class

For a class that happened but wasn't created beforehand: **Record a past class** on the Extra classes page, or **Record a past one** on the student card. The same form, but the class must have finished. It gets no Meet room. Take attendance straight after saving.

## 3. The class page

Press any row or link to an extra class (codes **X-001**, **X-002**…).

* **Actions** (staff): **Reschedule or change** (once the class has started this becomes **Change type or note**), **Create again** (same students, subject, teacher, length, type and note, new date), **Restore** (a cancelled class, until its start time; the clash rules are checked again first), **Open the Meet room** / **Join class (Meet)**.
* **Cancel this class** (staff, at the bottom): choose who asked (**Family**, **Teacher** or **Office**) and give a reason. Not possible once the class has finished or its attendance has been saved. The family never sees the reason.
* **Details**: when, the join and check-in times, subject (and the student's batch), teacher, type, note, who created it and when.
* **Meet room** (staff): **Make Meet room** or **Recreate room**. Moving a class keeps the same room. **Recreate room** gives Join class a new link straight away and then closes the old room: only invited people can get in without knocking (the app invites nobody, and nobody is there to let knockers in), and a call still going on in it ends. If Google won't close it, the message says so, and anyone who kept the old link may still get in. Rooms are open (anyone with the current link joins without knocking), as decided on 14 Nov (guide 21 section 12).
* **Students** (before the class) or **Attendance** (from 15 minutes before the start): see section 5. Staff also get **WhatsApp parent** with a ready message (a reminder before the class, "we haven't seen them join" during it, "cancelled" for a cancelled class).
* **Google Meet** box (from 15 minutes before the start, above the attendance): when Google Meet was last asked and what it found, the **Teacher** line (joined at, On time or Late, minutes in the call, drop-outs), **Refresh from Meet** (staff and the class's teacher) and **Correct the teacher's attendance** (staff, with a reason). See guide 21 section 15.
* **In the Meet call now** (staff, while the class is on): who is in the call, from Google Meet, matched by the Google accounts the Class Schedule page already knows (guide 21 section 12). "No join detected" is not the same as absent. Reload the page to update.
* **History**: every change, newest first, with who made it and the reason.

**Changing a class.** Moving it (date, time or length) or changing the teacher needs a reason, which goes in the history. If someone else changed the class after you opened the form, saving stops with "Pat changed this class at 14:02. Reload the page to see the change, then try again", so nobody overwrites someone else's change. This also covers students added or taken off and a changed missed class (but not check-ins or attendance marks). Once the class has started its time, teacher and students can't change.

## 4. The Extra classes page (menu › Extra classes)

The one place to see, filter and check every extra class. It works like the Attendance page.

* **Filters** (kept in the page address, so a link or bookmark opens the same view): **Dates** (Last 4 weeks and upcoming, This week, Next 7 days, Last 4 weeks, This term, All, Custom), **Status**, **Student**, **Teacher**, **Subject**, **Type**, **Cancelled by**, **Booked by**, **Code**, and **Catch-ups for a missed class only**. **Clear** resets them.
* **Tiles** for the chosen dates: Upcoming, Live now, Mark attendance, Done, No-shows, Cancelled, Hours taught. Press a tile to show only that status; press it again to show all.
* **List** tab: when, code, each student with their result, subject, teacher, type, status and who created it. 50 a page; upcoming soonest first, then past classes newest first.
* **Needs attention** tab (staff): attendance to take, upcoming classes whose teacher has left or is on leave, classes in the next 24 hours with no Meet room, upcoming classes with a student who is paused or leaving, and no-shows in the last 4 weeks that haven't been booked again (with **Create again**).
* **History** tab: every change to every extra class, with its own filters (the dates are when the change was made, **Event**, **Done by**, Student, Teacher, Code).
* **Export CSV**: everything the filters show on the List or History tab, all pages, ready for Excel or Google Sheets.

**Statuses** are worked out from the time and attendance, not typed in:

| Status | Meaning |
|---|---|
| **Upcoming** | More than 15 minutes before the start |
| **Live now** | From 15 minutes before the start until the end |
| **Mark attendance** | Ended, and attendance hasn't been saved for every student |
| **Done** | Register saved, at least one student present or late |
| **No-show** | Register saved, every student absent |
| **Cancelled** | Cancelled (the only status that is stored) |

## 5. On the day

* **Join time:** from 15 minutes before the start until the end (start + length). Late after 10 minutes. The same window as weekly classes (`class_window()`).
* **Students and families:** an **I'm here, open class** button on the student's dashboard and in **My classes**, during join time only. Pressing it checks the student in straight away (**Checked in (button)**, Present or Late after 10 minutes) and opens the class's Meet room. The Meet link is never on the page; the server hands it over only after the check-in.
* **Checked in from Google Meet** (since 19 Nov): a student seen in the class's Meet call is **Checked in (Meet)** from their first join, even without pressing. Once the class is over, a press with no join in the call goes back to *Has not checked in* (the press time stays), unless Meet couldn't see the class (no Meet room, nobody started it, Google couldn't be reached) or someone in the call couldn't be identified. Phone and signed-out callers can't be linked on an extra class (no **This is…**), so they stay unidentified and presses are kept. A saved mark is never changed. Guide 21 section 15 has the details.
* **Teacher:** **Join class** on the dashboard's Next class box and on the class page, during join time only. The server checks this too: outside join time the teacher gets "Join class opens at 16:15" instead of the room. Staff can open the room at any time (**Open the Meet room**).
* **Register:** its own, with only the students of that extra class. **Present**, **Late** or **Absent** per student; a check-in shows as chosen but stays "Checked in (Meet)" or "Checked in (button)" until attendance is saved, and the **In Meet / Join class** column shows when Meet saw them in the call or when they pressed; changing a saved mark (or giving a checked-in student a different one) needs a reason, checked one save at a time per student so two saves at the same moment can't skip it; every change is kept in the history. Students left blank stay as they are. The class's teacher and staff can take it.
* Extra classes are **not** part of the weekly attendance figures (the Attendance page, the student Attendance card, the % on the student page and the family's weekly attendance). They have their own line.

## 6. What a teacher sees

A teacher sees only their own extra classes, everywhere; the database enforces it.

* **Dashboard › Next class:** extra classes sit in the same list as batch classes, with the purple **Extra** label: "Sam Patel · Catch-up · Maths · 17:00–18:00", and **Join class** from 15 minutes before.
* **Dashboard › Extra classes:** attendance to take (ended, not saved), and for 48 hours after the office books, moves, cancels, restores, gives a class to another teacher or adds or takes off a student: **New**, **Moved** ("Moved from Tue 11 Nov, 16:00"), **Cancelled**, **Back on**, **Now yours**, **Moved to another teacher**. Hidden when there is nothing to show.
* **Menu › Extra classes:** the same page limited to their classes, without Create, Teacher, Created by, Cancelled by or Needs attention.
* **The class page:** details, the note, Join class, attendance and the history. "To move, cancel or change this class, ask the office."
* **Student page:** the Extra classes card shows only the extra classes they teach.
* Teachers can't create, move or cancel (decision of 14 Nov).

## 7. What students and families see

Never the internal note (unless **Show the note to the family** is ticked), who created it, or the office's reasons.

* **Dashboard:** an extra class in the next 7 days shows at the top with its date, time, subject and teacher, and **I'm here, open class** at join time.
* **My classes › Extra classes:**
  * **Upcoming:** date, time, length, teacher, type, the note if shown, the check-in times, **I'm here, open class** during join time. A moved class says "Moved from Tue 11 Nov, 16:00"; a cancelled one shows **Cancelled** for 7 days.
  * **Taken:** every past extra class, newest first, with the result (Present, Late, Absent, Checked in, Cancelled, Not marked yet).
  * A line at the top: "Extra classes: attended 4 of 5 · 5 taken this term". Cancelled classes count in neither number.
* A family login sees the extra classes of the child chosen in the switcher.

## 8. The student page card (staff)

Under the Attendance card, the **Extra classes** card stays the same size however many there are: the next 3, the last 5 taken with this student's result, this term's counts (taken, absent, cancelled), **Create extra class**, **Record a past one**, and **See all N in Extra classes →**, which opens the Extra classes page filtered to that student.

## 9. Class Schedule and Attendance pages

* **Class Schedule:** extra classes on now appear under **Live now** with the **Extra** label and how many students have checked in (open one for who is in the Meet call), and a new **Extra classes this week** table sits under Today.
* **Attendance:** extra classes aren't counted there; the page says so and links to Extra classes.

## 10. When people leave, and deleting

* **A student who leaves** (status Left): their upcoming extra classes are cancelled ("Student left", asked by Office). On a class with other active students, only they are taken off it. Both go in the history.
* **A teacher who leaves or goes on leave:** their upcoming extra classes show under **Needs attention › Needs a teacher**; use **Change teacher**.
* **Deleting:** extra classes are never deleted, only cancelled. Their history is append-only in normal use: the database refuses changes and deletes from the app, scripts and the SQL Editor. The exception is `supabase/clear_all_people_data.sql`, which clears all test people and their extra classes together; and the database owner (Supabase project admin) can always remove the protection, so it guards against mistakes, not against the project's own admins.

## 11. The database

Script: `supabase/migrations/20261115000001_extra_classes.sql`. Tests: `Automation Testing/database/71-extra-classes.test.sql` (104 checks).

| Part | What it is |
|---|---|
| `extra_classes` | One row per class: code (X-001…), subject, teacher, start and length (end worked out), type, note and whether the family sees it, the student's batch, recorded afterwards, its Meet room, cancelled (when, by whom, who asked, why), a version number, who created it and when |
| `extra_class_students` | Who is on it: the missed class it makes up for, the mark (Present, Late, Absent), whether it was a portal check-in or attendance, check-in time, who marked it and when |
| `extra_class_events` | The history: booked, recorded, moved, teacher changed, details changed, student added or taken off, cancelled, restored, clash warning overridden, Meet room, check-in, attendance. Written by the database itself, so it holds for the app, scripts and the SQL Editor alike. Append-only in normal use (see section 10) |
| `extra_class_problems`, `extra_class_check` | The clash rules (section 2), for the form and for saving |
| `save_extra_class` | Create, record or change a class in one go: checks, the version, reasons, the lock, then saves |
| `cancel_extra_class`, `restore_extra_class` | Cancel (who asked and why) and restore |
| `join_extra_class` | A student or family check-in at join time |
| `save_extra_register` | Attendance (staff, or the class's teacher) |
| `extra_class_detail`, `extra_class_list`, `extra_class_history`, `extra_class_attention` | The class page, the list with its filters and tiles, the History tab and Needs attention |
| `teacher_extra_changes`, `my_extra_classes` | The teacher's dashboard changes, and the student and family login |

**Who can do what** (the database enforces every line):

| | Staff | The class's teacher | Student or family |
|---|---|---|---|
| Create, record, change, cancel, restore | ✅ | ❌ | ❌ |
| See the class, its students and history | ✅ all | ✅ own classes | Own classes, without notes (unless shown), who created it or reasons |
| Take attendance | ✅ | ✅ | ❌ |
| Check in (Join class) | — | — | ✅ at join time |
| Parent phone (WhatsApp parent) | ✅ | ❌ | ❌ |

Teachers and students read only through the functions, which check who is asking; staff can also read the tables. Only the app's server writes the Meet room. The clash check takes the same lock as the batch class-time check, and each checks the other's times, so a batch time and an extra class can't be saved into the same slot, at the same moment or later.

## 12. Testing on Staging

1. Run the script (section 1) and open **Extra classes** in the menu: the tiles show 0.
2. Open a student › **Create extra class**. Choose a time that clashes with the teacher's weekly class: the Clash check refuses it. Choose one that overlaps another student's weekly class: a warning and **Create anyway**. Book a free time: you land on X-001 with a Meet room.
3. **Reschedule or change**: move it without a reason (refused), then with one. The History shows both times. Open the form in two tabs, save in one, then in the other: the second is refused. Do the same with **Add another student** in the first tab: the second tab's save is refused too.
4. Sign in as that teacher: the class is in Next class with the Extra label, and the dashboard shows **New** and **Moved**.
5. Sign in as the student (or family): the dashboard and My classes show it. Within 15 minutes of the start, **I'm here, open class** checks in and opens Meet; the class page shows "Checked in (button)" and the time. Once the student is in the call (with a Google account the app knows), **Refresh from Meet** on the class page shows "Checked in (Meet)" and the Teacher line shows the teacher's join (guide 21 section 15, after `20261119000002_meet_check_in.sql` has run).
6. Take attendance as the teacher. Change a mark without a reason (refused), then with one.
7. Cancel another class (asked by Family): the student sees Cancelled; the teacher sees Cancelled on the dashboard. Restore it.
8. Set a test student to Left: their upcoming extra class is cancelled, or they are taken off a group class.
9. Check the List, Needs attention and History tabs, the filters, and both CSV exports.
10. On a batch of the same teacher, add a class time that starts during an upcoming extra class on that weekday: it is refused, naming the extra class.
11. As the teacher, open `/extra-classes/<id>/meet` an hour before the class: it says when Join class opens. As staff it opens the room.
12. **Recreate room** on an extra class, then try the old Meet link in a private window: you are asked to knock (nobody admits you). Join class opens the new room.

## 13. Production (at go-live)

Run `20261115000001_extra_classes.sql` on the Production database on its own, after `20261114000001_meet_rooms.sql` (the Prod Sql files stop at `20261111000003`, guide 13). Nothing else to set up. The check-in from Google Meet for extra classes comes with `20261119000002_meet_check_in.sql`, later in guide 13's order.

## 14. Known limits

* A batch class time is checked against extra classes by its **start**: a weekly class that starts before an extra class but runs into it isn't refused, because weekly classes have no set length (the extra class booking warns about it instead).
* Two people pressing **Make Meet room** at the same moment can each make a room in Google; only the first is saved and shown, so the other is just an unused room in the app's Google account.
* The Meet call panel's 20-second memory is per server copy (on Vercel several may run), so it cuts Google calls rather than guaranteeing one per 20 seconds.
* **No-show** is for the whole class (every student absent). On a group class one student's absence shows on their own result, and on the student card's "absent" count.
* No charging and no late-cancellation flag (decisions of 14 Nov). The check-in doesn't record whether a student or a family login pressed it.
* The class page's Meet panel and Google Meet box update when the page is reloaded (the Class Schedule page refreshes itself). Opening the page asks Google Meet at most every 2 minutes; **Refresh from Meet** asks straight away.
