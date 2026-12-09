# AI-11 · Report a problem with a question

Built 9 Dec 2026, branch `ai/question-bank`. Idea 1 of the "what to build next" doc. Builds on
[AI-05 Worksheet review](05-worksheet-review.md), [AI-08 Make revision pack](08-revision-packs.md) and
[AI-09 Build with AI](09-build-with-ai.md). No AI is used here.

## 1. What it does

Every question in the bank was checked by a person, but some mistakes will still get through: a wrong answer, a
typo, or a question that only works with its picture. More of the bank is now written or read by AI, so this is the
long-term quality guard. Anyone who uses a question can say it is wrong:

| Who | Where | How |
|---|---|---|
| Staff and teachers | Worksheet review page, under each **approved** question | **Problem with this question?** › reason › details › **Report** |
| Staff | A revision pack's page, under each question | Same form. The report records the pack and the question's number |
| Students (and a family login for the child picked) | **Revision Packs** tab, on each pack | **Problem with a question?** › question number › what is wrong › **Send to my teacher** |

There are four reasons: **Wrong answer**, **Unclear or has a mistake**, **Needs a picture or diagram**, and
**Something else**. Something else needs a note. Students only get "The answer looks wrong" once the answers have
been shown to them.

A draft question can't be reported. Change it in the editor instead.

## 2. What happens next

While a question has an open report, **it is left out of new revision packs**. A reviewer (an admin, or a teacher of
that subject and year) opens the worksheet. The **Reported problems** box beside the PDF lists every report with its
reason, note, who sent it (staff, a teacher, or a student with the pack question number) and the date. The reviewer
then does one of these:

| Reviewer does | Result |
|---|---|
| Fixes it: **Start a new version**, changes or removes the question, **Approve** | Reports close by themselves as *fixed*, but only if that approval really changed or removed the question. A report on a question that wasn't touched stays open |
| **Not a problem** | Open reports close. The question can go into packs again |
| **Keep out of packs** (for example it needs its picture) | The question stays out of new packs until someone presses **Put back in packs** |

Packs already made are **not changed**. The pack's page shows the report beside the question, so staff can tell the
student. The student's page says what happened to their report: "your teacher will check it", "fixed, thank you",
"checked, no change needed", or "thank you, it won't be used in new packs".

## 3. Where staff see reports

- **Question bank** (top, for the subject and year chosen): **Reported questions (n)**, each linking to its
  worksheet, plus a folded list **Kept out of revision packs (n)**.
- **Worksheet review**: the **Reported problems** box, and a badge on each reported question ("Reported: wrong
  answer" or "Kept out of revision packs").
- **Revision pack page**: the badge and the reports under each question.
- **Make revision pack**: reported questions are simply not offered. The page says so.

There is no email or dashboard alert yet. Check the Question bank list.

## 4. Who can do what

| | Report | See reports | Not a problem / Keep out / Put back |
|---|---|---|---|
| Admin | Yes | All | Yes |
| Office staff (operations) | Yes | All | No (they can't change questions) |
| Teacher | Questions of the subjects and years they teach | Those questions | Those questions |
| Student / family login | Their own packs, by question number | Only their own reports, on the Revision Packs tab | No |

One open report per person per question: reporting it again updates the report rather than adding another.

## 5. To try it on Staging

1. Run `supabase/migrations/AI/20261213000001_question_reports.sql` on **Staging**, after
   `20261212000001_revision_pack_tips.sql`. It is safe to run twice. It stops with a message if the extra practice
   script hasn't run.
2. Open an approved worksheet (e.g. Y5-A001). Under question 3 press **Problem with this question?**, choose
   **Wrong answer**, type a note, and press **Report**. The **Reported problems** box appears, and the Question bank
   list shows it at the top.
3. Open a student, tick that lesson, press **Make revision pack**. Question 3 is not offered.
4. Back on the worksheet, press **Not a problem**. Question 3 is offered again.
5. Report it again, then **Start a new version**, change its answer, **Save**, **Approve**. The report closes as
   "Changed in version N".
6. As a student with a pack (after **Show answers to student**), open **Revision Packs**, press **Problem with a
   question?**, pick a number, and send. The pack page and the worksheet both show it.

## 6. What changed in the database

`AI/20261213000001_question_reports.sql`:
- Table `question_reports`: question, the wording seen (`question_version_id`), pack and number if reported from
  one, reason, note (300 characters at most), who (`reporter`: staff, teacher or student; `student_id` for
  students), and the status (`open`, `fixed`, `dismissed`, `kept_out`) with who closed it, when, and a note.
  Read rule: whoever can read the question. Read-only to the app.
- View `question_report_list` for the pages.
- `report_question(question, reason, note, pack)`, `report_my_pack_question(pack, number, reason, note)`,
  `my_question_reports()`, `resolve_question_reports(question, 'dismissed' | 'kept_out' | 'put_back', note)`.
- A trigger on `worksheet_versions` closes reports when an approval changes or removes the question.
  `approve_worksheet_version` itself is not replaced.
- `choose_revision_questions` is replaced. The only change is that it leaves out questions with an open or kept-out
  report. Because of that, **`20261210000001_extra_practice.sql` now stops if it is run again after this script**
  (the same run-order guard as the others, guide AI-10).

## 7. Tests

- Database test 102 (50 checks): reporting and updating, reasons and notes, drafts refused, teachers of other
  years, students on their own pack only, nobody reads the table directly, packs leave reported questions out,
  Not a problem / Keep out / Put back, fixed by a changed or removed question only, Extra practice reports kept
  apart, deleting a pack keeps the report, and signed-out visitors.
- Unit tests `web/src/lib/questionReports.test.ts` (5).

## 8. How to remove it

```sql
drop trigger if exists close_fixed_reports on worksheet_versions;
drop function if exists close_fixed_question_reports();
drop function if exists report_question(uuid, text, text, uuid);
drop function if exists report_my_pack_question(uuid, integer, text, text);
drop function if exists my_question_reports();
drop function if exists resolve_question_reports(uuid, text, text);
drop function if exists save_question_report(uuid, uuid, uuid, smallint, text, text, text, uuid);
drop view if exists question_report_list;
drop table if exists question_reports;
```

Then run `AI/20261210000001_extra_practice.sql` again to put back the previous `choose_revision_questions`. Its
guard lets it run once the table is gone. The pages hide everything about reports when the script hasn't run.

Files: `web/src/lib/questionReports.ts` (+ test), `question-bank/Reports.tsx`, `question-bank/reportActions.ts`,
`question-bank/page.tsx`, `question-bank/[id]/page.tsx`, `question-bank/question-bank.module.css`,
`students/[id]/revision-pack/[pack]/page.tsx`, `students/[id]/revision-pack/page.tsx` (one hint line),
`lib/revisionPack/packs.ts` (loads `question_id`), `(student)/me/revision-packs/page.tsx`, `actions.ts`, and
`packs.module.css`.
