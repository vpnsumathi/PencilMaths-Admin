# 22. Class notes and documents

Built 11 Nov 2026; notes for one student or chosen students added 17 Nov 2026 (section 9). **Staging only** until go-live.

Staff and a batch's teacher can add **class notes and documents** to a batch: a short note, a document (PDF, Word, PowerPoint, Excel or a photo) or a link, optionally tied to one **lesson plan topic**. The students of that batch (and the family login) see them in their login under a new **Class Notes/Documents** tab. A note can also be for **chosen students** only, or (staff only) a **personal note** for one student that isn't for any class (section 9).

---

## 1. Setting it up (once, on Staging)

1. In the Supabase **Staging** project, open **SQL Editor**, paste `supabase/migrations/20261111000002_class_notes.sql` and press **Run**. It needs `20261106000001_faster_database.sql` (and everything before it) to have run first. It is safe to run twice.
2. Nothing new in `.env.local` or Vercel. Google Drive is already connected (guide 05), and the files use the same Drive permission as homework.
3. Commit and push the code to the `staging` branch. Vercel redeploys Staging on its own.

Until the script has run, the batch page's **Class notes and documents** card says "The database is not ready for this yet", and students see "No class notes yet". Everything else works as before.

## 2. Adding a note (staff and the batch's teacher)

1. **Batches** › the batch › **Class notes** in the section bar under the title. This opens the **Class notes and documents** section (it starts closed).
2. Press **＋ Add a note** (the form is already open while a batch has no notes), then fill in:
   * **Title** (needed), for example "Fractions: key facts".
   * **Lesson plan topic** (optional). Classes on the Lesson library list its lessons, grouped by term and module (for example "Term 1 · Number › Y5-T1L1 Place value"). Other classes list the batch's curriculum topics. Leave it on **Whole class** for a note that isn't about one topic.
   * **Notes** (optional): any text, up to 5,000 characters. Line breaks are kept.
   * **Document** (optional): PDF, Word, PowerPoint, Excel or a photo, up to **50 MB**.
   * **Or a link** (optional): for example a Google Drive or YouTube link. A note has a document **or** a link, not both; add the other as a second note.
3. Press **Add note**. The button shows "Uploading…" then "Saving…", and a green message says when it is done.

A note needs a title and at least one of: some text, a document or a link.

Each note on the card shows its topic, when it was added and by whom, its text, and its document or link. **Remove** takes it away from students straight away. An uploaded document stays in Google Drive.

Notes can't be edited: remove the note and add it again.

### What a teacher can do

A teacher sees and adds notes only on **their own open batches**, the same as homework (guide 15). They can remove notes on those batches, including ones the office added. Documents open through the app (`/class-notes/…`), because teachers have no access to the Pencil Maths Google Drive.

## 3. What students and families see

* A new tab in the top menu: **Class Notes/Documents** (just **Notes** on phones, so the four tabs fit on one row).
* The notes of every class the student is in now, newest first. Each shows the subject and topic, the title, the date, the text, and a button to open the document or link.
* With more than one class, tabs at the top pick one subject (**All**, **Maths**, **Science**…).
* Documents open in the browser (PDFs and photos) or download (Word, PowerPoint, Excel). They open through the app, so families never need a Google account and never see the Drive folder.
* A family login sees the notes of the child chosen in the switcher.
* A student who leaves a batch no longer sees its notes.

## 4. Where the files go

Uploaded documents go to Google Drive: **PencilMaths › Class notes › &lt;batch code&gt;** (for example `PencilMaths/Class notes/TB-1`). The folder is made the first time a document is added to that batch.

The browser sends the file straight to Google Drive, the same way a marked sheet is saved (guide 09), so big files don't hit the server's 4.5 MB limit. If the browser can't reach Drive, the app sends the file itself instead, but then only up to 4 MB. After the upload the app checks the file really is in that batch's folder before it saves the note. If the save fails, the file just uploaded is moved to the Drive bin so nothing is left over.

## 5. The database

Script: `supabase/migrations/20261111000002_class_notes.sql`.

| Part | What it does |
|---|---|
| `class_notes` table | One row per note: batch, title, text, the topic (`topic_id` for curriculum topics, `lesson_id` for Lesson library lessons, at most one), the file or link (`provider`, `external_id`, `url`, `file_name`), who added it and when |
| Checks | A title is needed; a note needs text, a file or a link; a link must start with `http://` or `https://`; a topic must be one of this batch's topics, and a lesson must be in the batch's subject and year |
| `class_note_check` trigger | Fills in who added the note from the login (never from the form) and stops anyone changing who added it, when, or which batch it is in |
| Access rules | Staff: everything. A teacher: read, add and remove on their own open batches (`my_batch_ids()`, guide 18). Students and families can't read the table at all |
| `my_class_notes()` | The signed-in student's notes (all their current batches). It never gives out Drive ids or links |
| `my_class_note_file(note)` | One note's file or link, only for a student in that batch now. Used by `/me/notes/<id>` |

Deleting a batch deletes its notes. Deleting a Lesson library lesson or a curriculum topic keeps its notes, without the topic.

## 6. Files

| File | What it is |
|---|---|
| `supabase/migrations/20261111000002_class_notes.sql` | The database script above |
| `web/src/lib/classNotes.ts` | Accepted file types, the 50 MB limit, the Drive folder, reading the topic choice |
| `web/src/app/(portal)/batches/notesActions.ts` | Server actions: start the upload, the 4 MB fallback, save the note, remove a note |
| `web/src/app/(portal)/batches/ClassNoteForm.tsx` | The Add note form (runs in the browser: uploads the file to Drive, then saves) |
| `web/src/app/(portal)/batches/ClassNotesSection.tsx` and `classNotes.module.css` | The Class notes and documents card on the batch page |
| `web/src/app/(portal)/class-notes/[id]/route.ts` | Opens a note's document for staff and teachers |
| `web/src/app/(portal)/batches/[id]/page.tsx` | The batch page: the **Class notes** section (see the 11 Nov 2026 change log entry on collapsible sections) |
| `web/src/app/(student)/me/notes/page.tsx` and `notes.module.css` | The students' Class Notes/Documents page |
| `web/src/app/(student)/me/notes/[id]/route.ts` | Opens a note's document or link for students |
| `web/src/app/(student)/StudentNav.tsx` and `nav.module.css` | The new tab in the student menu |
| `Automation Testing/database/67-class-notes.test.sql` | 45 automated checks (section 8) |
| `supabase/migrations/20261117000001_class_notes_for_students.sql` | Notes for one student or chosen students (section 9) |
| `web/src/app/(portal)/students/StudentNotesCard.tsx` | The **Notes and documents for &lt;name&gt;** card on the student page |
| `Automation Testing/database/67-class-notes-students.test.sql` | 45 automated checks for section 9 |

## 7. Testing on Staging

1. Run the database script (section 1).
2. As an admin, open a batch that has students and add: a note with only text; a note with a PDF tied to a topic; a note with a PowerPoint over 4 MB; a note with a link.
3. Check the PowerPoint is in Google Drive under **PencilMaths › Class notes › &lt;batch code&gt;**.
4. Sign in as a student of that batch: the **Class Notes/Documents** tab lists all four, newest first. Open the PDF, the PowerPoint and the link.
5. Sign in as a student of another batch: none of them show. Paste the address of one of the documents (`/me/notes/<id>`) into the browser: it says "Not found".
6. Sign in as the batch's teacher: the card is on their batch page, and they can add and remove a note. On another teacher's batch they can't open the page at all.
7. Remove a note as staff: it disappears from the student's tab.
8. Try to add a note with only a title: "Add some text, a file or a link."

## 8. Automated checks

`Automation Testing/database/67-class-notes.test.sql` has 45 checks: who can see, add and remove notes (staff, staff who have left, each teacher, a teacher who has left, families, students, not signed in), the topic and file checks, who added it can't be faked, the student list and file opening, a student who leaves the batch, and what happens when a lesson or batch is deleted. With them, the whole suite has 511 checks, all passing.

The teacher rules on this table are named `notes_teacher_read`, `notes_teacher_add` and `notes_teacher_remove`, and `67-class-notes` checks there are exactly these three. They are named this way so the count of the original teacher rules in `90-database-checks` (guide 15 plus the question bank) stays the same on both the `staging` and `ai/question-bank` branches.

## 9. Notes for one student or chosen students (17 Nov 2026)

Until 17 Nov every note went to every student in the batch. Now each note says **who can see it**.

### Setting it up (once, on Staging)

In the Supabase **Staging** project, **SQL Editor**, paste `supabase/migrations/20261117000001_class_notes_for_students.sql` and press **Run**. It needs `20261111000002_class_notes.sql` first. It is safe to run twice. Every note added before it stays a **Whole batch** note, exactly as before. Until it has run, the class notes cards say "The database is not ready for this yet".

### From the batch page

The **Add a note** form starts with **Who can see it?**:

* **Whole batch**: every student in the batch now, as before.
* **Chosen students**: a tick list of the batch's current students, with **Select all**. Only the ticked students (and their family login) see the note.

Each note in the list shows **Whole batch** or **For: Sam One, Kim One**.

### From the student page

A new card, **Notes and documents for &lt;first name&gt;**, lists every note that student can see now (whole batch notes, notes for chosen students and personal notes), newest first, each marked **Whole batch · TB-1**, **Chosen students · TB-1** or **Personal**. **＋ Add a note for &lt;first name&gt;** adds one for that student only:

* **Class**: one of the student's current classes, or (staff only) **Not for a class (personal note)**, for example a progress report or a holiday pack.
* Title, notes, document or link, as on the batch page. There is no topic picker here (use the batch page for that).

**Remove** works here too.

### Who can do what

| Who | Whole batch notes | Notes for chosen students | Personal notes (no class) |
|---|---|---|---|
| Staff | Everything | Everything | Everything |
| A teacher | Their own open batches, as before | Add and remove, for students in their own open batch | Can't see or add them (office only) |
| Student / family | See | See only if chosen | See only if chosen |

A teacher's student page shows the card too, with only their own classes in the **Class** box.

### What students and families see

The same **Class Notes/Documents** tab. A note given to them personally shows **Just for you**. A personal note sits under a **Personal** tab next to **All**, **Maths**… Other students in the batch never see these notes and can't open their documents even with the address.

* A chosen student who leaves the batch stops seeing that batch's notes (like whole batch notes).
* A personal note stays while the student's login works. A student marked **Left** can't use their login, so they see nothing.

### Where the files go

| The note is for | Google Drive folder |
|---|---|
| The whole batch, or several chosen students | **PencilMaths › Class notes › &lt;batch code&gt;** (one copy; the app decides who can open it) |
| One student (from the student page, or one student ticked on the batch page) | The student's own folder: **PencilMaths › Students › &lt;code name&gt; › Class notes** |

If the student has no Drive folder yet, it is made first (the same as homework).

### Changing who a note is for

Who a note is for can't be changed once it is saved (the database refuses it). Remove the note and add it again.

### The database

Script: `supabase/migrations/20261117000001_class_notes_for_students.sql`.

| Part | What it does |
|---|---|
| `class_notes.audience` | `batch` (whole batch, the default for every existing note) or `students` (only the chosen ones). It never changes after saving |
| `class_notes.batch_id` | Now optional, only for a personal note (`audience = students`); a whole batch note still needs a batch. A personal note can't have a topic |
| `class_note_students` table | One row per note and student it is for. A student can only be chosen if they are in the note's batch now. Deleting the note or the student removes the row |
| Access rules | Staff: everything. A teacher: read, and add for their own students, on notes of their own open batches (`notes_teacher_students_read`, `notes_teacher_students_add`). Nobody changes the list afterwards |
| `add_class_note(...)` | Saves a note and its students together, or nothing (used by the app) |
| `my_class_note_ids()`, `my_class_notes()`, `my_class_note_file()` | What the signed-in student may see: whole batch notes of their batches, notes they were chosen for in a batch they are still in, and their personal notes. `my_class_notes()` now also says `for_you` |
| `student_class_notes(student)` | The list on the student page, with the signed-in person's own access rules (a teacher gets only their own batches' notes) |

### Automated checks

`Automation Testing/database/67-class-notes-students.test.sql` has 45 checks: old notes stay whole batch notes; a note for chosen students shows only to them (another student in the same batch can't see it or open its file); a student who isn't in the batch can't be chosen, and then nothing is saved; personal notes; who a note is for can't be changed; a chosen student who leaves the batch; the student page list; teachers (own batch only, no personal notes, can't take a student off a note); removing a note or a student; not signed in. The whole suite has 710 checks without the AI folder, all passing.

### Testing on Staging

1. Run the script above.
2. On batch TB-1 (or any batch with two or more students), add a note for **Chosen students** with one student ticked and a PDF. Check the PDF is in that student's Drive folder under **Class notes**.
3. Add a note for two ticked students. Check the list says **For: …** with both names.
4. On a student's page, add a **personal note** with a link.
5. Sign in as a chosen student: the notes show **Just for you**, and the personal one is under **Personal**. Sign in as a student of the same batch who wasn't chosen: they don't see them.
6. Sign in as the batch's teacher: they can add a note for one of their students from the batch page or the student page, and they don't see the personal note.

## 10. Going live

Run `20261111000002_class_notes.sql` on Production at go-live, after `20261106000001_faster_database.sql`, with the other waiting scripts in date order. (Production was rebuilt from the `Prod Sql/` scripts on 12 Nov, which already include it.)

Run `20261117000001_class_notes_for_students.sql` on Production at go-live, after `20261115000001_extra_classes.sql`.
