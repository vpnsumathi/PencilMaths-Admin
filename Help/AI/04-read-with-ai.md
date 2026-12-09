# AI-04 — Read with AI (AI plan, stage 1 step 2b)

> Part of the [AI plan](01-ai-plan.md), Part 1. Uses the [question bank](02-question-bank.md) and the [skill list](03-skill-list.md).
> **Status (8 Dec 2026):** the AI reader, its unit tests and a try-it script written on branch `ai/question-bank`.
> No database change in this step. The **Read with AI** button is on the Worksheet review page ([guide AI-05](05-worksheet-review.md)).

## 1. What it does

It sends one blank worksheet PDF to an AI model and gets back every question on it, ready to become a draft:

- the question text, split into parts (2a, 2b) and table rows (7a to 7e), so each part can be marked and tagged on its own
- the correct answer, worked out by the AI, plus other ways of writing it a teacher would accept (93,670 or 93670)
- marks: as printed, otherwise 1
- a main skill and up to 3 extra skills, chosen **only** from the skill list
- difficulty 1 (recall), 2 (apply) or 3 (reason)
- anything the teacher should check (e.g. "3a could be argued")

The AI's answer must follow a fixed shape (a JSON schema), so nothing is guessed from free text. Then the app checks it again
before it is saved: skills not on the list are left out, marks are kept between 1 and 50, a question with no answer becomes
a "working" question with a note, and repeated labels are renumbered. A teacher still checks every question against the PDF
and approves it (step 2c). Nothing reaches students without that approval.

## 2. Which AI

**Google Gemini, free tier** (decided 8 Dec 2026), model `gemini-3.8-flash`. It reads PDFs as page images, so coloured or
highlighted digits (Y5-A001 question 7) count.

- The free tier allows only about **20 reads a day** on this model, and resets at 8 am UK time. Enough for testing.
- Google may use what is sent on the free tier to improve its products, and people at Google may read it. So **only blank
  worksheets** go through it, never student work. Before Part 2 (AI marking of student work), move to a paid tier or a
  provider that does not train on the data. The code has an `AI_PROVIDER` setting for that switch.

## 3. Settings

In `web/.env.local` on your computer (and later in Vercel, Staging first):

| Setting | Needed | What |
|---|---|---|
| `GEMINI_API_KEY` | yes | From Google AI Studio (aistudio.google.com → Get API key). Never paste it into chats or commit it; `.env*` files are already ignored by git. |
| `AI_PROVIDER` | no | `gemini` (default, the only one for now). |
| `AI_THINKING` | no | `LOW`, `MEDIUM` (default) or `HIGH`: how long the model thinks before answering. HIGH is slower and may time out. |
| `AI_FALLBACK_MODEL` | no | Used when Google says the main model has "high demand": the app waits, tries the main model once more, then this one. Default `gemini-3.5-flash`; `none` turns it off. The log shows which model answered. |
| `AI_WORKSHEET_MODEL` | no | Another Gemini model, e.g. `gemini-3.5-flash-lite` (about 500 free reads a day, less accurate). Default `gemini-3.8-flash`. |

## 4. Try it on your computer

No website, database or login is needed. In a terminal:

```
cd web
npm run ai:read -- "C:\path\to\Y5 - A001.pdf"
```

It prints a table of the questions, the answers and skills, the tokens and seconds used, and any notes. Options:

- `--skills "digits and their places; value of a digit; partitioning numbers"`: the skill list to give the AI (default: `digits and their places`). Use the names on your Skill list page.
- `--lesson "Digits and their places"`: the lesson name.
- `--save`: also saves the result next to the PDF as `Y5 - A001.ai-read.json`.

**Answer check.** If `web/scripts/ai-read-expected/<code>.json` exists (the code comes from the file name, `Y5 - A001.pdf` → `Y5-A001`),
it also says how many answers were right, e.g. "18 of 19 right. Missing: 10." There is one for Y5-A001 now, from the
answers checked on 8 Dec. Adding more of these files is the start of step 3 (the AI reading accuracy check).

Each run uses one read from the free daily allowance.

## 5. Files

| File | What |
|---|---|
| `web/src/lib/ai/readWorksheet.ts` | Sends the PDF and the instructions (the prompt) to Gemini, and handles its answer and errors. `PROMPT_VERSION` is saved with every read, so results can be compared when the prompt changes. |
| `web/src/lib/ai/worksheetQuestions.ts` | The question shape, the JSON schema, and the checks that turn the AI's answer into draft questions. Shared with the review page. |
| `web/src/lib/ai/worksheetQuestions.test.ts` | 8 unit tests for those checks (`npm test`). |
| `web/scripts/ai-read-worksheet.ts` | The try-it script (`npm run ai:read`). |
| `web/scripts/ai-read-expected/Y5-A001.json` | The correct answers for Y5-A001. |
| `web/package.json` | New script `ai:read`. No new packages: Gemini is called with plain `fetch`. |

## 6. Errors you may see

| Message | What to do |
|---|---|
| The AI is not set up: add GEMINI_API_KEY | Add the key to `web/.env.local` (section 3). |
| The AI key is wrong or expired | Make a new key in Google AI Studio. |
| The AI is busy or today's free allowance is used up | Wait, or try tomorrow after 8 am. |
| The AI model "…" was not found | Fix `AI_WORKSHEET_MODEL`, or remove it to use the default. |
| The worksheet is too long for one read | Rare. Split the PDF. |

## 7. What comes next

- **Step 2c, Worksheet review page (built 8 Dec, [guide AI-05](05-worksheet-review.md)):** the Read with AI button, the draft editor, and Approve. Each read is logged in `worksheet_ai_reads`. On that page the AI call gives up after 110 seconds.
- **Step 3:** run the reader on more worksheets with answer files, count how often it is right, by question type.

## 8. How to remove it

Delete the files in section 5 and the `ai:read` line in `web/package.json`. There is nothing in the database to remove.
