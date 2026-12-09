# AI-07 — Possible areas to practise (AI plan Part 3, step 1)

> Part of the [AI plan](01-ai-plan.md), Part 3 (revision packs). Uses the [question bank](02-question-bank.md).
> **Status (8 Dec 2026):** database script, 16 database tests and the student page card written on branch `ai/question-bank`.
> All 1,357 automation checks pass. No AI in this step.

## 1. What it is for

Before a revision pack can be made (step 2), we need to know what a student should practise. This step suggests it
from homework marks teachers have already entered, with simple, cautious rules, and shows the evidence. A teacher
decides; the screen never ranks or labels the student.

## 2. The rules

For one student, over the **last 6 weeks**, for each Lesson library lesson they had homework for:

- **Only corrected homework counts:** status Corrected with a mark and a max mark.
- **Never a weakness:** homework not submitted, excused, or submitted but not corrected yet. It is listed as "not counted".
- **At least 2 corrected homeworks** on the lesson, otherwise "Not enough evidence yet".
- **Below 70% in total** (e.g. 3/10 + 4/10 = 7/20 = 35%) gives **"Possible area to practise"**, otherwise "Going well".
- Homework not set from the Lesson library has no lesson, so it is left out.

Each lesson also shows the **skills** in its approved worksheet questions and how many approved questions in the bank
practise them: that is what a revision pack can use. A lesson with no approved worksheets can't be practised from the
bank yet.

Before AI marking (Part 2) this works per lesson, because a homework has one mark. After Part 2 it can work per question
and per skill, with no change to the screen.

## 3. Where it shows

The student page, in a card **Possible areas to practise** (staff and teachers). Click a lesson to see its evidence:
each homework, its set date and mark, or why it wasn't counted. A teacher only sees homework from their own batches.

## 4. Who can see it

Staff and teachers (a teacher only for students in their own batches, through the existing homework rules). Families
and students get nothing. It only reads.

## 5. Setting up (Staging)

Run `supabase/migrations/AI/20261208000001_practice_areas.sql` in the Staging SQL editor (after the two earlier AI scripts).
Safe to run twice. Without it the card doesn't show.

To see a suggestion: a test student needs at least 2 corrected Year 5 homeworks from the Lesson library, set in the last
6 weeks, adding up to below 70%.

## 6. Files

| File | What |
|---|---|
| `supabase/migrations/AI/20261208000001_practice_areas.sql` | The `practice_areas(student, weeks, below)` function. |
| `Automation Testing/database/97-practice-areas.test.sql` | 16 checks. |
| `web/src/app/(portal)/students/PracticeAreasCard.tsx` | The card. |
| `web/src/app/(portal)/students/[id]/page.tsx` | Shows the card (staff and teacher views). |

## 7. How to remove it

`drop function if exists practice_areas(uuid, integer, numeric);` then delete the files above and the card lines on the student page.

## 8. Next

Step 2 is built: tick the areas and press **Make revision pack**. See [AI-08 Make revision pack](08-revision-packs.md).
