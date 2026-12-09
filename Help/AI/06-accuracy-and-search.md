# AI-06 — AI accuracy report and search test (AI plan, stage 1 step 3)

> Part of the [AI plan](01-ai-plan.md), Part 1. Uses [Read with AI](04-read-with-ai.md) and the [Worksheet review page](05-worksheet-review.md).
> **Status (8 Dec 2026):** written on branch `ai/question-bank`, type-checked, 7 new unit tests. No new database script.

Two measurements before building anything bigger. This is the main habit of AI engineering: **measure first, then
decide**. The plan only adds embeddings ("meaning" search) if plain keyword search fails this test.

## 1. AI accuracy (`/question-bank/accuracy`)

You don't need to fill anything in. For each **approved** worksheet that was **read with AI**, it compares the AI's saved
reading (in `worksheet_ai_reads`) with the approved questions, matched by label (1, 2a…):

- **Answers right:** you kept the AI's answer, or one of the forms it said to accept. Spaces, commas and capitals don't
  matter, so 93,670 counts the same as 93670. "Working" questions have no answer to compare.
- **Answers by question type:** e.g. Number 30 of 30, Multiple choice 11 of 12. This shows where to look harder.
- **Main skill, extra skills, marks, difficulty, answer type, question text:** how often you kept each one. Text
  counts as changed only if a word or number changed, not punctuation.
- **Missing / removed:** questions you added (the AI missed them) or deleted (not real questions).
- **Each worksheet:** what you changed per question, with the AI's answer next to yours, and which model and prompt
  version read it.

Worksheets typed by hand are left out. If you read a worksheet with AI again, the newest reading saved into the
approved version is used.

**What to do with it:** a low answer score for one question type means checking those questions harder (or changing
the prompt, which gets a new `PROMPT_VERSION` so the two can be compared). A low skill score usually means the skill
list needs finer skills.

## 2. Search the bank (`/question-bank/search`)

Plain keyword search over approved questions: the question words, plus the lesson and module names. It can be filtered by
skill (main or extra) and difficulty, and shows the top 5 or top 20. Teachers only find their own subjects and years.
Answers are not shown. Search tips: `"place value"` (exact words), `negative or minus`, `fractions -decimals` (leave out).

## 3. The search test (`npm run search:test`)

The plan's test: **20 searches a teacher would really type, and a right question in the top 5 for at least 18.**

1. Open `web/scripts/search-tests/maths-year5.json`. It has 5 examples for Y5-A001. Add your own up to 20, across the
   approved worksheets. **Write the searches before looking at the results**, then fill in `expect` with the questions
   that would be good results, as `"Y5-A001 8b"` (worksheet, space, label). Any one of them in the top 5 is a pass.
2. Run it:
   ```
   cd web
   npm run search:test
   ```
   It searches the Supabase your `.env.local` points at (Staging), using `SUPABASE_SECRET_KEY`. It only reads.
3. It prints PASS (#position) or MISS for each search, with what came back, then the score.

**If 18 or more pass:** keyword search is good enough, and no embeddings are needed yet. **If fewer:** look at the misses.
Often a synonym is the problem ("times by 10" vs "ten times greater"). That's exactly what embeddings are good at, and
the same test file is then run against both, so the comparison is fair.

## 4. Files

| File | What |
|---|---|
| `web/src/lib/ai/accuracy.ts` | Compares the AI's reading with the approved questions; adds sheets up. |
| `web/src/lib/ai/accuracy.test.ts` | 7 unit tests (`npm test`). |
| `web/src/app/(portal)/question-bank/accuracy/page.tsx` | The AI accuracy page. |
| `web/src/app/(portal)/question-bank/search/page.tsx` | The Search page. |
| `web/src/app/(portal)/question-bank/versionQuestions.ts` | Loads a version's questions (shared with the review page). |
| `web/src/app/(portal)/question-bank/page.tsx` | Search and AI accuracy buttons. |
| `web/src/app/(portal)/question-bank/[id]/page.tsx` | Uses versionQuestions.ts (no visible change). |
| `web/scripts/search-test.ts`, `web/scripts/search-tests/maths-year5.json` | The search test. |
| `web/package.json` | New script `search:test`. |

## 5. How to remove it

Delete the new files above, the two buttons on the Question bank page and the `search:test` line. Nothing in the database.
