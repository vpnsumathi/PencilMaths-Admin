# PencilMaths-Admin — Help: Messages

> Private messages between the office and each student, built on 20 November 2026. The office writes to one student, a batch, a year group or everyone; each student sees the message under **Messages** in their login and can reply. Every student has **one private conversation with the office**, so a reply to a group message is seen only by the office, never by the rest of the group.

| | |
|---|---|
| **Last updated** | 20 November 2026 |
| **Where** | Staff: side menu › **Messages** (`/messages`), and the **Messages** card on each student page. Students and families: **Messages** in the student menu (`/me/messages`) |
| **Who** | Admins and office staff. Not teachers (decided 20 Nov). Students, and family logins on behalf of the chosen child |
| **Database** | `supabase/migrations/20261122000001_messages.sql`: 3 new tables and 9 functions. Run on **Staging** first, after `20261121000001_dashboard_summary.sql`. Safe to run twice |
| **Design** | [Messages design](https://claude.ai/artifact/39sGnJGCX3EsyR7onTrFWd) (20 Nov 2026, with the Decisions table) |
| **Tests** | `Automation Testing/database/78-messages.test.sql` (71 checks), `web/src/lib/messages.test.ts` (4 unit tests, run by `npm test`) |

## Contents

1. [Decisions](#1-decisions)
2. [What the office sees](#2-what-the-office-sees)
3. [What students and families see](#3-what-students-and-families-see)
4. [Unread and New](#4-unread-and-new)
5. [Database](#5-database)
6. [Security](#6-security)
7. [Code](#7-code)
8. [Testing on Staging](#8-testing-on-staging)
9. [Later (version 2)](#9-later-version-2)

---

## 1. Decisions

| Question | Answer (20 Nov 2026) |
|---|---|
| Can teachers send or read messages? | **Not now.** Office only. Teachers see nothing new |
| Can a family login read and reply? | **Yes.** A reply from a family login is marked **family login** for the office |
| Email alerts? | **No.** Students see a badge in their menu and a **New messages** tile on their home page |
| Replies to group messages? | **Yes, privately.** The reply goes into that student's own conversation |
| Files and photos? | **Later** (version 2) |

Other choices made while building:

- **No live push.** An open Messages page checks for new messages every 30 seconds while it is on screen (and not while you are typing). No Supabase Realtime, no scheduled jobs (Vercel Hobby allows a cron only once a day).
- **Messages are never edited.** Staff can **Remove** a message they sent themselves; the student then sees "Message removed". Students can't remove theirs.
- **Left students** are never included in group sends. Their old conversation stays for the office to read, with a warning.
- **Unread is worked out from times** (when the last message came in and when it was last opened), not from stored counters, so it can never drift.
- A student can send at most **20 messages an hour** (checked one reply at a time per student, so two sends at the same moment can't both slip through).
- **Read means shown.** A conversation is marked read only when its newest messages are on screen, and only up to the newest message shown; a reply that arrives while the page is loading stays unread. Opening **Older messages** marks nothing read. The same goes for students.
- **The group label is made by the database** ("Batch B-012 · Maths", "Year 9", "All current students", "3 chosen students"), and a batch must still be open when the message is sent.
- Hardening checked on 20 Nov and not changed: the full-rights functions use `set search_path = public` like the other 150 functions in the app (the database checks in `90-database-checks` require a fixed search path); students can't run their own SQL, and every function checks who is asking.

## 2. What the office sees

### Messages page (`/messages`)

Three tabs:

| Tab | Shows |
|---|---|
| **Needs reply** (default) | Conversations where the student wrote last, newest first, with a count in the tab |
| **All** | Every conversation, newest first |
| **Sent to groups** | Each message sent to a batch, a year group, everyone or several chosen students: who it went to, when, by whom, how many students |

Each row shows the student, the start of the last message, when it came, a blue dot when it is unread, and **Opened by …** once someone in the office has read it. There is a search box for the student's name. **New message** is at the top. Each tab shows 50 at a time; **Older →** shows the next 50 and **Back to newest** returns, with a "Showing …" line so nothing is hidden.

The side menu shows a red number next to **Messages**: the conversations with an unread reply. It is **shared by the whole office**: once anyone opens a conversation it stops counting for everyone, and the row shows who opened it.

### New message (`/messages/new`)

Choose who it goes to:

- **Chosen students:** a searchable tick list of current students (students you tick stay chosen while you search for others).
- **A batch:** open batches with students, e.g. "B-012 · Maths · Year 9 · Ms Patel (8)".
- **A year group.**
- **All current students** (active and trial).

The line under the choice says **This goes to N students**, and the button says **Send to N students**. A message is 1 to 2,000 characters. Each student gets their own copy in their own conversation.

Sending to one student opens that conversation. Sending to a group opens the **Sent to groups** tab with a "sent" note.

### A conversation (`/messages/[student]`)

- The student's name, year and classes at the top, and a link to their student page.
- Messages in order, the office on the right and the student on the left. Office messages show who sent them. A message from a group send shows **Sent to B-012 · Maths** (or the year group, or All current students). A student's reply from a family login shows **family login**. Under the office's last message, **Seen** shows once the student has opened it.
- **Remove** on your own messages (with a confirm). Removed messages stay for the office with the tag **Removed: the student no longer sees this**.
- A reply box at the bottom (Ctrl+Enter sends). **Older messages** appears after 50.
- Warnings when the student has no login yet (they can't read it until they do) or has left.

### Student page card

Each student page (staff only) has a **Messages** card: the last 3 messages, a **New reply** badge when one is unread, and **Open conversation** (or **Message <name>** when there is none yet).

## 3. What students and families see

- **Messages** in the student menu (**Inbox** on a phone), with a red number while there are new messages.
- A **New messages** tile on the home page, only while there is something new.
- The Messages page shows the conversation with the office (the office on the left, their own messages on the right), a **New** line above the messages they haven't read, and a reply box. Office messages show the sender's first name and "PencilMaths" (e.g. "Priya, PencilMaths").
- Opening the page marks everything as read. A group message looks the same as a personal one: students never see who else it went to.
- **Family login:** a parent with more than one child picks the child first (the same switch as homework). Each child has their own conversation; messages for one child are never shown under another. Replies are sent as that child and marked **family login** for the office.

## 4. Unread and New

| | Unread when | Cleared when |
|---|---|---|
| **Office** (menu number, blue dot, New reply badge) | The student's last message is newer than the last time anyone in the office opened the conversation | Anyone in the office opens the latest messages of the conversation (up to the newest one shown) |
| **Student** (menu number, home tile, New line) | An office message is newer than the last time that student opened Messages | The student (or the family login for that child) opens Messages (up to the newest message shown) |

## 5. Database

`20261122000001_messages.sql`:

| Table | What it holds |
|---|---|
| `message_threads` | One row per student who has messages: last message time, who wrote last, a 120-character preview, the student's last message time, when the office and the student last read it, and who in the office read it. Kept up to date by a trigger |
| `messages` | Every message: the student's conversation, office or student side, the sender and their name, whether it came from a family login, the text (1 to 2,000 characters), the group send it belongs to, when, and when it was removed |
| `message_broadcasts` | Each group send: who it went to (the label), the text, how many students, who sent it and when |

| Function | Who | What it does |
|---|---|---|
| `send_messages(kind, students, batch, year, body)` | Staff | Sends to chosen students, an open batch, a year group or all; left students are skipped; the group label is made here. Returns how many got it |
| `message_audiences()` | Staff | The batches and year groups with their student counts, for New message |
| `mark_thread_read(student, through)` | Staff | Marks a conversation read by you, up to the newest message shown |
| `office_unread_count()` | Staff | The number in the side menu |
| `remove_message(id)` | Staff | Removes a message you sent |
| `my_messages(before)` | Student / family | The current student's latest 50 messages (or the 50 before a time) |
| `my_unread_messages()` | Student / family | The number in the student menu |
| `send_my_message(body)` | Student / family | Sends a reply as the current student (20 an hour, one at a time) |
| `mark_my_messages_read(through)` | Student / family | Marks the current student's messages read, up to the newest message shown |

Indexes: a conversation's messages by time, messages of a group send, conversations by latest message (and only those where the student wrote last, for Needs reply), and group sends by time.

## 6. Security

- **Nobody can write to the tables directly.** Every send, read mark and removal goes through the functions above, which check who is asking.
- **Staff** (admin and office) can read all three tables. **Teachers** have no rules on them, so they see nothing.
- **Students and families** have no table access at all. The `my_…` functions only ever use the student the login is currently on (`current_student_id()`), so a family login sees one child at a time and nobody can read another student's messages by changing a link.
- The sender's name and side are set by the database from the login, not by the page, so a message can't pretend to come from someone else.
- The conversation line in the inbox only ever moves forward in time, even when two sends finish in the other order.
- Someone not signed in can call none of the functions.

## 7. Code

| File | What it does |
|---|---|
| `web/src/lib/messages.ts` | Shared helpers: the 2,000 limit, database-not-ready check, links in messages, UK times ("Today 9:05 AM", "Yesterday", "Mon 16 Nov, 5:40 PM"), "N students", office unread |
| `web/src/components/MessageList.tsx` (+ `.module.css`) | The message bubbles, used by staff and students |
| `web/src/components/ReplyBox.tsx` | The reply box with a character count and Ctrl+Enter |
| `web/src/components/AutoRefresh.tsx` | Refreshes the page every 30 seconds while it is on screen and you aren't typing |
| `web/src/components/ScrollToEnd.tsx` | Scrolls to the newest message |
| `web/src/app/(portal)/messages/` | `page.tsx` (inbox), `[id]/page.tsx` (conversation), `new/page.tsx` + `NewMessageForm.tsx`, `actions.ts`, `messages.module.css` |
| `web/src/app/(portal)/students/MessagesCard.tsx` | The card on the student page |
| `web/src/app/(student)/me/messages/` | The student's Messages page, `actions.ts`, `messages.module.css` |
| `web/src/app/(student)/me/myMessages.ts` | The student's unread number |
| Changed | `components/AppShell.tsx` (+ `.module.css`, menu item and number), `components/icons.tsx` (`MessageIcon`), `(portal)/layout.tsx`, `(portal)/students/[id]/page.tsx`, `(student)/layout.tsx`, `(student)/StudentNav.tsx` (+ `nav.module.css`), `(student)/me/page.tsx` |

Until the database script has run, the Messages pages say the database is not ready for Messages yet (run the script first) and the menu numbers stay hidden; nothing else breaks.

## 8. Testing on Staging

1. In the **Staging** Supabase project, open the SQL editor, paste `supabase/migrations/20261122000001_messages.sql` and run it. (Not Production: that is done just before the merge into `main`, after `20261121000001_dashboard_summary.sql`.)
2. Sign in as an admin. **Messages › New message › Chosen students**, pick a test student, write "Hello" and send. The conversation opens with your message on the right.
3. Send to **A batch** with 2 or more test students. **Sent to groups** lists it with the right count.
4. Sign in as that student (another browser or a private window). **Messages** shows a red number and the home page a **New messages** tile. Open Messages: both messages are there with a **New** line, and the number goes.
5. Reply to the batch message. Back as the admin, **Messages** shows a red **1**, the conversation is in **Needs reply**, and the reply is in that student's conversation only. Open another student from the batch: the reply isn't there.
6. Open the conversation: the number clears, and a second admin sees **Opened by** you. Under your last message the student's opening shows **Seen**.
7. **Remove** one of your messages: the student sees "Message removed".
8. With a family login that has two children, check each child's Messages shows only their own, and a reply shows **family login** for the office.
9. Sign in as a teacher: there is no Messages item.
10. Run the tests: `PGHOST=localhost PGUSER=postgres bash "Automation Testing/run-database-tests.sh" 78` and `cd web` then `npm test`.

## 9. Later (version 2)

- Files and photos in messages (decided 20 Nov: yes, later).
- Teachers messaging their own batches, if wanted.
- A WhatsApp or email nudge, if the badge isn't enough.
