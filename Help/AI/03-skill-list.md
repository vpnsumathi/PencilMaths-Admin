# AI-03 — Skill list (AI plan, stage 1 step 2a)

> Part of the [AI plan](01-ai-plan.md), Part 1. Builds on the [question bank](02-question-bank.md).
> **Status (8 Dec 2026):** database script, tests and the Skill list page written on branch `ai/question-bank`.
> All 1,341 automation checks pass. Not run on Staging yet. No AI runs in this step.

## 1. What it is for

Every question in the bank gets a label for what it tests: its **skill**. Later steps rely on those labels being the same everywhere:

- **Revision packs** (Part 3): "this student finds partitioning hard, so give them partitioning questions".
- **AI marking** (Part 2): results add up by skill, e.g. "value of a digit 2/2, partitioning 0/1".
- **Reading worksheets with AI** (next step): the AI may only choose skills from this list, so it can't invent new names.

Without a fixed list the same skill gets typed many ways ("rounding", "round to nearest 10", "rounding numbers") and searches miss questions.

## 2. How it works (example: Maths, Year 5)

1. **Start the list.** On the Skill list page, press **Start from Lesson library**. Each Lesson library lesson name becomes a skill, grouped by its module. For example, the lesson "Digits and their places" in the module "Understanding Numbers" becomes the skill `digits and their places`. Lessons removed from the plan are left out.
2. **Add finer skills** as you need them, usually while reviewing a worksheet. For example, under Understanding Numbers:
   - `value of a digit`: the 7 in 4,732 is worth 700
   - `partitioning numbers`: 3,405 is 3,000 + 400 + 5
   - `comparing numbers using place value`
3. **Tag questions.** Each question has one **main skill** and up to **3 extra skills**, for questions that test more than one thing. Tagging is done on the Worksheet review page (next step).
4. **Retire** a skill you no longer want. It is no longer offered, but questions already tagged keep it. **Bring back** (or adding the same name again) makes it active again.

Names are tidied: lower case, single spaces. So "Partitioning  Numbers" and "partitioning numbers" are the same skill.

## 3. The rules

| Rule | Detail |
|---|---|
| Before a list exists | Any skill text is accepted on a question, as in step 1. |
| Once a list exists | A new or changed question may only use active skills from the list, main and extra. The database refuses anything else, even from the SQL editor. A question can still have no skill. |
| Extra skills | Up to 3, only with a main skill, no repeats, not the same as the main skill. |
| Retiring | A retired skill stays on questions that have it. A question that is changed must use a current skill. |
| Never deleted | Skills are retired, not deleted, so older questions and later results keep their meaning. |
| Who can change the list | Admins, and teachers with an open batch in that subject and year group (the same people who may approve worksheets). |
| Who can see it | All staff (operations staff read only). Teachers see only the subjects and years they teach. Students and families see nothing. |
| How changes are made | Only through the functions below. Signed-in users can read the tables but not write to them. |

## 4. Where the files are

| File | What it is |
|---|---|
| `supabase/migrations/AI/20261204000001_question_bank_skills.sql` | The database script |
| `Automation Testing/database/96-question-bank-skills.test.sql` | 53 checks (section 8) |
| `Automation Testing/database/90-database-checks.test.sql` | Teacher rule count: plus 2 for the skill list |
| `web/src/app/(portal)/question-bank/skills/page.tsx` and `actions.ts` | The Skill list page |
| `web/src/components/AppShell.tsx` | "Skill list" in the menu for admins and teachers |

## 5. What the script adds

- **`skills`** table: subject, year group, name (lower case, at most 80 characters), module, active / retired, who added it and when. One name per subject and year group.
- **`question_versions.extra_skills`**: a new list column (empty by default) for up to 3 extra skills. Existing questions are not changed.
- **Skill check**: a trigger on `question_versions` that applies the rules in section 3.
- **`worksheet_ai_reads`** table: one row each time the AI reads a worksheet PDF (which PDF, model, prompt version, ok / refused / failed, questions found, tokens, seconds, and the AI's raw answer). Empty until the next step. Kept when a draft is discarded.
- **Functions** (the page calls these):

| Function | What it does |
|---|---|
| `skill_list(subject, year)` | Active skills with how many questions use each (main or extra) |
| `start_skill_list(subject, year)` | Adds one skill per active lesson name. Running it again adds only new lessons. Returns how many were added. |
| `add_skill(subject, year, name, module)` | Adds a skill, or brings a retired one back. Returns its id. |
| `retire_skill(skill_id)` | Retires a skill |
| `can_edit_skills(subject, year)` | True for those who may change the list (the page uses it to show or hide buttons) |
| `record_worksheet_ai_read(details)` | Writes one AI read log row (used in the next step) |

- **Replaced** (from the question bank script, same names, so nothing else changes): `save_worksheet_draft` also saves `extra_skills`; `search_questions_keyword`'s skill filter also finds extra skills; `question_skills` counts extra skills too.

Only AI objects change. Nothing outside the question bank is touched. Safe to run twice.

## 6. The Skill list page

Menu: **Skill list** (admins and teachers). Address: `/question-bank/skills`. It opens on Maths, Year 5 (a teacher starts on a subject and year they teach).

- Subject and year group pickers.
- No list yet: a **Start from Lesson library** button, with how many lessons there are.
- **Add a skill**: name and module.
- One table per module: each skill, how many questions use it, and **Retire**.
- **Retired skills**, folded away, each with **Bring back**.
- Operations staff see the same page without the buttons.

## 7. Running it

1. Run the tests: `bash "Automation Testing/run-database-tests.sh"`. They should report **1,341 passed**.
2. **Staging:** paste `supabase/migrations/AI/20261204000001_question_bank_skills.sql` into Staging Supabase's SQL editor and run it. Run it after `AI/20261110000001_question_bank.sql` (the question bank) and `20261125000001_lesson_library_delete.sql` (it stops with a message if that one is missing).
3. Open **Skill list**, check it shows Maths, Year 5, and press **Start from Lesson library**.
4. **Production:** not until the AI branch is merged and you decide to go live.

Quick checks in the SQL editor:

```sql
select * from skill_list('maths', 5::smallint);          -- the Year 5 Maths list
select count(*) from skills where not active;            -- retired skills
```

To remove it (if the AI work is dropped):

```sql
drop trigger if exists question_skill_check on question_versions;
drop function if exists question_skill_check(), skill_list(text, smallint), add_skill(text, smallint, text, text),
  retire_skill(uuid), start_skill_list(text, smallint), can_edit_skills(text, smallint), record_worksheet_ai_read(jsonb);
drop table if exists worksheet_ai_reads, skills;
alter table question_versions drop column if exists extra_skills;
```

Then run `AI/20261110000001_question_bank.sql` again to put back its original functions.

## 8. What the tests check (96-question-bank-skills)

- Before a list: any skill is accepted. Once there is a list: skills not on it are refused, any capitals are accepted, a question can have no skill.
- Starting the list: one skill per lesson name, lower case, with its module; starting again adds nothing.
- Adding: names tidied; an empty name refused; adding a retired skill brings it back.
- Retiring: no longer offered; tagged questions keep the tag; a changed question can't keep a retired skill.
- Extra skills: tidied, in order, no repeats or main skill; must be on the list; need a main skill; at most 3; counted on the list and in suggestions; found by search; frozen once approved.
- Who: a teacher of that subject and year can add and start; not for other years; not by writing to the table directly; operations staff read only; teachers who have left and family logins see nothing; signed-out users can't read it.
- AI read log: written by a teacher of that subject and year, records who asked, refused for other years, only ok / refused / failed, only through its function, readable by staff, not by families, and kept after its draft is discarded.

## 9. Next

**Step 2b: AI reads a worksheet PDF into a draft**, using Google Gemini (free tier) for now, behind one setting so the model can be changed later. Then **step 2c: the Worksheet review page** (PDF beside the questions, Save draft / Approve / Discard), where questions are tagged with skills from this list.
