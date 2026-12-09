# AI-10 · What we built on 8 December 2026, and the audit

One page for the whole day's AI work on branch `ai/question-bank`: what each part does, the order to run the database
scripts on **Staging**, how to try it end to end, and what the audit found (and fixed). Each part has its own guide
with the detail; this page points to them.

Nothing here is committed and nothing runs on Production (AI scripts stay on Staging until you decide otherwise).

---

## 1. What was built today

| # | Part | What it does | Guide | Script | Test |
|---|---|---|---|---|---|
| 1 | Skill list | A fixed list of skills per subject and year (started from Lesson library lesson names). Each question has a main skill plus up to 3 extra. Retire instead of delete. Page: Question bank › Skill list. | AI-03 | `AI/20261204000001_question_bank_skills.sql` | 96 |
| 2 | Read with AI | Gemini reads a blank worksheet PDF into draft questions with answers, marks and skills. Every call is logged (`worksheet_ai_reads`). `npm run ai:read` tries it on your computer. | AI-04 | (uses 1) | unit |
| 3 | Question bank + Worksheet review | List of worksheets per subject/year, one row per lesson. Review page: PDF beside the questions, Read with AI, edit, save, approve, discard. | AI-05 | (uses 1) | unit |
| 4 | Accuracy + search | AI accuracy page (AI answer vs approved). Search the bank (keyword). `npm run search:test` (20 searches, target 18 in the top 5). | AI-06 | none | unit |
| 5 | Possible areas to practise | Student page card: lessons below 70% over 6 weeks, at least 2 corrected homeworks, with the evidence. Missing homework never counts. | AI-07 | `AI/20261208000001_practice_areas.sql` | 97 |
| 6 | Make revision pack | Tick areas, check the unseen bank questions picked (easiest first), make a PDF with an answer page, saved in the student's Drive folder. Staff only for now (`TEACHERS_CAN_MAKE_PACKS = false`). No AI. | AI-08 §1-8 | `AI/20261209000001_revision_packs.sql` | 98 |
| 7 | Build with AI | On an approved worksheet, the AI writes new questions like it into a separate "Extra practice (AI)" set, checked and approved the same way. Revision packs can use them. | AI-09 | `AI/20261210000001_extra_practice.sql` | 99 |
| 8 | Revision packs in the student login | Revision Packs tab (phones: account menu). Students download the questions; answers only after staff press Show answers; Mark as done. Staff: Show/Hide answers, done status, Delete pack. | AI-08 §9 | `AI/20261211000001_student_revision_packs.sql` | 100 |
| 9 | AI tips per area | Write tips with AI on a pack: one short method tip per area, drafts until staff tick Show to student. Printed under each area in every PDF. | AI-08 §10 | `AI/20261212000001_revision_pack_tips.sql` | 101 |
| 10 | Audit fixes (this page) | Run-order guards on older scripts, buttons that can't be pressed twice, PDF size check. | AI-10 | edits to older scripts | full suite |

---

## 2. Run the scripts on Staging, in this order

Paste each into the Supabase SQL editor of the **Staging** project, one at a time, and wait for "Success".

| Order | Script | Status (as far as we know) |
|---|---|---|
| 1 | `AI/20261110000001_question_bank.sql` | Run (worksheets approved on 8 Dec) |
| 2 | `AI/20261204000001_question_bank_skills.sql` | Run (8 Dec) |
| 3 | `AI/20261208000001_practice_areas.sql` | Not run yet |
| 4 | `AI/20261209000001_revision_packs.sql` | Not run yet |
| 5 | `AI/20261210000001_extra_practice.sql` | Not run yet |
| 6 | `AI/20261211000001_student_revision_packs.sql` | Not run yet |
| 7 | `AI/20261212000001_revision_pack_tips.sql` | Not run yet |

**Never run an older script after a newer one.** Scripts 1, 2, 3 and 4 now stop by themselves with "Stop: the newer
AI script … has already run" if you try (section 4, A1). That message means nothing was changed.

Settings in `web/.env.local` (and Vercel when it goes online): `GEMINI_API_KEY` (never paste it in a chat),
optional `AI_PROVIDER` (gemini), `AI_WORKSHEET_MODEL` (default gemini-3.8-flash), `AI_FALLBACK_MODEL`
(default gemini-3.5-flash), `AI_THINKING` (LOW, MEDIUM, HIGH). The two scripts in `web/scripts` also need
`SUPABASE_SECRET_KEY`.

---

## 3. Try it end to end (about an hour)

1. **Question bank** › open a Year 5 worksheet › Read with AI › check › Approve. Do 3 or 4 worksheets.
2. On an approved one: **Build with AI** (5 questions) › check › Approve the Extra practice set.
3. **Search the bank** for a skill; open the **AI accuracy** page.
4. Open a test student who has corrected homework: **Possible areas to practise** shows areas below 70%.
5. Tick an area › **Make revision pack** › untick any question that needs a picture › Make the PDF.
6. On the pack page: **Write tips with AI** › tick two tips › Save tips › Download PDF (tips under the headings).
7. Sign in as that student: **Revision Packs** tab › Download questions (no answers). As staff press
   **Show answers to student**; as the student Download answers and **Mark as done**. Staff page shows "done".
8. Delete a spare pack: its Drive PDF goes to the bin and its questions can be picked again.

If anything breaks, note the page, what you pressed and the message.

---

## 4. Audit findings

Reviewed: the 7 AI database scripts, 6 database test files, the AI call code, and every page, action and route
added today (about 45 files). Checks run: all 1,454 database checks (36 files, including the 6 AI test files
added today with 166 checks), 29 unit tests, type check of every changed file. Not done: nothing was tried in a browser, against
the real Gemini service, or on Staging (no access from here).

**Overall:** the security model is sound. Every write goes through a database function that checks who is
signed in; students only reach their own packs through `my_…` functions; answers and draft tips never leave the
database before staff release them; nothing about a student is sent to the AI. The main long-term risks are
operational (script order, AI free tier limits, function time limits), not code bugs.

### Fixed in this audit

| Id | Finding | Fix |
|---|---|---|
| A1 | **Script order.** Scripts 2-5 replace functions from earlier scripts. Running an older one again (they all say "safe to run twice") would quietly put old versions back, breaking revision packs and extra practice. | Scripts 1-4 now start with a run-order guard: if the newer script has already run, they stop with a clear message and change nothing. Tested: a fresh build still runs all scripts; a re-run of an old one stops. |
| A2 | **Pressing twice.** A double press on Make the PDF made two packs and two Drive files; on Write tips with AI it used two AI calls. | Slow buttons (Make the PDF, Save to Drive, Show/Hide answers, Save tips, Write tips with AI) grey out while working (`components/PendingButton.tsx`). Read/Build with AI already did. |
| A3 | **Very large PDFs.** Gemini refuses requests over 20 MB with a technical message, after the PDF was downloaded from Drive. | Read/Build with AI now stop first with "The PDF is too big for the AI (… MB; the most is 14 MB)". |
| A4 | Old: README rows AI-02 and AI-03 still said "not yet run on Staging". | Updated. |

### Flags for you (long-term reliability), most important first

| Id | Risk | Why it matters | What to do |
|---|---|---|---|
| F1 | **No script tracking (audit R4).** Prod and Staging have no record of which scripts ran. | The guards in A1 cover today's AI scripts, but the real fix is tracked migrations. | Already on the Prod-date reminder list (R4). Do it before AI ever goes to Production. |
| F2 | **Function time limit on Vercel.** Read with AI and Build with AI can take up to 110 seconds (pages allow 120). | Without Fluid compute (or on a plan with a 60-second limit) Vercel stops the request: the user sees an error and the AI call isn't logged. | In Vercel › Project › Settings › Functions, check Fluid compute is on before using AI online. Locally it is fine. |
| F3 | **Gemini free tier.** About 20 AI calls a day shared by Read, Build and Tips; Google may use what is sent to improve its products; model names retire. | A busy day runs out; a retired model name gives "model not found". | Only blank worksheets and question texts are sent (by design). Switch model with `AI_WORKSHEET_MODEL` (no code change). Move to a paid, no-training key before Part 2 (student work), as planned. |
| F4 | **Lots of uncommitted work across threads.** About 60 files from today, plus the Student page sections change from another thread, are uncommitted in a folder on `ai/question-bank`. | One wrong `git checkout`/stash loses a day; the Student page change belongs on `staging`, not the AI branch. | Commit the AI work on `ai/question-bank` (`git add -p` to leave the Student page change out). Put the Student page change on `staging` using `/mnt/project-files/student-page-collapse/staging-only/page.tsx`. Close old VS Code tabs first: one once saved an old file over a new one. |
| F5 | **Nothing tried in a browser yet.** | Type check and tests don't catch layout problems or a wrong message. | Section 3 walk-through on Staging. |
| F6 | **Teachers are hidden from packs in the app only.** The database still lets a student's own teacher make packs, show answers and write tips. | Fine while you trust teachers; a teacher using the database directly could do it. | When you enable teachers, flip `TEACHERS_CAN_MAKE_PACKS`. If it must be enforced for teachers, ask for a database switch. |
| F7 | **Drive copies can be left behind.** If Drive accepts a PDF but the database can't record it (rare), or the old PDF can't be binned after tips change, an extra file stays in the student's Revision packs folder. | Untidy, not harmful: the pack page always uses the recorded file and Download PDF is made fresh. | Occasionally tidy the folder; no action needed now. |
| F8 | **AI accuracy page reads every saved AI answer** for the subject and year (about 10-30 KB each). | Fine for one year group (~120 worksheets, a few MB); slow if the bank grows to many years. | Later: summarise in the database. Not needed now. |
| F9 | **Students see their newest 30 packs.** | Older packs vanish from their list (still on the staff side). | Fine for now. |

### Checked and fine

- Every new table is read-only to the app; students have no table access to packs, questions, tips or the bank
  (tests 98, 100, 101 check this). New functions are revoked from signed-out visitors.
- Draft tips and hidden answers can't be fetched by a student even with a hand-made request (tests 100, 101).
- Family logins only see the child picked in the switcher (tests 100, 101).
- AI output is checked before saving: question shape and skills (`normalizeAiQuestions`), repeats and the 60-question
  cap for extra practice, tips over 300 characters or containing an answer are refused (`cleanTips`).
- Every AI read and build is logged with model, prompt version, tokens and time; tips keep model and prompt version.
- Pages that need a script still work before it has run (they hide the new parts instead of crashing).
- Speed: each new page makes a few small queries; the student home page has no new call (the box was removed).

---

## 5. Files changed today (all uncommitted)

- **Database** (`supabase/migrations/AI/`): the 7 scripts in section 2 (scripts 1-4 edited today only to add the guard).
- **Tests** (`Automation Testing/database/`): 90 (count), 96, 97, 98, 99, 100, 101.
- **AI code** (`web/src/lib/ai/`): `readWorksheet.ts`, `worksheetQuestions.ts`, `accuracy.ts`, `tips.ts` + tests.
- **Revision packs** (`web/src/lib/revisionPack/`): `pdf.ts`, `packs.ts`, `access.ts` + `pdf.test.ts`.
- **Staff pages** (`web/src/app/(portal)/`): `question-bank/` (list, `[id]`, `[id]/pdf`, accuracy, search, skills,
  editor, buttons), `students/PracticeAreasCard.tsx`, `students/[id]/revision-pack/` (preview, actions, `[pack]`,
  `[pack]/pdf`), `components/AppShell.tsx` (menu), `components/PendingButton.tsx` (new).
- **Student pages** (`web/src/app/(student)/`): `me/revision-packs/` (page, actions, `[id]/pdf`), `StudentNav.tsx`
  (tab), `AccountMenu.tsx` (phone menu). `me/page.tsx` is back as it was.
- **Scripts**: `web/scripts/ai-read-worksheet.ts`, `search-test.ts`, `package.json` (`ai:read`, `search:test`).
- **Help**: AI-03 to AI-10, README, 01 change log, 20 (test list).

To remove the AI work from Staging later, each guide (AI-03, 07, 08, 09) has a "How to remove it" section.
