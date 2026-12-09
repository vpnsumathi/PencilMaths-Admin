# AI-02 — Question bank (AI plan, stage 1 step 1)

> Part of the [AI plan](01-ai-plan.md), Part 1. This step adds the database for each worksheet's questions and answers, plus keyword search.
> **Status (10 Nov 2026):** database script written and tested locally (358 of 358 automation checks pass). Not run on Staging yet. There are no screens yet; the Worksheet review page is step 2.

## 1. What it is for

Every Lesson library worksheet (Hw-1, Hw-2, Hw-3 of a lesson) gets its questions written down. For each question that means:
- the question text and the answer
- other accepted forms of the answer
- marks and a mark scheme
- a skill and a difficulty

Later steps use this data:
- **Revision packs** (Part 3) search the questions to build a pack for a student.
- **AI marking** (Part 2) compares a student's hand-in with the answers.

The data has to be trustworthy, so a teacher or admin checks and approves every worksheet before anything uses it.

No AI runs in this step.

## 2. Where the files are

| File | What it is |
|---|---|
| `supabase/migrations/AI/20261110000001_question_bank.sql` | The database script. All AI scripts go in the `AI` folder. |
| `Automation Testing/database/95-question-bank.test.sql` | 63 checks for the question bank |
| `Automation Testing/database/90-database-checks.test.sql` | Teacher rule count changed from 29 to 34 |
| `Automation Testing/run-database-tests.sh` | Now also runs the scripts in `supabase/migrations/AI/`, in date order with the others |

**Note on the `AI` folder:** scripts are run by hand in Supabase's SQL editor, so the folder makes no difference there. Run them in date order, which is the number at the start of the file name, across both folders. The Supabase command-line tool (`supabase db push`) would not see this folder, but we don't use it.

## 3. The tables

| Table | One row per | Notes |
|---|---|---|
| `worksheet_versions` | version of a worksheet | Status **draft → approved → retired**. At most one draft and one approved version per worksheet. Records the exact PDF (`drive_file_id`) and worksheet code it was approved for, who approved it, and when. |
| `questions` | question | Only a permanent id. AI results and teacher marks will point at this id, so they survive later edits. |
| `question_versions` | version of a question | Text, `answer_type`, `answer`, `accepted_forms`, `marks`, `marking_notes`, `skill` (always lower case), `difficulty` (1–3). Postgres fills in a `search` column itself. |
| `worksheet_version_questions` | question in a worksheet version | Which question version, in what position, with its printed label (1, 2a, 2b…) |
| `worksheet_events` | step | Log of who created, saved, approved, retired or discarded a version, and when |

View **`worksheet_status`**: one row per worksheet, for the future Worksheet review page. It shows:
- the approved version, with its question count and total marks
- any open draft
- `pdf_changed`, which is true when the PDF or worksheet code was replaced after approval

### Answer types

| `answer_type` | `answer` looks like | Example |
|---|---|---|
| `number` | `{ "value": "3500", "units": "cm", "tolerance": 0.5 }` (units, tolerance optional) | Round 3,456 to the nearest hundred |
| `fraction` | `{ "value": "3/4" }`, with `accepted_forms` such as `0.75`, `75%` | Write 0.75 as a fraction |
| `expression` | `{ "value": "2x + 6" }` | Expand 2(x + 3) |
| `multiple_choice` | `{ "value": "B", "choices": ["A","B","C","D"] }` | |
| `short_text` | `{ "value": "isosceles" }` | Name this triangle |
| `working` | none; `marking_notes` holds the mark scheme (required) | Show that…, Explain why… |

Every type except `working` must have an answer.

## 4. The rules

1. **Any change means a new version.** This covers a new PDF or any edited question. Approved and retired versions are frozen. A trigger blocks changes even from the SQL editor.
2. **Who can approve.**
   - Allowed: an admin, or a teacher with an open batch in that subject and year group (the same teachers who see the lesson in the Lesson library).
   - Not allowed: operations and head-teacher staff. They can read but not approve. Teachers who have left can't do either.
3. **Teachers can also edit drafts**, so they can fix an answer while reviewing. Importing the Lesson library stays admin-only.
4. **An approval names one exact PDF.** The page sends the id of the PDF the reviewer was looking at, and approval is refused if that has changed. If the worksheet's PDF is replaced later, the worksheet shows **PDF changed**, and search ignores it until a new version is approved.
5. **Approving retires the previous version.** Only one version is approved at a time, and old versions are kept for history.
6. **Students and families see nothing.** These tables hold the answers.
7. **Nobody writes to the tables directly.** Signed-in users can only read them; every change goes through the functions below. Your other features use row rules for writes. Here, rules like "frozen once approved" and "only one approved version" can't be written as row rules. So each function first checks who is signed in (`can_review_worksheet`), then does the writing.

## 5. Functions the app will call

| Function | What it does |
|---|---|
| `new_worksheet_version(worksheet_id, note)` | Starts a draft, copying the questions of the newest version. If a draft is already open, it returns that draft. |
| `save_worksheet_draft(version_id, questions)` | Saves the draft's **whole** question list in one go (all or nothing). Leave out `question_id` for a new question. An unchanged question keeps its version; a changed one gets a new version. Saving the same draft many times doesn't pile up versions. Refuses repeated labels, unknown answer types, missing answers and a `working` question without a mark scheme. Returns `{ questions, total_marks }`. |
| `approve_worksheet_version(version_id, drive_file_id, note)` | Approves the draft (see rules 2, 4 and 5). Needs a PDF and at least one question. |
| `discard_worksheet_draft(version_id)` | Throws a draft away, along with the new questions that were only in it. The log keeps a line. |
| `search_questions_keyword(query, subject, year, skill, difficulty, limit)` | Keyword search over approved questions (section 6). Doesn't return answers. |
| `question_skills(subject)` | The skills already in use, with counts, for suggestions in the skill box |
| `can_review_worksheet(worksheet_id)` | True for an admin or a teacher of that subject and year group. The page can use it to show or hide the buttons. |

Example: a draft list as the page will send it:

```json
[
  { "label": "1", "text": "Write 3/4 as a decimal.", "answer_type": "fraction",
    "answer": { "value": "0.75" }, "accepted_forms": ["0.75", ".75"], "skill": "fractions to decimals", "difficulty": 1 },
  { "question_id": "…existing id…", "label": "2a", "text": "Round 3,456 to the nearest hundred.",
    "answer_type": "number", "answer": { "value": "3500" }, "marks": 2, "skill": "rounding", "difficulty": 2 }
]
```

## 6. The AI idea in this step: a retrieval baseline

RAG (retrieval-augmented generation) means:
1. **Find** the right material.
2. **Give** that material to the AI.

Before using AI-style search (embeddings and vectors), we need something to compare it with. That is **keyword search**, built into Postgres:

- Each question version has a `search` column. Postgres keeps it up to date from the skill, the question text and the mark scheme, and the skill counts most.
- Words are reduced to their stem, so *decimals* also finds *decimal*, and *rounding* finds *round*.
- The lesson name and module are searched too.
- You can type the way you would in Google:
  - `fractions decimals`
  - `"place value"`
  - `fractions -percentages`
  - `area or perimeter`
- Only the current approved version of each worksheet is searched, and only if its PDF hasn't changed.
- A teacher only finds questions for the subjects and years they teach, because the function runs with their own rights.

**Why no embeddings yet:** in step 3, teachers give us 20 real searches, and we check whether the right questions come up in the top 5 (the target is 18 of 20). Embeddings (pgvector with Voyage) are only added if they beat this baseline clearly. If they don't, we've saved cost and complexity. That's why there is no `embedding` column yet.

## 7. Running it

1. Run the tests on your computer: `bash "Automation Testing/run-database-tests.sh"`. They should report **358 passed**.
2. **Staging:** paste `supabase/migrations/AI/20261110000001_question_bank.sql` into Staging Supabase's SQL editor and run it. It is safe to run twice.
3. **Production:** at go-live, after `20261108000001_gcse_year_groups.sql`.

Quick check in the SQL editor after running it:

```sql
select count(*) from worksheet_status;   -- one row per Lesson library worksheet
select * from search_questions_keyword('fractions');   -- empty until a worksheet is approved
```

## 8. What the tests check (95-question-bank)

- Drafts: one open at a time, saving, skills in lower case, and refused saves change nothing.
- Who can do what: admins and teachers of that subject and year group; operations staff read only; teachers of other years, teachers who have left, students and families get nothing.
- Approval: the exact PDF, who approved, the old version retired, and only one approved at a time.
- Frozen: approved and retired versions can't be changed, even directly in SQL.
- Versions: unchanged questions keep their version, changed ones get a new one, and repeated saves don't pile up versions.
- Search: word stems, the lesson name, `-word`, filters, the current version only, and "PDF changed" worksheets ignored.
- Discarding a draft, the log, and deleting a lesson still working.

## 9. How marks, skills and difficulty are set

The AI suggests them when it reads the PDF, and the teacher confirms them before approving (plan, Part 1). Marks are copied if printed, otherwise 1. Skills come from a fixed list per subject and year group (8 Dec 2026, [AI-03 Skill list](03-skill-list.md)): each question has one main skill and up to 3 extra skills. Before a subject and year has a list, any lower-case skill text is accepted, with suggestions from `question_skills()`. Difficulty runs from 1 (recall) to 3 (reason). See the [AI plan](01-ai-plan.md#how-marks-skills-and-difficulty-are-set) for the full rules.

## 10. Next

**Step 2:** the [skill list](03-skill-list.md) (done, 8 Dec 2026), then the AI reading a worksheet PDF into a draft, then **the Worksheet review page**:
- A list of worksheets from `worksheet_status`.
- Opening one shows the PDF beside an editable question list, with **Save draft**, **Approve** and **Discard** buttons.
