# 21. Google Classroom link and attendance

Built 11 Nov 2026 (the Attendance page and the new student card on 13 Nov, section 10; the **Create Google Classroom** button on 13 Nov, section 11; the **Class Schedule** page with live Google Meet attendance on 14 Nov, section 12; the teacher's own Class Schedule on 18 Nov, section 13; linking by the teacher and of phone and signed-out callers on 18 Nov, section 14; **checked in from Google Meet** and the teacher's join on 19 Nov, section 15). **Staging only** until go-live. Plan: "Attendance and Google Classroom plan" (Claude Doc, https://claude.ai/artifact/8i9kJeLWu2VKFapG3wnBni).

Each batch can have one **Google Classroom link**. Students in the batch (and the family login) get a class button in their login, and the batch's teacher gets a **Join class** button on the batch page. At class time the student's button says **I'm here, open class**: pressing it is a **portal check-in**. A check-in counts as attended straight away (decided 11 Nov 2026) but shows as **Checked in** until the teacher confirms or corrects it. Staff and the teacher can see and correct attendance in the batch's **Attendance register**. Families see their child's attendance in the student login.

**Since 19 Nov 2026 (section 15):** for a batch with a Meet room made by the app, a student is checked in by **joining the class's Google Meet call**. The Join class press still checks them in straight away, but on its own it only counts when Meet can't see the class.

Sections 1 to 9 are stages 1 to 3 of the plan: a link pasted by staff. Stage 4, the **Create Google Classroom** button that makes the class from the app and invites the teacher, is section 11. Both kinds of batch work the same for students and attendance.

---

## 1. Setting it up (once, on Staging)

1. In the Supabase **Staging** project, open **SQL Editor**, paste `supabase/migrations/20261111000001_class_link_attendance.sql` and press **Run**. It needs `20261108000001_gcse_year_groups.sql` (and everything before it) to have run first. It is safe to run twice.
2. Nothing new in `.env.local` or Vercel. No new Google permission is needed: the app does not talk to Google for this.
3. Commit and push the code to the `staging` branch. Vercel redeploys Staging on its own.

Until the script has run, the batch page says "The database is not ready for this yet" in the new sections, and everything else works as before.

## 2. Adding or changing a batch's class link (staff)

1. Create the class in **Google Classroom** as usual and copy its link (it starts with `https://classroom.google.com/`). A Google Meet link (`https://meet.google.com/…`) is also accepted.
2. In the app: **Batches** › the batch › **Google Classroom** card.
3. Paste the link and press **Save link**. The card shows when it was last changed and by whom.
4. To replace it, paste the new link over the old one and press **Save link** again. Students get the new link the next time they press Join class.
5. **Remove link** takes the Join class button away from students and the teacher.

Only Google Classroom and Google Meet links can be saved. Anything else is refused, by the app and by the database.

Teachers see the link and the **Join class** button but cannot change it ("Ask the office to add it").

The **Batches** list also has a **Class** column with **Join class** for open batches that have a link.

## 3. What students and families see

* **My classes**: one big button on each class that has a link. During the check-in times it says **I'm here, open class**; at other times **Open classroom**. The check-in times are written under it (for example "Monday 15:45–17:00, late if more than 10 minutes after the start").
* An **Attendance** line: "Attended 10 of 12 classes · 1 late · 2 absent · 1 checked in, not yet confirmed", over the last 12 weeks, with the last 6 classes listed. An unconfirmed check-in shows as **Checked in** (or **Checked in late**) until the teacher confirms it.
* **Dashboard**: the same button under each class in the Class schedule.
* The button's words are only a guide: the database decides whether a press counts, so a page left open past class time can't check anyone in.
* The link itself is never on the page. Pressing the button asks the app for it, the app records the check-in (only inside the check-in times), then opens Google Classroom in the same tab. Pressing it at other times just opens the class and records nothing. The student sees their check-in under **Attendance** when they come back to My classes.
* A closed batch, or a class the student has left, has no button.

Pressing it twice does no harm: the first press inside the check-in times counts, later ones change nothing.

A family login can switch between its children, so a parent can check in for a child. That is why a check-in is shown as "not confirmed" on the register until the teacher ticks it.

## 4. How the automatic marking works

| When the student presses Join class | Result |
|---|---|
| From **15 minutes before** the class start time up to **10 minutes after** | **Checked in** (counts as present) |
| From 10 minutes after up to **60 minutes after** the start | **Checked in late** (counts as late) |
| Any other time, or on a day with no class | Opens the Classroom, **nothing is recorded** |

* Class times are the batch's **Days and times** (UK time; summer time is handled).
* The first press of a class day creates that day's register, with **every student in the batch marked Absent ("Has not joined")**. Each press then turns that student to Checked in or Checked in late.
* **One class time per batch per day.** Each class day has one register, so the batch form refuses two times on the same day ("A batch can have only one class time on Monday"). Make a second batch if a group really meets twice in a day.
* To change the window (for example for 90-minute classes), change the three numbers in the `class_window()` function in the database script (minutes before, minutes after, late after) and run it again. The batch page and guide text update themselves.

## 5. The Attendance register (staff and the batch's teacher)

On the batch page, press **Attendance** at the top, or scroll to the **Attendance** card.

1. It opens on **today**. Choose another **Class date** and press **Show**, or click one of the **earlier classes** chips (they show joined / total).
2. Each student shows how their mark got there: "Checked in on the portal at 17:02 · not confirmed", "Has not checked in", "Set by Anna Smith", "Not marked yet".
3. Students who have checked in on the portal, or whose mark staff saved, are ticked. Students who **haven't checked in are left unticked**.
4. Tick **Present**, **Late** or **Absent** for anyone, then **Save register**. Only ticked students are saved, so saving during class leaves the others free to check in later.
5. When the class is over, **Save and mark the rest absent** saves your ticks and marks everyone still unticked as Absent.
6. **Saving confirms.** A ticked check-in becomes the teacher's mark when you save. What you save is final: a later check-in never changes it (it only notes the time).
7. **Corrections need a reason.** To change a mark that was already saved, or to give a checked-in student a different mark, type a reason in the small box under that student before saving ("Give a reason for changing Sam One to Absent" if it's missing). Up to 300 characters.
8. **Changes** under a student lists every saved change for that class: when, who, from what to what, and the reason. It can't be edited or deleted.
9. You can take a register by hand on a day with no class planned, or for a past day nobody checked in. Future dates are refused.

The register of a past day lists the students who were in the batch **on that day**: someone who joined later isn't on it and can't be marked for it, and someone who has left since is still there, marked "no longer in this batch". A teacher can only take the register for their own batches.

If nobody checks in and nobody takes the register, the day has no register (so holidays never count as absences). Today's students still show on the batch page as "Not marked yet", ready to take.

## 6. Where else attendance shows

* **Student page** (staff and the teacher): an **Attendance** card, one line of squares per class (section 10). The teacher sees only their own classes.
* **Attendance** in the menu: every batch's attendance with filters, a grid per batch, corrections and what needs attention (section 10).
* The older "Attendance %" in the student page header (last 28 days) includes these registers too.
* Neither counts a student as absent while their class is still running (until the check-in times have ended).

## 7. Testing on Staging

1. Run the script (section 1). Pick a test batch and add a class time for **today**, a few minutes from now.
2. Paste a Google Classroom link on the batch and save.
3. Sign in as a test student in that batch (guide 12). **My classes** shows Join class. Press it: Google Classroom opens.
4. Back on the batch page, **Attendance** shows the student "Checked in on the portal at … · not confirmed" ticked as Present, and everyone else unticked, "Has not checked in".
5. Change the student to Late: **Save register** asks for a reason. Type one and save, then open **Changes** under the student to see it. Press the button again as that student: their mark stays Late. Check in as a second student: they still show Checked in, because the save didn't touch them.
   As the student, the button says **I'm here, open class** during the check-in times and **Open classroom** outside them.
6. Press **Save and mark the rest absent**: everyone still unticked becomes Absent.
7. Check the family login and the student page show the attendance line.
8. Automated tests: `bash "Automation Testing/run-database-tests.sh" class-link` (108 checks) and `… attendance-report` (45 checks, section 10). The whole suite is 563 with the AI scripts.

## 8. Limits

* A check-in shows the class was **opened from the portal**, not that the student stayed. The teacher confirms or corrects it.
* Batches that already had two class times on one day keep them until they are next saved, when the form asks for one to be removed. To list them, run in the SQL Editor:
  `select b.code, bs.weekday, count(*) from batch_slots bs join batches b on b.id = bs.batch_id group by b.code, bs.weekday having count(*) > 1;`
* A student who opens Google Classroom some other way (its app, an old bookmark) is not counted; the teacher marks them by hand.
* Students use their **parent's Google account**: the Classroom must allow personal accounts (classes made from a personal Gmail do). Google says children 13 and under should use Classroom through Google Workspace for Education; worth checking before relying on it.

## 9. Go-live

Run `20261111000001_class_link_attendance.sql` on **Production** after `20261108000001`, as part of the go-live list (it is already inside `Prod Sql/01_schema.sql` if Production is built from that folder). Then run `20261113000001_attendance_report.sql`, `20261113000002_classroom_setup.sql` and `20261114000001_meet_rooms.sql` on their own, in that order. Run the automated tests first. For the Create button and Meet rooms, Production's Google account also needs section 11's setup steps 1 to 4 and section 12's setup steps 1 to 3.

## 10. The Attendance page and the student card (13 Nov 2026)

Built 13 Nov 2026. **Staging only** until go-live.

### Setting it up (once, on Staging)

1. Supabase **Staging** › **SQL Editor**: paste `supabase/migrations/20261113000001_attendance_report.sql` and press **Run**. It needs `20261111000001_class_link_attendance.sql` first. It only adds read-only report functions (no tables, nothing changes any data) and is safe to run twice.
2. Nothing new in `.env.local` or Vercel.

Until it has run, the Attendance page and the student card say "The database is not ready for this yet".

### The Attendance page (menu › Attendance)

For staff, and for teachers (who see only their own batches and students; the database decides).

* **Filters** at the top: **Dates** (This week, Last 4 weeks, Last 12 weeks, This term, All, or Custom… with two dates), **Batch**, **Student**, **Teacher** (staff only), and on All Attendance a **Show** list (Everything, Absent only, Late only, Checked in not confirmed, Has not checked in, Corrected marks). Press **Show**. The filters stay in the page address, so a bookmark or a link you send opens the same view. **Clear** goes back to the last 4 weeks, everything.
* **Five tiles**: Classes held, Attended % (present, late, absent), Check-ins not confirmed, Classes with no register, Corrections. Press a tile to jump to the matching list.
* **Attendance List**: choose a batch. Students down the side, class days across the top, one box per class: **P** present, **L** late, **A** absent, **C** checked in on the portal but not confirmed yet. A dark ring means the mark was corrected. **?** is a class with no register, **–** a day the student wasn't in the batch. Point at a box for the time, who set it and the reason. Press a date to open that day's register on the batch page. The right-hand column is each student's attended/total and %, red under 80%. Shows up to the latest 120 days of classes; use the dates to look further back.
* **All Attendance**: one row per student per class, newest first, 50 per page: date, batch, student, **Attendance**, set by, portal check-in time, and the latest change with its reason.
* **Corrections**: every saved change to a mark (from → to, reason, who, when). It can't be edited.
* **Needs attention**: registers to confirm (class over, still check-ins or "has not checked in"), classes with no register (planned from the batch's class times; ignore holidays), and students absent 2 or more classes in a row. Each has a button to the register.
* **Export CSV** downloads what the filters show (all pages, up to 50,000 rows) for Excel or Google Sheets.

Marks are changed on the batch's register, never on this page, so every change keeps its reason and history.

**This term** starts on 1 September, 1 January or 15 April. If your terms start on other days, change `TERM_STARTS` in `web/src/lib/attendanceReport.ts`.

### The batch page

**Attendance List** at the top of the batch page, and **Attendance List for this batch →** in its Attendance section, open the Attendance page for that batch.

### The student page Attendance card

The card stays the same size however many classes the student has had:

* Buttons for **4 weeks**, **12 weeks** (the default), **This term** and **All**.
* The attended %, and the present, late, absent and "checked in, not confirmed" counts.
* Warnings: absent 2 or more classes in a row, and check-ins not confirmed yet (press it for the list).
* One line per class (subject, batch, class times, teacher): a small square per class day, oldest on the left, with the first and last date under it, and attended/total on the right (red under 80%). Point at a square for the details; press it to open that day's register. A class with more than 60 days shows the latest 60 and "+N" for the rest.
* At the bottom, the last class and **See all N classes in Attendance →**, which opens the Attendance page for that student.

A teacher sees only their own classes on the card.

### Testing on Staging

1. Run the script (above). Open **Attendance** in the menu: the tiles and Needs attention fill in from the registers you already have.
2. Choose a batch with registers: the Attendance List shows the grid. Point at a box, then press a date: the batch register for that day opens.
3. On All Attendance choose **Show › Checked in, not confirmed**, then **Export CSV** and open the file.
4. Correct a mark on a register (with a reason): it appears on **Corrections** and with a ring in the grid.
5. Open a student: try the period buttons on the Attendance card and press **See all … classes**.
6. Sign in as a teacher: only their batches and students appear, and there is no Teacher filter.
7. Automated tests: `bash "Automation Testing/run-database-tests.sh" attendance-report` (45 checks).

## 11. Create Google Classroom from the app (13 Nov 2026)

Built 13 Nov 2026. **Staging only** until go-live.

On a batch with no class link, staff see **Create Google Classroom** in the batch page's **Google Classroom** section. One press makes the class in Google Classroom, and from then on the app looks after it:

* The class belongs to the **app's Google account** (the same one as Drive), so it stays with Pencil Maths when a teacher leaves.
* Students in the batch see **Join class** as soon as the class is active. Nobody has to invite or add them.
* The app **invites the batch's teacher**. Google emails them, and their **Join class** appears once they accept.

Pasting a link by hand (section 2) still works, for batches that already have a class.

### Setting it up (once, on Staging)

1. **Turn on the Classroom API.** Google Cloud console, the same project as Drive (guide 05) › **APIs & Services › Library** › search **Google Classroom API** › **Enable**.
2. **Add the permissions.** Google Auth Platform › **Data access** › **Add or remove scopes**. Under **Manually add scopes** paste these three, press **Add to table**, then **Update** and **Save**. Keep `drive.file`.
   * `https://www.googleapis.com/auth/classroom.courses`
   * `https://www.googleapis.com/auth/classroom.rosters`
   * `https://www.googleapis.com/auth/classroom.profile.emails`

   Leave **Audience** on **In production**. In Testing, Google expires the token after 7 days. Google may now say the app needs verification, because Classroom permissions are "sensitive". You don't need it: only you sign in, and the "Google hasn't verified this app" screen is expected (**Advanced › Go to PencilMaths Admin**).
3. **Make a new refresh token** with all four permissions. Use the OAuth Playground as in guide 05 step A5, with the same Client ID and secret. In **Input your own scopes** paste this one line (four permissions with spaces between them):

   `https://www.googleapis.com/auth/drive.file https://www.googleapis.com/auth/classroom.courses https://www.googleapis.com/auth/classroom.rosters https://www.googleapis.com/auth/classroom.profile.emails`

   Sign in with the **Staging Google account** (the one that owns the app's Drive folders). Tick every box Google shows. Copy the **Refresh token**.
4. **Replace `GOOGLE_REFRESH_TOKEN`** in `web/.env.local` and in Vercel (the Staging/Preview setting only), then redeploy. Drive keeps working, because the new token includes `drive.file`.
5. Supabase **Staging** › **SQL Editor**: paste `supabase/migrations/20261113000002_classroom_setup.sql` and press **Run**. It needs `20261111000001_class_link_attendance.sql` first. It is safe to run twice.
6. On each teacher's page, the **Email** must be the **Google account** they will use for Classroom. The form label now says so.

Until the script has run, the Create button doesn't show and the paste box works as before. Until the new token is in place, pressing Create says "The app's Google connection doesn't include Google Classroom yet".

### The steps on the batch page

After **Create Google Classroom**, the section shows three steps. ✓ means done, ○ waiting, and ! needs you.

1. **Class created** in Google Classroom, with **Open it**. It is named "*batch code* · *batch name*", with section "*subject* · *year*".
2. **Active.** Google's rule for a personal Gmail account is that a new class starts as **waiting to be accepted**, and the app can't skip it. Open [Google Classroom](https://classroom.google.com/) signed in as the app's Google account, press **Accept** on the class, then press **Check now**. A school (Google Workspace) account may go active straight away. Once the class is active, students see Join class.
3. **Teacher.** The app invites the batch's teacher at their email. When they accept Google's email, this step gets its ✓.

The buttons:

* **Finish setup** shows when something stopped or a step is still to do. It carries on from the last step that worked. However many times it is pressed, there is never a second class or a second invitation.
* **Check now** asks Google for news: has the class been accepted, has the teacher joined?
* **Resend invite** shows if the teacher declined, or was removed from the class.
* **Disconnect** makes the batch forget the class, so students lose Join class. The class stays in Google Classroom; archive it there if it isn't needed. Pressing Create again later finds the same class instead of making a new one.

Opening the batch page asks Google for news by itself: every couple of minutes while something is waiting, otherwise once a day. There are no background jobs.

### What students, teachers and staff get

* **Students:** Join class, and "I'm here, open class" at class time, works as in section 3, with the same attendance. It opens the class's **invite link**: the class address plus its class code. The first time, Google asks the student to join the class with their Google account (the parent's account). After that it opens the class. If class codes are turned off in the class's Classroom settings, the link is the plain class address, which only works for students who have already joined.
* **The teacher:** until they accept, their batch page says Google has emailed them an invitation. After that, Join class on the batch page opens the class as its teacher.
* **Staff:** the steps, **Open it**, and the class code.

### Changing the teacher

Change the batch's teacher as usual, then open the batch page. It says the teacher has changed. Press **Finish setup**: the app takes back the old teacher's invitation if it was still waiting, and invites the new teacher. A teacher who had already joined stays in the Google class until you remove them there (the class's **People** tab).

### If something goes wrong

| The page says | What to do |
|---|---|
| The app's Google connection doesn't include Google Classroom yet | Do setup steps 2 to 4 again. |
| The Google Classroom API is switched off | Setup step 1. |
| The app couldn't sign in to Google | The refresh token was revoked or has expired. Make a new one (step 3). |
| Google is busy | Wait a minute, then press Finish setup. |
| Add *name*'s Google account email on their teacher page | Add it on the teacher page, then press Finish setup. |
| This batch already has a class link | The batch already has a pasted link. Remove it first, or keep using it. |
| The class is archived | It was archived in Google Classroom, so students don't see Join class. Restore it there and press Check now, or press Disconnect. |

### Testing on Staging

Use a test batch, the Staging Google account, and test Gmail accounts for the teacher and the student. Don't use real families.

1. Do setup steps 1 to 6. Set a test teacher's Email to a test Gmail you can sign in to. Make them the teacher of a test batch that has no class link, and add a test student to the batch.
2. Batch page › Google Classroom › **Create Google Classroom**. Expect "waiting to be accepted". Accept the class in Google Classroom (Staging account), then press **Check now**. Expect: active, teacher invited, and a class code.
3. Sign in as the test student. Join class is there. In a browser signed in to the student's test Gmail, press it: Google should offer to join the class. Join, then press Join class again: it should open the class straight away. *Please tell me what happens here. The invite link's format comes from Google Classroom itself, not from Google's documentation, so this is the one step that hasn't been checked against the real Google.*
4. Accept Google's invitation email in the test teacher's Gmail. Open the batch page, or press Check now: the teacher has joined. Sign in as the teacher: Join class opens the class as its teacher.
5. Press Create on a second test batch two or three times quickly. Only one class appears in Google Classroom.
6. In Google Classroom, remove the teacher (**People**). Press **Check now**: the page says they are no longer in the class. Press **Resend invite**.
7. Press **Disconnect**: Join class goes for the student. Press **Create** again: the same class comes back, and no second class appears in Classroom.
8. Automated tests: `bash "Automation Testing/run-database-tests.sh" classroom-setup` (24 checks).

### Limits

* Staff manage the class in Google Classroom by signing in as the app's Google account, or as the teacher.
* The app never adds or removes students in Google Classroom. Students join with the invite link. To remove one from the class, remove them in Classroom; taking them out of the batch takes away their Join class.
* A class made by a personal Gmail account needs the one **Accept** press.
* Google limits how many classes and invitations one account can make in a day. Normal use stays well inside it. If Google refuses, wait and press Finish setup.
* Production uses its own Google account, so it needs setup steps 1 to 4 with that account at go-live.

---

## 12. Class Schedule and live Google Meet attendance (14 Nov 2026)

Built 14 Nov 2026. **Staging only** until go-live.

A new staff page, menu › **Class Schedule**, shows the classes on now and **who is in the Google Meet call** right now, students and the teacher. It also shows today's classes and the week's timetable.

It works because each batch gets its own **Meet room made by the app's Google account** (the Workspace account that also owns Drive and the Classroom classes). Google only tells an account who is in a call for rooms that account made, so the app makes and keeps the room. At class time, **Join class** opens that Meet room. At other times it opens Google Classroom as before, for class materials.

### What the page tells you, and what it doesn't

* **In Meet · since 16:02**: Google Meet says this person is in the call now.
* **Joined, then left · 16:02–16:20**: they were in the call and left.
* **No join detected**: Google Meet hasn't seen them in this call. This is **not the same as absent**. They may have joined from a Google account the app doesn't know yet (see *Matching* below), or by phone, or without signing in. Check the **Unidentified guests** list before deciding.
* **Meet not available**: Google couldn't be asked just now. The page says why.
* **Pressed Join class 16:01**: shown in its own column. A press is only a click on the app's button, not proof that someone is in the class. (Students' presses still make their portal check-in in the register, as in section 4.)
* **Register**: what the batch's Attendance register says. The page never changes the register. Staff and the teacher still confirm it as in section 5, using Meet as evidence.

### Setting it up (once, on Staging)

1. **Turn on the Meet API.** Google Cloud console, the same project as Drive › **APIs & Services › Library** › search **Google Meet REST API** › **Enable**.
2. **Add the Meet permission.** Google Auth Platform › **Data access** › **Add or remove scopes** › **Manually add scopes**: paste `https://www.googleapis.com/auth/meetings.space.created`, press **Add to table**, then **Update** and **Save**. Check that `drive.file` and the three Classroom permissions are still listed. If `drive.file` has gone, add it back the same way.
3. **Make a new refresh token** with all five permissions (OAuth Playground, **Use your own OAuth credentials** ticked, the same Client ID and secret, signed in as the Staging Google account). In **Input your own scopes** paste this one line:

   `https://www.googleapis.com/auth/drive.file https://www.googleapis.com/auth/classroom.courses https://www.googleapis.com/auth/classroom.rosters https://www.googleapis.com/auth/classroom.profile.emails https://www.googleapis.com/auth/meetings.space.created`

   Replace `GOOGLE_REFRESH_TOKEN` in `web/.env.local` **and** in Vercel (the Staging/Preview setting only), then redeploy.
4. Supabase **Staging** › **SQL Editor**: paste `supabase/migrations/20261114000001_meet_rooms.sql` and press **Run**. It needs `20261113000002_classroom_setup.sql` first. It is safe to run twice.
5. On each family, the **parent's email** should be the Google account the child uses for class, and on each teacher's page the **Email** should be their Google account. That is how the app recognises them in Meet (see *Matching*).

Until the script has run, the Class Schedule page shows only the timetable and Join class presses, with a red note. Until the new token is in place, making a room says "The app's Google connection doesn't include Google Meet yet".

### Meet rooms (batch page › Google Classroom section)

* **Create Google Classroom** now also makes the batch's Meet room. If that part fails, the class is still made, and the page says so.
* Batches whose class was made before 14 Nov, or that use a pasted link, show **Create Meet room** in a **Meet room** box. Press it once per batch.
* **Open the room** opens the Meet call (staff can use it to check the room works, at any time). The teacher's Join class opens the room only at class time, from 15 minutes before a class time; the server checks this too.
* **Recreate room** makes a new room for the batch, if Google has stopped recognising the old one. Students and the teacher get the new room through Join class straight away, because the app never hands out a fixed Meet link: it asks Google for the room's current link when someone presses Join class (and keeps it for up to 6 hours). The old room is then closed: only invited people can get in without knocking (the app invites nobody, and nobody is there to let knockers in), and a call still going on in it ends. If Google won't close it, the message says so, and anyone who kept the old link may still get in.
* The rooms are **open**: anyone with the link can join without knocking, as with an ordinary Meet link. This is how it was decided on 14 Nov, so that teachers on personal Gmail don't have to admit students. It is one setting in the code (`MEET_ACCESS` in `web/src/lib/google/meet.ts`), used for new and recreated rooms; ask if you want rooms where people outside the account must knock.

### Join class at class time

From 15 minutes before a class until 60 minutes after its start (the same window as the automatic attendance in section 4):

* **Students:** "I'm here, open class" records their check-in as before, then opens the **Meet room** instead of Classroom.
* **The teacher:** the batch page's header button says **Join class (Meet)**, and Join class in the dashboard's **Next class** box and in the **Batches** list opens the Meet room too. The teacher doesn't need to have accepted the Classroom invitation for this.
* **Staff:** the same buttons open the room. A staff member in the call shows under **Unidentified guests**, because only students and teachers can be linked.
* Outside the class time, Join class opens Google Classroom, so students who haven't joined the Classroom class yet can still do that (section 11) and everyone can find materials.

### The page (menu › Class Schedule, staff)

Teachers have their own, smaller Class Schedule with only their own classes: see section 13.


* **Live now**: one card for each class that is on, or starts within 15 minutes. The ring shows how many of the batch's students are in Meet. The teacher's line turns red, **teacher not detected**, when the class started 5 minutes ago or more and the teacher isn't in the call. The card also shows how many students pressed Join class and how many people in the call couldn't be identified.
* **Class details**: press a card, or a class in *Today*. A table lists the teacher and each student, with Google Meet, Pressed Join class and Register. During the class, **WhatsApp parent** shows beside a student with no join detected (when the family has a phone number). Buttons: **Open register** (the batch's register for today), **Open the Meet room**, **Close**.
* **Unidentified guests**: people in the call the app can't match to the batch. Choose who they are in **This is…** and press **Save**. Someone signed in to Google is remembered from then on, in every class. Someone who joined **by phone** or **without signing in to Google** is linked for **this class only** (**Save for this class**), because Google gives no way to know them next time. The batch's teacher can do this too: see section 14.
* **Today**: a timeline with **Later**, **Starting soon**, **Live** and **Done**, and the register line for each class (attended, late, absent, pressed Join class).
* **This week**: the timetable for Monday to Sunday. Each class opens its batch page.

**Updated 16:05:12** at the top shows when the page last asked. While a class is on, the page refreshes itself every 30 seconds, but only while its tab is on screen. **Refresh** asks straight away. Each answer from Google is kept for 20 seconds per class, so staff watching the same class mostly share one question to Google and the page stays light. This memory is per running copy of the app (Vercel may run several), so it is best-effort rather than a strict limit. Nothing runs in the background and nothing is saved on each refresh.

### Matching: how the app knows who is in the call

Google Meet tells the app a Google account number and a display name, not an email. The app links a Google account to a person once, and remembers it:

1. **From Google Classroom, by itself.** For a batch whose class was made with Create Google Classroom, the app reads the class's member list and matches by email: the teacher's Email on their page, or the parent's email on the family. Capitals, dots and anything after + in a Gmail address don't matter. It only reads the list while someone in the call is unidentified, and keeps it for 2 minutes. It only saves a sure match. **Only people on the class list can be matched this way:** a teacher who has accepted Google's invitation, and a student who has joined the class. Join class (Meet) works before that, so a teacher who hasn't accepted yet shows as an unidentified guest.
2. **By staff or the batch's teacher, with This is…** in the Unidentified guests list. Choose once and press Save: from then on that Google account is recognised in every class. Use it for pasted-link batches, for teachers who haven't accepted the invitation, for students who haven't joined the Classroom class, or for a parent account with two children.
3. **Phone and signed-out callers, for one class.** This is… → **Save for this class** links them for this call only (section 14).
4. **Not them?** beside a person in the table removes a wrong link. Next time that account joins, it shows as unidentified again.

Every link and unlink is kept in a history (who did it, when, and who it was linked to before), so a wrong link can be traced. See section 14.

Under each unidentified guest the page says **why** the app couldn't tell who it is:

| It says | What it means |
|---|---|
| Not on the Google Classroom class list | The teacher hasn't accepted the invitation, or the student hasn't joined the class (or it's someone else). Choose with This is…, or wait until they accept. |
| On the class list as a teacher/student (*email*), but no teacher or parent in this batch has that email | The email on the teacher page or the family is different from the Google account. Correct it there, or choose with This is…. |
| … is the parent's email for 2 students in this batch | One parent account for two children. Choose which child. |
| … is both the teacher's Email and a parent's email in this batch | The same Gmail is used for the teacher and a family (common when testing). Choose who it is. |
| This batch's class wasn't made with Create Google Classroom | A pasted link: there is no class list. Choose with This is…. |
| The Google Classroom class list couldn't be read | A Google problem, with the reason. |

*Still to check against the real Google:* that the account number in Classroom's member list is the same as the one Meet reports. If someone **has** accepted or joined the class and still shows "Not on the Google Classroom class list", the numbers are different, so automatic matching can't work and **This is…** is the way. Please tell me what the page shows.

### If something goes wrong

| The page says | What to do |
|---|---|
| The app's Google connection doesn't include Google Meet yet | Setup steps 2 and 3. |
| The Google Meet API is switched off | Setup step 1. |
| The app couldn't sign in to Google | The refresh token was revoked or has expired. Make a new one (step 3). |
| Google can't find this Meet room any more | Batch page › **Recreate room**. |
| No Meet room for this batch | Batch page › Google Classroom › **Create Meet room**. |
| Nobody has started the Meet call yet | Nobody has opened the room for this class yet. |
| The database is not ready for Meet rooms yet | Setup step 4. |

### Testing on Staging

Use a test batch, the Staging Google account and test Gmail accounts. Don't use real families.

1. Do setup steps 1 to 5. Give the test batch a class time a few minutes from now, a test teacher (Email = a test Gmail), and a test student whose family's parent email is another test Gmail.
2. Batch page › Google Classroom: make the class (section 11), or press **Create Meet room**. Expect the Meet room box with **Open the room**.
3. Sign in as the test student. At class time, press **I'm here, open class** in a browser signed in to the parent's test Gmail. Meet opens. Join the call.
4. Sign in as the test teacher in another browser. Press **Join class (Meet)** on the batch page and join the call.
5. Staff › **Class Schedule**. Within 30 seconds the class shows under Live now. Press it. Expect the teacher and the student as **In Meet**, or as unidentified guests if matching didn't work: use **This is…**, and tell me which happened.
6. Leave the call as the student. Within a minute: **Joined, then left**.
7. Make a second test class where the teacher doesn't join. After 5 minutes the card says **teacher not detected** in red.
8. Press **Recreate room** on the batch page, then Join class again: it opens the new room.
9. Automated tests: `bash "Automation Testing/run-database-tests.sh" meet-rooms` (30 checks).

### Limits

* Only calls in the app's own Meet room count. If a teacher starts their own Meet or Zoom instead, the page shows no joins.
* The teacher joins as an ordinary participant, not as the host. The app's Google account is the host, so host-only controls (such as removing someone) need that account, or the host settings in Meet.
* "No join detected" is never written to the register as absent. Marking stays with staff and the teacher.
* Classes that run past 60 minutes after their start drop off **Live now**; open them from *Today*.
* Production uses its own Google account, so it needs setup steps 1 to 3 with that account at go-live.

---

## 13. The teacher's Class Schedule (18 Nov 2026)

Teachers have **Class Schedule** in their menu too (between Attendance and Extra classes). It is the part of the staff Class Schedule that is about **their own classes**. It doesn't change classes or times. The only thing a teacher can change on it is who is who in their own Meet call (**This is…** and **Not them?**, section 14, added later on 18 Nov). The database rules from the teacher login (guide 15), the Meet rooms script (section 12) and the extra classes script (guide 24) give a teacher only their own classes. Automated test `72-teacher-class-schedule` (33 checks) makes sure it stays that way.

### What a teacher sees

* **Live now**: a card for each of their classes on now or starting within 15 minutes, weekly or extra (with the **Extra** label). Each card has **Join class** (opens the class's Google Meet room; the server checks again that it is class time) and **Open attendance** (today's attendance on the batch page, or the extra class's attendance). A batch with no Meet room shows **Open batch** instead, where the class link is. A weekly class's card also shows how many of the students are **in Meet**, any problem asking Google, how many people in the call couldn't be identified, and **Who is in the call**, which opens the class details (section 14). When nothing is on: "No class on right now. Your next class today: 4:00 PM TB-1."
* **Class details**: press **Who is in the call**, or a weekly class in *Today*. The same table as the staff page (Google Meet, Pressed Join class, Attendance) for the teacher and each student, with **Join class**, **Open attendance** and **Close**, and the **Unidentified guests** list with **This is…** (section 14).
* **Today**: their weekly and extra classes today in one timeline (**Later**, **Starting soon**, **Live**, **Done**), with the attendance line for each weekly class (attended, late, absent, pressed Join class), "No attendance yet" for a finished class with no attendance, and "Attendance not taken yet" for an extra class to mark.
* **Extra classes this week**: their own, without the Teacher column and without **Create one** (only the office creates extra classes).
* **This week**: their weekly timetable, Monday to Sunday. Each class opens its batch page.
* Under the timetable: their open batches that have **no class time yet** (so they can't be on the timetable), with "The office sets class times."
* The page refreshes itself every 30 seconds while one of their classes is on (only while the tab is on screen), like the staff page. While a weekly class is on it asks Google Meet who is in the call, sharing the same 20-second answer as the staff page, so a teacher and staff watching the same class don't each ask Google.

### What a teacher doesn't see (staff only)

* **WhatsApp parent**, parents' phone numbers and emails (the "why" under a guest leaves the email out and says "ask the office to check the emails"), the ring and **teacher not detected** (that is for the office to check on teachers).
* The name of someone **outside their batch** that a Google account is linked to: it shows as "linked to someone outside this batch", without This is…, and "If this is someone in your class, ask the office to change the link."
* Who is in the call for **extra classes** (staff see that on the extra class page; a possible follow-up).
* Other teachers' classes, closed batches, and another batch picked with a typed-in `?class=` link: the teacher page ignores it.

### How it is kept to their own classes

1. **The database** (the real lock): a teacher's login only returns their own **open** batches, those batches' class times, Meet rooms, classes and attendance, and only their own extra classes. A teacher who has left gets nothing. Checked by test 72.
2. **The app**, as a second lock: the page asks for this teacher's batches (`teacher_id`) and extra classes (`teacher`) only, so a mistake in a database rule later can't show another teacher's class on this page.
3. The staff-only parts run only on the staff page. **This is…** and **Not them?** go through the database's link functions, which let a teacher link only people in their own open batch (section 14). Join class (`/batches/<id>/meet`, `/extra-classes/<id>/meet`) still lets a teacher in only to their own class at class time.

### Scenarios

| Situation | What the teacher sees |
|---|---|
| New teacher with no batches or extra classes | "You have no classes yet. When the office gives you a batch or an extra class, it shows here." |
| A batch with no class time yet | Not on the timetable; listed under it as "No class time set yet". |
| The office moves a batch or an extra class to another teacher | It leaves this teacher's schedule and appears on the new teacher's straight away. |
| Covering someone else's class (substitute) | Make it an **extra class** for the covering teacher (guide 24), or change the batch's teacher. The cover teacher then sees it; the batch's usual teacher still sees their weekly class. |
| A batch is closed | It leaves the schedule. |
| Two of their classes at the same time | A red box: "Two of your classes are at the same time. Please tell the office…", naming them. New clashes are refused when saving (guide 24), so this only shows for times saved before those checks. |
| Teacher marked Left | They can't open the portal at all. |
| A login that is both staff and a teacher | Gets the staff page (as everywhere else). |

### Testing on Staging

1. Sign in as a test teacher who teaches one open batch with a class time today. Menu › **Class Schedule**. Expect only that batch in *Today* and *This week*, and no other teacher's batches.
2. Around class time (from 15 minutes before), expect the Live now card with **Join class** and **Open attendance**. Press both.
3. Give the teacher an extra class this week (staff › Extra classes › Create extra class). Reload: it is in *Today* (if today) and in *Extra classes this week*, with no Teacher column and no Create link.
4. Type `/class-schedule?class=<another teacher's batch id>` in the address bar: nothing extra shows.
5. Sign in as a teacher with no batches: expect the "You have no classes yet" message.
6. As staff, check the staff Class Schedule is unchanged.
7. Linking as the teacher: section 14, *Testing on Staging*.
8. Automated tests: `bash "Automation Testing/run-database-tests.sh" teacher-class-schedule` (33 checks).

---

## 14. Linking people in the Meet call: teachers, phone and signed-out callers (18 Nov 2026)

Built 18 Nov 2026. **Staging only** until go-live. SQL script: `supabase/migrations/20261118000001_meet_linking.sql`.

Two changes to **This is…** and **Not them?** (section 12, *Matching*):

1. **The batch's teacher can link people too**, on their own Class Schedule (section 13), in their own class only.
2. **Someone who joined by phone or without signing in to Google can be linked**, for that class only.

### Why phone and signed-out callers are only linked for one class

Google Meet gives a signed-in person a Google account number that is the same in every call, so the app can remember it. Someone who **dials in by phone** shows as a part-hidden number (such as +44 7*** ***123), and someone who joins **without signing in** shows only as the name they typed. Google gives them no number that lasts beyond the call. Remembering them by that name or part-hidden number would match the wrong person next time, so the app doesn't. Linking them makes them count as **In Meet** in this class's details, and that's all. In the next class they show as unidentified again.

If they drop out and come back in the same call, Meet sees a new caller. The app takes a new caller with the **same name and the same way of joining, in the same call**, to be the same person, so they don't need linking again. (Two phone callers whose part-hidden numbers look the same in one call would both be taken as that person. **Not them?** fixes it.)

The best fix for a student who keeps joining signed out is to ask the family to join through **Join class** while signed in to the Google account on the family (section 12, setup step 5).

### Who can link whom

| Who | Can link | Can't |
|---|---|---|
| Staff | Anyone in the call, to the batch's teacher or any student enrolled in the batch now. Can move an account linked to someone in another batch. | Link to someone not in the batch. |
| The batch's teacher | Anyone in their own class's call, to themselves or a student enrolled in the batch now. Can correct a link between people in their batch. | Another teacher's batch, a closed batch, a person outside the batch, or an account already linked to someone **outside** their batch ("…already linked to someone outside your batch. Please ask the office."). |
| Everyone else (students, families, teachers who have left) | Nothing. | |

For phone and signed-out callers, links can only be made on the day of the class ("Callers can only be linked on the day of the class."), and a caller linked in one batch's call can't be linked in another's.

### How it is kept safe

1. **The database decides.** Logins can't write the link tables directly. **This is…** and **Not them?** call four database functions (`link_google_account`, `unlink_google_accounts`, `link_call_guest`, `unlink_call_guests`) that check who is asking and refuse anything in the table above, with a plain message shown on the page.
2. **The app checks with Google Meet first.** Before linking, it checks that the Google account or caller is really in that batch's Meet call today, so a made-up account number can't be linked. The caller's name and way of joining are taken from Meet, not from the page.
3. **Emails stay hidden from teachers.** A saved link can hold the Google account's email (usually a parent's, from the Classroom class list). Teachers can read their own class's links, but not that email.
4. **History.** Every link and unlink is written to `google_link_events`: when, which account or caller, who it was linked to and who it was linked to before, and which staff member or teacher did it. Only staff can read it (in Supabase › Table Editor for now).

### Setting it up (Staging)

Supabase **Staging** › **SQL Editor**: paste `supabase/migrations/20261118000001_meet_linking.sql` and press **Run**. It needs `20261114000001_meet_rooms.sql` and `20261117000001_class_notes_for_students.sql` first. It is safe to run twice. Until it has run, **This is…** and **Not them?** say "Could not save who this is" (for staff too), because the app now uses the new functions.

### Scenarios

| Situation | What happens |
|---|---|
| A student joins signed in with an account the app doesn't know | Unidentified guest. Staff or the teacher picks **This is…** → the student → **Save**. Recognised in every class from then on. |
| A student dials in by phone | Unidentified guest "· joined by phone". This is… → **Save for this class**. They show as In Meet "by phone, linked for this class only". |
| A student joins without signing in to Google | Same as phone, "· not signed in to Google". |
| The phone or signed-out caller drops and rejoins | Recognised again in the same call (same name, same way of joining). |
| The same student joins by phone next week | Unidentified again: link again. |
| A wrong link | **Not them?** beside the person. For a phone or signed-out link it says **Not them? (caller)** when they also have a Google account in the call. |
| The teacher tries to link an account already linked to a student in another batch | Refused: "…already linked to someone outside your batch. Please ask the office." Staff can move it. |
| The teacher's page shows "linked to someone outside this batch" | A parent account shared by children in different batches, or a wrong link. The teacher asks the office. |
| Someone links a guest who has just left the call | Still allowed: Meet keeps everyone who was in today's call. |
| Linking after Meet stops answering, or after the call has gone | "That person isn't in this batch's Meet call today…". |
| Two people link the same guest at the same moment | The second one wins; both are in the history. |
| A staff member in the call | Still an unidentified guest: only the teacher and students can be linked. |

### Testing on Staging

1. Run the script (above). Use a test batch with a class time now and a Meet room, a test teacher login and two test students.
2. Join the call with a Google account the app doesn't know. As the **teacher**, Class Schedule › **Who is in the call** › This is… → a student → Save. Expect "Saved. This Google account is recognised in every class from now on." and the student as In Meet.
3. Join from a private browser window **without signing in**, typing a name. As the teacher, This is… → the other student → **Save for this class**. Expect them In Meet with "not signed in to Google, linked for this class only". Leave and rejoin with the same name: still them.
4. If you can, dial in by phone (the dial-in number is in the Meet room's details) and link the same way.
5. Press **Not them?** for each: they go back to Unidentified guests.
6. As staff, link an account to a student in **another** batch, then join that batch's class with it. As the teacher: "linked to someone outside this batch" with no This is…. As staff: the student's name, and This is… can move it.
7. In Supabase › Table Editor › `google_link_events`: each step is listed.
8. Automated tests: `bash "Automation Testing/run-database-tests.sh" meet-linking` (49 checks).

---

## 15. Checked in from Google Meet, and the teacher's join (19 Nov 2026)

Built 19 Nov 2026 from the Meet attendance audit (guide 25, Part B, with the choices made that day). **Staging only** until go-live. SQL script: `supabase/migrations/20261119000002_meet_check_in.sql` (run it after `20261119000001_lesson_tracker.sql`). No new Google permission: it uses the Meet permission from section 12.

### What changed

1. **A student is checked in by joining the class's Google Meet call**, not by pressing Join class. Their **first join** decides: up to 10 minutes after the start is Present, later is Late. It shows as **Checked in (Meet)** until staff or the teacher save the attendance, as before.
2. **Join class still checks them in straight away**, as **Checked in (button)**, so the student sees it during class.
3. **When Meet saw the class's call**, a press with no join in the call is **taken back once the class is over**: the student goes back to **Has not checked in**, and the press time stays on the attendance so staff can see they pressed. It is **not** taken back while someone in the call is unidentified (that may be the student, for example on a phone), and the class is listed in **Needs attention**.
4. **When Meet can't see the class**, the press counts, as before: the batch has no Meet room made by the app, nobody started the room, or Google couldn't be reached.
5. **A mark saved by staff or the teacher is never changed.** Meet only adds its join time beside it.
6. **The teacher's join is recorded**: first join, last leave, minutes in the call and how many times they dropped out. **On time** up to 5 minutes after the start (joining at exactly 5:00 is still on time), **Late** after that, **Not seen in Meet** if Meet never saw them. Staff can correct it (On time, Late or Absent) with a reason, and what Meet said is kept beside it. The teacher's record is kept **for record keeping** (a log of each class: who taught, when they joined, how long the call ran), not to assess teachers. Google's Meet API guide says Meet data isn't meant for performance tracking or user evaluation, so it isn't used for that (decided 19 Nov 2026).
7. **Every call during the class counts.** A call ends when everyone leaves and the next person starts a new one; all of them in the class's check-in time (15 minutes before the start to 60 after; an extra class to its end) are read together, so a restarted call is still the same class. This also fixed the Class Schedule, which only read the latest call (audit A5).
8. **Google is never waited on for long.** Every Google Meet and Classroom request gives up after 8 seconds, and several requests at once share one Google sign-in (audit A3). Since the review of 19 Nov, one class's questions to Google Meet also give up together after **10 seconds**, and a Classroom class list after 8, and the **Class Schedule** shows today's classes and the week straight away while the **Live now** cards wait for Meet ("Asking Google Meet who is in the call…").
9. **Brothers and sisters on one Google account** (19 Nov, after the review). One Google account can belong to only one person in the app, so a parent's account the children share can't tell them apart:
   - The app never links a parent's email by itself when that family has **more than one child** still with us (the Class Schedule says why). Staff or the teacher can still choose with **This is…**.
   - If an account linked to one child is in the call of a class where their brother or sister is expected (in another batch, or in the same one), it counts as **unidentified**: nobody's Join class press is taken back, and the class shows in **Needs attention** to check by hand.
   - Best: each child joins with their own Google account.

### When the app asks Google Meet (no timer)

Nothing runs on a timer. A class is checked when:

| When | Which classes |
|---|---|
| Someone opens a day's **Attendance** on the batch page, or an **extra class** page | That class, before the page shows (at most every 2 minutes). |
| Someone has the **Class Schedule** or a **dashboard** open | The classes on now, after the page is sent. |
| **Every night** (Vercel Cron, about 11:30 PM UK time in winter, 12:30 AM in summer) | Every finished class from the last 7 days that isn't final yet, one at a time. If Google can't be asked, it waits and tries again (up to 3 more times, waiting about 1, 2 and 4 seconds); a class still failing is tried the next night. |
| Someone presses **Refresh from Meet**, or **This is…** / **Not them?** | That class, asking Google afresh. |

Simplified 24 Nov 2026 (audit Help/32, R13): the student login no longer checks classes, and the "catch-up" after dashboards, the Attendance page and the student login is gone. Finished classes nobody looked at are checked by the nightly run. The server no longer keeps its own memory of which classes it checked; the saved check (final, checked time) decides.

A class is **final** once its check-in time has ended and every call in it has ended (or on the next day). Google isn't asked about it again, except with Refresh from Meet. Classes more than 30 days old are never asked about (Google keeps call details for about 30 days). A class that nobody's visit reaches within 7 days stays as it was (presses count) and shows in **Needs attention** until its attendance is saved.

### On the screens

- **Batch page › Attendance** (for a day): a **Google Meet** line (when it was checked, and what it found), a **Teacher** line ("Joined at 4:03 PM (3 min after the start) · On time · 55 min in the call · dropped out once"), **Refresh from Meet** (staff and the batch's teacher) and **Correct the teacher's attendance** (staff). Each student says how they were checked in, for example:
  - "Checked in (Meet) · in the Meet call from 3:58 PM · not confirmed"
  - "Checked in (button) · pressed Join class at 4:01 PM · not seen in the Meet call yet · not confirmed"
  - "Has not checked in · pressed Join class at 4:01 PM, but Google Meet didn't see them in the call"
- **Extra class page**: the same box above its attendance, and an **In Meet / Join class** column.
- **Attendance page**: a new **Teachers** tab (each class's teacher, with totals and minutes in calls), **Needs attention › Classes Google Meet didn't confirm** (not checked yet, Google couldn't be asked, someone unidentified, or not checked after the end; a class drops off once its attendance is saved), and **All Attendance** shows Checked in (Meet) or (button).
- **Teachers** see only their own records on the Teachers tab, can press Refresh from Meet in their own classes, and can't correct their own record ("Ask the office if one of yours is wrong").

### Setting it up (Staging)

1. Supabase **Staging** › **SQL Editor**: paste `supabase/migrations/20261119000002_meet_check_in.sql` and press **Run**. It is safe to run twice, and over the short-lived "joined only" version of the same day (it puts the teacher's times back; press Refresh from Meet on a class to fill its minutes and drop-outs again). Until it has run, the pages work as before (no Meet line, nothing is saved, Google isn't asked for it).
2. Nothing new in Google Cloud. In **Vercel** › the project › **Settings** › **Environment Variables**, add **`CRON_SECRET`**: any long random text (for example from a password generator), for Production (and Preview if you like). Vercel sends it with the nightly check, and the app refuses the check without it. `web/vercel.json` sets the time; nothing to change in Vercel's Cron Jobs page. The free Hobby plan allows this (one run a day).
   - Vercel runs cron jobs **only on the Production deployment**, so on Staging nothing runs by itself. To try it on Staging, open a terminal and run `curl -H "Authorization: Bearer <your CRON_SECRET>" https://<your staging address>/api/cron/meet-check`: it answers with how many classes it checked.
3. Commit and push to `staging`.

### Scenarios

| Situation | What happens |
|---|---|
| A student joins the call 3 minutes early and never presses Join class | Checked in (Meet), Present. |
| A student's first join is 4:12 PM for a 4:00 PM class | Checked in late (Meet). |
| A student joins at 4:05, drops out, rejoins at 4:20 | Present: the first join counts. |
| A student presses Join class but never joins, and everyone in the call is known | Checked in (button) during class; after it: Has not checked in, press time shown. |
| A student presses and joins by phone, and nobody links the caller | Unidentified guest, so the press is kept and the class shows in Needs attention. Link them with This is… on the day (section 14), or set the mark by hand. |
| Two sisters use their mum's Google account | The app doesn't link it by itself. If staff link it to one of them, in the other's class it counts as unidentified, so the press is kept and the class is in Needs attention. |
| Nobody starts the Meet room (class held elsewhere) | The Google Meet line says so; presses count. |
| Google can't be reached | Presses count; the class is checked again later (the nightly check, for 7 days) and Needs attention says why. |
| Staff saved Absent, then the student joins the call | Stays Absent; "in the Meet call from …" is shown beside it. |
| A wrong link, then **Not them?** | The class is worked out again at once: the wrong student goes back to their own press, or to Has not checked in. |
| The teacher joins at 4:05:00 / 4:05:01 | On time / Late. |
| The teacher joins with a Google account the app doesn't know | Not seen in Meet (or link the account with This is…). Staff correct it with a reason. |
| The teacher's connection drops twice | "dropped out twice", and only the time in the call counts in the minutes. |
| The class runs over and the call is still going after the check-in time | Not final until the call ends; checked again by the nightly check. |
| An extra class | The same, on the extra class page. Phone and signed-out callers can't be linked there (no This is…), so they stay unidentified and presses are kept. |

### Limits

- **Google Classroom and Meet accounts** (audit A2): the app assumes a student's Classroom account number is the same as in Meet. Still to be checked on Staging (Testing, step 2).
- **The Google connection** (audit A4): if the Google Cloud app is still "Testing", Google ends the connection every 7 days. Set it to "In production" (or Internal).
- The nightly check looks back 7 days. A class still not final after that keeps its Join class presses and stays in Needs attention until its attendance is saved.
- Each server copy remembers what it checked recently, and the database also stops more than one save per class every 2 minutes, so Google isn't asked too often even with many people looking.

### Testing on Staging

1. Run the script (above). Use a test batch with a class time now, a Meet room made by the app, the test teacher login and two test students whose Google accounts are linked (section 12).
2. **Student A** joins the Meet call without pressing Join class (open the room's link directly). **Student B** presses Join class and closes the Meet tab at once. On the batch page › Attendance: A shows **Checked in (Meet)**, B **Checked in (button) · not seen in the Meet call yet**. If A shows as an unidentified guest instead, the Classroom and Meet account numbers differ (audit A2): tell Claude.
3. The teacher joins 6 minutes after the start: the Teacher line says **Late**. As staff, **Correct the teacher's attendance** → On time, with a reason: it shows "corrected by staff (Meet said Late)".
4. After the class (everyone left, 60 minutes after the start), press **Refresh from Meet**: B goes back to **Has not checked in** with "pressed Join class at …". The Teacher line has minutes and drop-outs.
5. **Attendance** page › **Teachers**: the class is listed. **Needs attention**: a class where someone joined signed out and wasn't linked is listed under **Classes Google Meet didn't confirm**.
6. Save the attendance: the class leaves Needs attention, and Refresh from Meet no longer changes the saved marks.
7. **Nightly check:** on Staging run the curl command from Setting it up, step 2: it answers `{"ok":true,"checked":…}`. Without the secret it answers Not allowed.
8. Automated tests: `bash "Automation Testing/run-database-tests.sh" meet-check-in` (72 checks), and `npm test` in `web` (`src/lib/liveClass.test.ts` and `src/lib/withinTime.test.ts`: brothers and sisters on one account, the time limit and backoff, UK times, matching across calls, what is saved, when a class is final, the teacher's minutes).

