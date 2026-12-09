# AI-09 · Build with AI (extra practice questions)

Built 8 Dec 2026, branch `ai/question-bank`. Follows [AI-05 Worksheet review](05-worksheet-review.md) and feeds
[AI-08 Make revision pack](08-revision-packs.md).

## 1. What it does

On a worksheet's review page (Question bank › a worksheet, e.g. Y5-A038), the **Where it is up to** box has
**Build with AI**: choose how many new questions (5, 10 or 15) and press it.

The AI writes new practice questions **like the worksheet's**: the same kinds of question, skills and level, with
different numbers, words and contexts. They go into a separate set, **Extra practice (AI)**, as a draft. You check,
change or remove each one in the same editor as the worksheet's questions, then **Approve**. Nothing is used anywhere
until it is approved.

Press it again to add more: new questions are added to the end of the draft, numbered on. The AI is shown the
questions already there, and any that repeat one (same words, ignoring capitals and punctuation) are left out.
**Change extra practice** starts a new version, to fix or remove an approved extra question.

## 2. When it can be used

- The worksheet's **own questions are approved** (they are the AI's examples).
- The **PDF hasn't changed** since that approval.
- Admins, and teachers of that subject and year group (same as Read with AI). Needs `GEMINI_API_KEY`.
- At most 60 questions in a worksheet's extra practice set.

The page says which of these is missing.

## 3. What is sent to the AI

The blank worksheet PDF, its approved questions (text, answer, marks, skill, difficulty), the extra questions so far,
the lesson name and the skill list. **Nothing about any student.** So the Gemini free tier is fine, as for Read with AI.
Each press counts as one of the free tier's ~20 requests a day (shared with Read with AI).

## 4. Why a separate set

Extra practice questions are not printed on the worksheet, so they are kept apart from its own questions:

| | Worksheet's own questions | Extra practice (AI) |
|---|---|---|
| Versions, draft, approval | Their own | Their own (approving one never changes the other) |
| A student sent the worksheet as homework has "seen" them | Yes | **No**, so revision packs can use them |
| Worksheet PDF replaced | Wait for checking again ("PDF changed") | Stay in the bank |
| AI accuracy report | Counted | Not counted (nothing was read) |
| Shown as | TY5-A038 Q3 | TY5-A038 Extra 3 (search: "Extra 3") |

A lesson's **skills** (Possible areas to practise and revision packs) still come from its worksheets only; the
"questions in the bank" count includes approved extra practice.

## 5. Checking the AI's work

The AI works out its own answers. **Check every answer**, and remove any question that needs a picture or is not
right for the year group. Generated questions come back with marks and difficulty set by the AI: change them if
they are wrong. The log (`worksheet_ai_reads`, purpose `build`) keeps every build with the model, time and the AI's
raw answer, including failures.

## 6. To try it on Staging

1. Run `supabase/migrations/AI/20261210000001_extra_practice.sql` on **Staging** (after `20261209000001_revision_packs.sql`). Safe to run twice.
2. Open an approved worksheet, choose 5, press **Build with AI** (up to 2 minutes).
3. Check the questions in **Extra practice (AI): draft**, save, approve.
4. Open a student who was sent that worksheet, tick the lesson, **Make revision pack**: the extra questions appear
   (as "Extra 1", "Extra 2"…).

Tests: database test 99 (29 checks), unit tests `worksheetQuestions.test.ts` (merge) and `buildPrompt.test.ts`.

## 7. What changed in the database

`20261210000001_extra_practice.sql`:
- `worksheet_versions.kind` and `questions.kind` (`worksheet` or `extra`; everything already saved is `worksheet`).
  Version numbers and "one approved, one draft" are now per worksheet and set.
- `new_worksheet_version(worksheet, note, kind)`; `save_worksheet_draft` keeps a question in its own set;
  `approve_worksheet_version` retires only the same set's old version.
- `worksheet_status` has the same columns as before, then `extra_…` columns at the end.
- `worksheet_ai_reads.purpose` (`read` or `build`), so "Last AI read" never shows a build.
- `search_questions_keyword`, `revision_bank`, `practice_areas`, `choose_revision_questions`, `save_revision_pack`
  replaced to handle extra practice. **Fix included:** `practice_areas` took a lesson's skills from any approved
  version but counted bank questions only for the current PDF; both now use the current worksheet questions.

**Important:** this script replaces functions from the older AI scripts. Never run an older AI script again after
it (it would put back the old functions). Run them once each, in date order.

## 8. Files

| File | What |
|---|---|
| `supabase/migrations/AI/20261210000001_extra_practice.sql` | The database changes above. |
| `Automation Testing/database/99-extra-practice.test.sql` | 29 checks. |
| `web/src/lib/ai/readWorksheet.ts` | `buildSimilarQuestions`, `buildingPrompt` (BUILD_PROMPT_VERSION `build-similar-v1`); one shared Gemini call for reading and building. |
| `web/src/lib/ai/worksheetQuestions.ts` (+ test) | `mergeBuiltQuestions` (repeats, numbering, 60 limit). |
| `web/src/lib/ai/buildPrompt.test.ts` | Prompt tests. |
| `web/src/app/(portal)/question-bank/actions.ts` | `buildWithAI`; `startDraft` can start an extra version; reads log purpose `read`. |
| `web/src/app/(portal)/question-bank/BuildWithAI.tsx` | The button. |
| `web/src/app/(portal)/question-bank/[id]/page.tsx` | Button, status lines, extra practice draft and approved sections. Works before the script is run (without the button). |
| `web/src/app/(portal)/question-bank/page.tsx` | "+ N extra (AI)" next to each worksheet. |

## 9. How to remove it

Approved extra practice can simply be left unused. To remove it completely:
```sql
delete from worksheet_versions where kind = 'extra';
delete from questions where kind = 'extra';
```
Then put back the functions from the older AI scripts (run 20261204000001, 20261208000001 and 20261209000001 again,
in that order) and drop the `kind`/`purpose` columns. Ask Claude for the exact script if needed.
