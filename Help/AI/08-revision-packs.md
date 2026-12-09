# AI-08 · Make revision pack

AI plan Part 3 step 2 (built 8 Dec 2026, branch `ai/question-bank`). Follows [AI-07 Possible areas to practise](07-practice-areas.md).

**No AI is used here.** A revision pack's questions are **picked** from the approved question bank, never written by a
computer, so every question in a pack was checked by a person on the Worksheet review page.

## 1. What it does

On the student page, the **Possible areas to practise** card now has a tick box on each lesson and a
**Make revision pack** button:

1. Tick the areas (lessons). Areas to practise that have questions in the bank start ticked. A lesson with no
   approved questions can't be ticked.
2. Choose **Questions per area** (3, 5, 8 or 10) and press **Make revision pack**.
3. The **Make revision pack** page shows the questions picked for each area, with source, marks, difficulty, skill
   and answer. Untick any you don't want, for example a question that needs a picture. Change the title if you like.
   Nothing is saved yet.
4. Press **Make the PDF**. The pack is saved, the PDF is made (questions grouped by area, then an **Answers** page)
   and put in the student's Drive folder, in a **Revision packs** folder (made the first time).
5. The pack's page has **Download PDF** and **Open in Drive**. If Drive failed, the pack is still saved: use
   Download PDF, or **Save to Drive** to try again.

The card lists the last 5 **Revision packs made** for the student.

## 2. How questions are picked (`choose_revision_questions`)

For each ticked area, in order:

1. **Skills:** the main skills of the approved questions on that lesson's own worksheets.
2. **Matching questions:** approved questions (for the worksheet's current PDF) in the same subject and year whose
   main skill or "Also tests" skills include one of those skills. They can come from any lesson.
3. **Unseen only:** leaves out every question printed on a worksheet sent to the student as homework (any status, even
   not submitted; that worksheet's Extra practice (AI) questions were never printed, so they can be used, see AI-09), every question in an earlier revision pack for them, and anything already picked for an earlier area.
   Also left out: any question someone has reported as a problem and that is not yet checked, or that a reviewer
   chose to keep out of packs (guide AI-11).
4. **Easiest first:** difficulty (1 Recall, 2 Apply, 3 Reason; none counts as 2), then fewer marks, then questions on
   the area's main skill before "also tests" ones, then Lesson library order.
5. Takes the number asked for. The page says when there were fewer, or none.

## 3. The PDF

- Title, student's first name, subject, year and date at the top. Each area is a heading; questions are numbered
  1, 2, 3… through the pack, with marks on the right, an answer line (4 lines for "show working"), multiple-choice
  options as A), B), C) when the question doesn't already show them, and a small "From TY5-A003 Q2" note.
- The **Answers** page lists each answer (with units and other accepted forms) and the mark scheme for working questions.
- Text only. The PDF's built-in font can't print a few maths signs, so they are written out (≤ becomes <=, √ becomes
  "square root of", π becomes "pi", □ becomes ___); anything else it can't print becomes "?".
- Made by `web/src/lib/revisionPack/pdf.ts` (pdf-lib, already in the app). Download PDF makes it again from the copy
  of the questions kept with the pack.

## 4. What is saved

| Table | What |
|---|---|
| `revision_packs` | One row per pack: student, subject, year, title, areas ticked, Drive file, who made it and when. |
| `revision_pack_questions` | A **copy** of each question as printed (text, answer, marks, source), its area and position. A pack can always be printed again, even after the worksheet is re-read or deleted. |

Both are read-only to the app: all writes go through `save_revision_pack` and `set_revision_pack_file`, which check
every question is still approved and in one subject and year.

**Who:** admins and office staff, for any student. **Teachers: hidden for now** (decided 8 Dec 2026). Teachers see the
card without tick boxes, the button or the packs list, and the pack pages send them back to the student. To turn it on
later, set `TEACHERS_CAN_MAKE_PACKS = true` in `web/src/lib/revisionPack/access.ts`; the database already lets teachers
make packs for students in their own open batches, so no SQL is needed. Students and families can't see packs or the page. Nothing about the student is sent anywhere outside PencilMaths and its Drive.

## 5. To try it on Staging

1. Run `supabase/migrations/AI/20261209000001_revision_packs.sql` on **Staging** (after `20261208000001_practice_areas.sql`). Safe to run twice.
2. You need approved questions in the bank whose skills match the lesson, on a worksheet the student hasn't been sent.
   With only Y5-A001 and one more lesson approved, a student who was sent both has nothing unseen: approve a third
   worksheet that shares skills, or try a student who wasn't sent one of them.
3. Open the student, tick an area, press **Make revision pack**, check the questions, press **Make the PDF**.
4. Check the PDF in the student's Drive folder › Revision packs, and that **Make revision pack** again doesn't repeat
   the same questions.

Tests: database test 98 (25 checks), unit tests `web/src/lib/revisionPack/pdf.test.ts` (5).

## 6. Files

| File | What |
|---|---|
| `supabase/migrations/AI/20261209000001_revision_packs.sql` | Tables, `revision_bank` view, `choose_revision_questions`, `save_revision_pack`, `set_revision_pack_file`. |
| `Automation Testing/database/98-revision-packs.test.sql` | 25 checks. `90-database-checks` now also counts the packs teacher rule. |
| `web/src/lib/revisionPack/pdf.ts` (+ `pdf.test.ts`) | Lays out the PDF. |
| `web/src/lib/revisionPack/packs.ts` | Loads a pack; saves its PDF to Drive. |
| `web/src/lib/revisionPack/access.ts` | Who may make packs: staff now; one switch for teachers. |
| `web/src/app/(portal)/students/PracticeAreasCard.tsx` | Tick boxes, Make revision pack, packs made. |
| `web/src/app/(portal)/students/[id]/revision-pack/` | `page.tsx` (check the questions), `actions.ts`, `[pack]/page.tsx`, `[pack]/pdf/route.ts`. |

## 7. Not in this step

- **Send as homework.** Homework in PencilMaths is set for a whole batch, so a one-student sheet would show up oddly on
  the batch page and Homework Tracker. It needs its own design. For now the student downloads it from their own login (section 9).
- **Pictures.** Questions are printed from their text. Cutting pictures out of the original worksheet PDF could come later.
- **Tips.** Built in section 10.

## 8. How to remove it

If Report a problem (guide AI-11) has been run, remove it first (AI-11 section 8). If the student login part
(section 9) or tips (section 10) have been run, remove those next:

```sql
drop function if exists set_revision_pack_tips(uuid, jsonb, jsonb);
drop function if exists my_revision_pack_tips(uuid);
drop table if exists revision_pack_tips;
drop function if exists my_revision_packs();
drop function if exists my_revision_pack(uuid);
drop function if exists set_my_revision_pack_done(uuid, boolean);
drop function if exists set_revision_pack_answers(uuid, boolean);
drop function if exists delete_revision_pack(uuid);
```

Then:

```sql
drop function if exists choose_revision_questions(uuid, uuid[], integer);
drop function if exists save_revision_pack(uuid, text, jsonb);
drop function if exists set_revision_pack_file(uuid, text, text);
drop function if exists can_make_revision_pack(uuid);
drop view if exists revision_bank;
drop table if exists revision_pack_questions;
drop table if exists revision_packs;
```
Then delete the files above and put back the step 1 card. PDFs already in Drive stay there.

## 9. Revision packs in the student login (script `AI/20261211000001_student_revision_packs.sql`)

Run it on **Staging** after `AI/20261210000001_extra_practice.sql`. Safe to run twice. Without it, everything above
still works; the student parts just don't show.

**What the student (or family login) sees**
- A **Revision Packs** tab in the top bar (laptops; "Packs" on narrow screens) and in the phone account menu opens
  **/me/revision-packs**. Nothing is added to the home page.
- Each pack: **Download questions** (questions only, no "From TY5-A003" line), **Download answers** once the teacher
  shows them, and **Mark as done** / **Mark as not done**. Newest 30 packs.
- A family login sees the packs of the child picked in the switcher, never another family's.

**What staff see on the pack's page**
- **In <name>'s login** box: whether the answers are shown and whether the student marked it done.
- **Show answers to student** / **Hide answers from student**.
- **Delete pack** (asks first): the student no longer sees it, its questions can be picked again, and its Drive PDF
  goes to the bin. The "Revision packs made" list on the student page shows "answers shown" and "done by student".
- Teachers still can't do any of this while `TEACHERS_CAN_MAKE_PACKS = false`.

**How it stays safe**
- Students never read the pack tables (they have no rule on them). They only get `my_revision_packs()` and
  `my_revision_pack(id)`, which use `current_student_id()`. Until the answers are shown, the database leaves out the
  answer, other accepted answers and mark scheme, so even a hand-made request can't get them early.
- The student PDF is made fresh from the database each time; the student's Drive folder is not shared with them.

**To try it on Staging**
1. Run the script. Make a pack for a test student (section 5).
2. Sign in as that student: open the Revision Packs tab; download the questions; Download answers is
   not there.
3. As staff, press **Show answers to student**. As the student, refresh: Download answers appears. Tick **Mark as done**.
4. As staff, the pack page says "Marked as done on …". Try **Delete pack** on a spare pack.

**Files**
`web/src/app/(student)/me/revision-packs/` (`page.tsx`, `actions.ts`, `[id]/pdf/route.ts`), `(student)/StudentNav.tsx`
(tab), `(student)/AccountMenu.tsx`, `lib/revisionPack/pdf.ts` (`parts`), `lib/revisionPack/packs.ts`
(`myPackInfo`), the staff `[pack]/page.tsx` and `actions.ts`, `PracticeAreasCard.tsx`, test
`Automation Testing/database/100-student-revision-packs.test.sql` (26 checks).

## 10. Tips for each area (script `AI/20261212000001_revision_pack_tips.sql`)

Run it on **Staging** after `AI/20261211000001_student_revision_packs.sql`. Safe to run twice. Without it the pack page
has no tips box and everything else works.

**What staff do on the pack's page (Tips for each area box)**
1. Press **Write tips with AI** (about 10 seconds). The AI writes one tip per area that has no ticked tip yet. They are
   drafts, marked "written by AI, check it".
2. Read each tip, change the words if needed, tick **Show to student**, and press **Save tips**. You can also write a
   tip yourself without the AI, or empty the box to remove one.
3. Ticked tips are printed in blue under each area heading in the PDF: staff download, the student's questions PDF,
   and the Drive copy (when the ticked tips change, the Drive PDF is made again and the old one goes to the bin).

**Safety**
- The AI gets only the subject, year, area names and up to 6 question texts per area. Never the student's name, marks,
  work, or the answers. So it is fine for the free tier.
- It is told to explain the method and never give an answer. As a second check, a tip that contains one of the area's
  answers (for example "400,000") is thrown away and the page says which area to write by hand. Single digits and
  letters are too common to check, so staff still read each tip before ticking it.
- Writing tips again with AI never replaces a ticked tip. Students only ever get ticked tips of their own packs
  (`my_revision_pack_tips`). Each tip keeps the AI model and prompt version (`area-tips-v1`) it came from.
- One AI call per press (about 1 of the free tier's ~20 a day).

**To try it on Staging**
1. Run the script. Open a saved pack, press Write tips with AI, then tick two tips and Save tips.
2. Download PDF: the tips are under the area headings. Sign in as the student: Download questions shows the same tips.
3. Untick one and save: it disappears from both PDFs.

**Files**
`web/src/lib/ai/tips.ts` (prompt, checks) + `tips.test.ts`, `lib/ai/readWorksheet.ts` (`writeAreaTips`; the Gemini
call now also takes text-only requests), `lib/revisionPack/pdf.ts` (tip line), `packs.ts` (loads tips, replace the
Drive PDF), the staff `[pack]/page.tsx` and `actions.ts` (`writeTipsWithAI`, `savePackTips`), the student
`me/revision-packs/[id]/pdf/route.ts`, test `Automation Testing/database/101-revision-pack-tips.test.sql` (17 checks).
