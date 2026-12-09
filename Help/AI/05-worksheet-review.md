# AI-05 — Question bank and Worksheet review page (AI plan, stage 1 step 2c)

> Part of the [AI plan](01-ai-plan.md), Part 1. Uses the [question bank](02-question-bank.md), the [skill list](03-skill-list.md)
> and [Read with AI](04-read-with-ai.md).
> **Status (8 Dec 2026):** pages written on branch `ai/question-bank`, type-checked. No new database script.
> Not tried on Staging yet.

## 1. What it is for

Each Lesson library worksheet gets its questions and answers, checked by a teacher, so later steps can search them
(revision packs) and mark hand-ins against them (AI marking). The AI does the typing and a teacher does the checking.

## 2. The pages

**Question bank** (`/question-bank`, in the menu for admins and teachers; Skill list now sits under it):
every worksheet of one subject and year group, with where its review is up to: No PDF, Not started, Draft, Approved,
or PDF changed (the PDF was replaced after approval, so it needs approving again). Filter buttons show each group.

**Worksheet review** (`/question-bank/<worksheet>`): the PDF on the left, the questions on the right.

1. **Read with AI.** Sends the PDF to Gemini (guide AI-04) and saves what it finds as a draft. Takes 20 to 60 seconds.
   If the draft already has questions, tick "Replace the draft" first (the AI's list replaces the whole draft).
   Every read is logged (model, time, tokens, how many questions, or the error). The last one shows on the page.
2. **Check every question against the PDF.** Change the text, answer type, answer, "also accept" forms, marks,
   marking notes, main skill, up to 3 extra skills ("Also tests") and difficulty. Add, remove or reorder questions.
3. **Save draft.** The database checks everything again (labels unique, answers present, skills on the list).
4. **Approve.** Only once everything is saved. The questions go into the question bank for that exact PDF.
   The previous approved version is retired, never deleted.
5. **Discard draft** throws the draft away. **Type the questions by hand** / **Start a new version by hand** starts a
   draft without the AI (a new version starts as a copy of the approved questions).

Skills: when the subject and year has a skill list, the main skill and extra skills are chosen from it. Without a
list the AI invents skill names, so the page asks you to start the list first.

## 3. Who can do what

| Who | Can |
|---|---|
| Admins | Everything, for every worksheet. |
| Teachers | Read with AI, edit, approve and discard for the subjects and year groups they teach (an open batch). Only see those worksheets. |
| Other staff | Look only. |
| Students, families | Nothing. The answers never reach them. |

The database decides this again on every save (`can_review_worksheet`); the page only hides buttons that would be refused.

## 4. Settings

`GEMINI_API_KEY` must be in `web/.env.local` (and in Vercel for Staging when the AI branch goes there). Without it the page
says "Read with AI is not set up" and you can still type questions by hand. See guide AI-04 section 3.

The review page allows 120 seconds for a read (`maxDuration`), and the AI call gives up after 110 seconds. The model thinks at MEDIUM level (`AI_THINKING`; the default HIGH took over a minute on Y5-A001). On Vercel, 120 seconds needs Fluid compute (Project Settings → Functions); without it the limit is 60.

## 5. How to check it works (on your computer, against Staging)

1. Both AI scripts have run on Staging (done 8 Dec), and the Year 5 maths skill list is started.
2. `cd web`, then `npm run dev`, and sign in as an admin.
3. Menu → **Question bank** → Maths, Year 5. Y5-A001 shows "Not started".
4. Open it. The PDF shows on the left.
5. Press **Read with AI**. After about 30 seconds a green message says how many questions it found. Expect 19 for Y5-A001.
6. Check them against the PDF (the expected answers are in `web/scripts/ai-read-expected/Y5-A001.json`). Change one, **Save draft**.
7. **Approve**. The list page now shows "Approved · 19 questions, 19 marks".
8. Sign in as a Year 5 maths teacher: the same worksheet opens and can be edited. A teacher of another year can't see it.

## 6. Files

| File | What |
|---|---|
| `web/src/app/(portal)/question-bank/page.tsx` | The Question bank list. |
| `web/src/app/(portal)/question-bank/[id]/page.tsx` | The Worksheet review page. |
| `web/src/app/(portal)/question-bank/[id]/pdf/route.ts` | Sends the worksheet PDF from Google Drive to the page (teachers have no Drive access). |
| `web/src/app/(portal)/question-bank/PdfPages.tsx` | Draws the PDF pages (pdf.js, like the marking page). |
| `web/src/app/(portal)/question-bank/QuestionEditor.tsx` | The draft editor with Save, Approve and Discard. |
| `web/src/app/(portal)/question-bank/ReadWithAI.tsx` | The Read with AI button. |
| `web/src/app/(portal)/question-bank/actions.ts` | readWithAI, startDraft, saveDraft, approveDraft, discardDraft. |
| `web/src/app/(portal)/question-bank/question-bank.module.css` | Layout. |
| `web/src/components/AppShell.tsx` | Menu: Question bank, with Skill list under it. |
| `web/src/lib/ai/readWorksheet.ts` | AI call now gives up after 55 seconds. |

## 7. How to remove it

Delete the files above that are new and undo the menu change. Nothing in the database to remove for this step.
