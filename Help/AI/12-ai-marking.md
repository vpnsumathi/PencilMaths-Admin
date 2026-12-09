# AI-12 · AI first-pass marking

Built 9 Dec 2026, branch `ai/question-bank`. This is Part 2 of the [AI plan](01-ai-plan.md). It uses the answer keys
from [AI-05 Worksheet review](05-worksheet-review.md). For testing it uses **Gemini**, as you decided on 9 Dec, and
only with **staff-made test hand-ins on Staging**. Before Production it moves to a paid provider that does not train
on what it is sent, and the evals (section 7) are run again.

## 1. What it does

When a student submits a homework that came from the **Lesson library**, and that worksheet has an **approved**
answer key in the Question bank, the AI checks each question against the key. It does this straight after the
hand-in, or when a teacher presses **Run AI check**. For each question it suggests one of these:

| Verdict | Meaning |
|---|---|
| ✓ Correct | Matches the answer or an accepted form |
| ✗ Wrong | An answer is given and it is wrong |
| ½ Part marks | Only for questions worth more than 1 mark |
| – Not answered | Blank or only crossed out |
| ? Decide | The AI could not read it or could not tell. It never guesses, and a ? never counts as 0 by itself |

For a wrong answer it also writes one short, kind comment about the first wrong step. A comment that gives the answer
away is removed before anyone sees it.

**Everything the AI says is a draft for the teacher.** Students and families never see an AI check. They see only the
lines the teacher checked and sent with the marked sheet.

Other homework (not from the Lesson library, or with no approved key) works exactly as before, with no panel.

## 2. On the marking page (🖊️ Mark)

An **AI check** box appears above the pages. It shows one line per question: what the student wrote, the verdict,
the marks, the comment for the student, and a **Show** tick.

1. Change any verdict, part mark or comment. Untick **Show** to keep a line from the student.
2. Every **?** must be decided (pick a verdict) or hidden before the lines can be sent.
3. The **Mark** box fills in by itself with the total of these lines, once every ? is decided, and changes as you
   change the lines. It is scaled to the homework's "Mark out of" when the key's total is different (for example
   7 of 14 on a homework out of 10 is 5). You can still type your own mark: from then on the lines no longer change
   it, and **Use this mark** puts the total back. A mark given before (or saved and not yet sent) is never replaced.
4. Tick **I have checked these lines**. Then mark the PDF as usual and press **Save & send**. The lines are saved and
   the student sees them with the marked sheet. With **Save & close** they are saved too, and shown when you press
   **Send** on the batch page.
5. Not ticked means nothing from the AI goes to the student. If lines were sent before, unticking and pressing
   Save & send takes them back.

Other messages in the box:
- **The AI started checking at …**: it is still running. Press **Refresh** after a minute.
- **Did not finish** or an error: press **Run AI check again**.
- **A newer AI suggestion is available**: the student submitted again after you saved your lines. Press **Use it
  instead** to start from the new suggestion, or keep yours.
- **More files were submitted after this check**: run it again to include them.

A homework can have at most **10 AI checks per student**. After that, mark by hand.

## 3. What the student sees

**My homework › Corrected**, under the corrected sheet: a **📝 View corrected answers** button. Pressing it opens
**Question by question** (and the button becomes **Hide corrected answers**), with ✓, ✗, ½ or – for each shown
line, the marks, and the teacher's comment. Below that, **What to practise next** lists the skills (from the Question
bank) of the questions that were wrong or only part right. A family login sees the same for the child it has picked.

Nothing appears before the marked sheet is sent. The WhatsApp hand-in link page does not show question results.

## 4. Set it up on Staging

1. Run the AI scripts on Staging in order. The new one is `supabase/migrations/AI/20261214000001_ai_marking.sql`.
   Run it after `20261213000001_question_reports.sql`.
2. In `web/.env.local` add `AI_MARKING_ENABLED=true`. `GEMINI_API_KEY` is already there. Optionally set
   `AI_MARKING_MODEL` to try another model for marking only.
3. For the Staging website, add the same setting in Vercel (Staging/Preview only). The marking page and the two
   hand-in pages now allow 120 seconds, which needs **Fluid compute** switched on in Vercel.
4. To switch it off at once, remove the setting or set it to anything other than `true`. Saved lines stay.

It refuses to run on the live site (Vercel "production") while the provider is the Gemini free tier, whatever the
setting says.

## 5. Try it on Staging

1. In the Question bank, make sure a worksheet (e.g. TY5-A001) is **approved** for its current PDF.
2. Send that homework to a test batch from the Lesson library.
3. As a **test student** (staff-made work only), submit photos of a completed sheet. Include one wrong answer, one
   blank and one messy answer.
4. Open the batch page, then **🖊️ Mark** for that student. The AI check box should show the lines (or "started
   checking": refresh after a minute). If it says "No AI check yet", press **Run AI check**.
5. Change one comment and decide any ?. Check that the Mark box shows the lines' total and changes when you change
   a verdict. Type a different mark, tick **I have checked these lines**, and press **Save & send**.
6. As the student, open **My homework › Corrected** and press **View corrected answers**. Check that only the shown
   lines and your comment appear.
7. Supabase check: `select status, error, suggested_mark, model, input_tokens, seconds from homework_ai_checks order by started_at desc limit 5;`

Each check uses one call from the free daily allowance (about 20 a day, shared with Read with AI). The allowance
resets at 8 am UK time.

## 6. Safety and who can do what

| Action | Who |
|---|---|
| Run AI check, see the AI box, save lines | Staff (admin and office) and the class's own teacher, the same people who can mark |
| See the checked lines | The student and their family login, only after the marked sheet is sent |
| See AI checks | Never students or families |
| Switch AI marking on or off | Whoever sets `AI_MARKING_ENABLED` |

- **What is sent to the AI:** the student's submitted pages (PDFs and photos) and the answer key, with the homework
  code, subject and year. No name, date of birth, file name or Drive link. A child may write their name on the sheet,
  so this reduces identifying data rather than removing it.
- **Logged:** every run is saved with its files, answer key version, model, prompt version (`mark-handin-v1`),
  tokens, time, the AI's own answer and any error. Saved lines say whether the teacher changed them (`ai_edited`) or
  hid them, so edit and removal rates can be counted later.
- **No duplicates:** one run at a time per student and homework. A second press while it runs does not call the AI.
  After a hand-in, the same files are never checked twice.
- **Before Production:** a paid, no-training provider, the evals passed with it, two weeks of teachers using it on
  Staging, a DPIA, a line in the privacy notice and a note to parents (AI plan, Part 2 go-live gate).

## 7. Evals: how good is it?

The evals score the AI against a teacher's own marking, on about 40 **staff-made** test hand-ins. Teachers complete
the Year 5 worksheets the way pupils do (typical mistakes, crossings-out, blanks, messy writing) and photograph them
the way families do (tilted, shadowy, low light).

Keep the photos in a folder **outside the repository**, with a `cases.json` like this:

```json
{
  "cases": [
    {
      "id": "A001-01",
      "worksheet": "TY5-A001",
      "files": ["A001-01-p1.jpg", "A001-01-p2.jpg"],
      "photo": "tilted",
      "max_mark": 10,
      "teacher_mark": 7,
      "teacher": { "1": "correct", "2a": "partly 1", "2b": "incorrect", "3": "not_answered", "4": "unreadable" }
    }
  ]
}
```

`teacher` gives your verdict for each question: `correct`, `incorrect`, `partly`, `not_answered`, or `unreadable`
(you can't read it either, so the AI should say ?). `photo` is free text, for example clear, tilted, faint, low_light.

Run it (it only reads the answer keys from Supabase and saves nothing there):

```
cd web
npm run eval:marking -- "C:\path\to\marking-tests" --limit 5
npm run eval:marking -- "C:\path\to\marking-tests" --model gemini-3.5-flash --price-in 0.30 --price-out 2.50
```

It prints each hand-in and then the scores. Each score is a count with its denominator, and each is also broken down
by question type and by photo quality. Each run is saved in the folder's `runs` subfolder, so you can compare prompts
and models.

| Score | Target |
|---|---|
| Question agreement | 95% or more |
| False "correct" (of answers you marked wrong) | 2% or less |
| Unreadable marked ? | Every one |
| Suggested mark within 1 of yours | 90% of hand-ins |

The free tier allows only a few calls a minute, so the script waits 5 seconds between hand-ins (`--pause 10` to wait
longer). A small set can't prove a low error rate. The targets are a minimum bar, and the Staging trial adds evidence.

## 8. What changed

**Database** (`AI/20261214000001_ai_marking.sql`, Staging only, replaces nothing):

| Part | What |
|---|---|
| `homework_ai_checks` | One row per AI run: student, homework, files, answer key version, status (running / done / failed / superseded), lease, model, prompt version, result, raw answer, suggested mark, tokens, time, error |
| `homework_question_results` | The lines the teacher saved: verdict, marks, comment, skill, shown, `ai` or `ai_edited`, when released |
| `ai_check_start`, `ai_check_finish` | Server only. Start checks the answer key, files, running run (4-minute lease), "same files" and the limit of 10 |
| `save_question_results` | Staff and the class's teacher. Checks every line against the run |
| Trigger `release_question_results` on `file_links` | A corrected sheet sent (any way) shows that student's saved lines |
| `my_homework_feedback()` | Students and families: their shown, released lines from the last 90 days |

**App:**
- `web/src/lib/ai/marking.ts` (prompt, answer shape, checks on the AI's answer, mark scaling) and `markingEval.ts`
  (eval scores), both with unit tests.
- `web/src/lib/ai/markHandin.ts`: runs a check (Drive files, AI, save), the on/off switch, and the start after a
  hand-in.
- `web/src/lib/ai/readWorksheet.ts`: the AI call now takes several files (PDFs and photos), and has
  `checkHomeworkPages`.
- `web/src/lib/homework/handin.ts`: starts the check after the last file of a hand-in (one line).
- Marking page: `aiPanel.ts` (loads the box), `AiCheckPanel.tsx` (the box), `Marker.tsx`, `actions.ts`
  (`runAiCheck`, lines saved with Save & send and Save & close), `page.tsx`, `marker.module.css`.
- Student page: `me/homework/page.tsx` (Question by question), `student.module.css`.
- `maxDuration = 120` on the marking page, `/h/[code]` and `/me/homework`.
- `web/scripts/ai-eval-marking.ts` and `npm run eval:marking`.
- `supabase/clear_all_people_data.sql`: the two new tables are cleared too.

**Tests:** database test `103-ai-marking` (61 checks; all 1,565 pass on the AI branch). `npm test`: 13 new unit tests.

## 9. How to remove it

Run in the Supabase SQL editor (Staging). Saved AI checks and lines are deleted.

```sql
drop trigger if exists release_question_results on file_links;
drop function if exists release_question_results();
drop function if exists my_homework_feedback();
drop function if exists save_question_results(uuid, uuid, uuid, jsonb);
drop function if exists ai_check_finish(uuid, jsonb);
drop function if exists ai_check_start(uuid, uuid, text, text, uuid, boolean);
drop table if exists homework_question_results;
drop table if exists homework_ai_checks;
```

Then remove `AI_MARKING_ENABLED` from the settings. With the setting off, the app shows no box and starts no checks.

## 10. Limits, differences from the plan, and long-term flags

**Kept simple on purpose (differences from AI-01 Part 2):**
- **No scheduled worker.** A check after a hand-in runs in the background of that request (Next.js `after()`). If the
  server stops part-way (a deploy, the time limit), the run shows "did not finish" and the teacher presses Run AI
  check again. A cron worker would retry by itself, but Vercel's Hobby plan runs crons only once a day, and the
  button covers it at this size.
- No per-homework off switch and no batch-page badges yet. The box simply doesn't change anything unless the teacher
  ticks it.
- The AI's ticks are not drawn on the PDF (its idea of where a question is on a photo isn't reliable enough).
- `my_homework()` is not changed. A separate `my_homework_feedback()` keeps the core function untouched.

**Flags for long-term reliability:**
1. **Gemini free tier:** about 20 calls a day shared with Read with AI, and Google may use what is sent. Staff-made
   test work only. It is blocked on the live site, and must move to a paid, no-training provider before Production.
2. **Vercel time limit:** checks can take up to about 2 minutes. Fluid compute must be on for the Staging site, or
   checks after a hand-in will stop part-way.
3. **The release trigger is on a core table** (`file_links`). If AI marking is ever dropped, run section 9 so the
   trigger goes too. Lines are released only when a corrected sheet is sent. A mark typed on the batch page with no
   sheet does not show them.
4. **Saving lines replaces earlier ones.** If you change lines after sending, the student sees the new ones only after
   the next send.
5. **Storage:** each run keeps the AI's raw answer (a few KB). Fine for years at this size. Add a tidy-up if it ever
   grows large.
6. **Cost on a paid provider:** bounded by 10 runs per student per homework and "same files are not checked twice".
   Set a monthly spending limit with the provider as well.
