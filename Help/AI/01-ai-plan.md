# PencilMaths-Admin: AI plan (marking and revision pack builder)

> One project in three parts that uses every AI concept discussed: a question bank in a vector database, a revision pack builder (RAG, tool use, MCP), and AI marking checked by teachers.
> Stage 1 step 1 (the question bank database) is written: see [AI-02](02-question-bank.md). Everything goes on `ai/...` branches off `staging`, and onto Prod only when you say go.

| | |
|---|---|
| **Last updated** | 11 November 2026 (how marks, skills and difficulty are set; fixed skill list). 10 November: retrieval baseline, conservative weak skills, MCP in two steps, safe job claiming |
| **Live version (Claude Doc)** | https://claude.ai/artifact/LCXR4k7Fjx4sy4zdNLUzC8 |
| **Build order** | Part 1 → Part 3 → Part 2, in six stages (see Combined timeline) |
| **Effort** | About 6 to 8 coding sessions; 2 to 4 weeks on the calendar (mostly teachers' testing time) |
| **AI fees at 300 students** | About $8 (Haiku 5.5) to $270 (Opus 5.5) a month; about $135 on Sonnet 5.5. The evals pick the model |

---

## Contents

1. [Overview](#overview)
2. [Part 1: Question bank and embeddings](#part-1-question-bank-and-embeddings)
3. [Part 3 (built second): Revision pack builder and MCP server](#part-3-built-second-revision-pack-builder-and-mcp-server)
4. [Part 2 (built last): AI first-pass marking](#part-2-built-last-ai-first-pass-marking)
5. [Rules that apply across all three parts](#rules-that-apply-across-all-three-parts)
6. [Costs](#costs)
7. [Combined timeline](#combined-timeline)
8. [My defaults and open questions](#my-defaults-and-open-questions)

---

## Overview

| Part | What you get | AI concepts | Coding |
|---|---|---|---|
| 1. Question bank | Every worksheet question, its answer and skill, searchable by meaning | PDF reading, structured outputs, **embeddings, vector database** | 1 to 2 sessions |
| 3. Revision pack builder and MCP server | "Make Aarav a revision sheet on his weak spots" gives a PDF in his Drive folder, from the app or Claude Desktop | **RAG, tool use (agent), MCP** | 1 to 2 sessions |
| 2. AI first-pass marking | Teachers get per-question ticks and comments to approve; students get clear feedback | Vision, prompt caching, **evals**, human-in-the-loop | 3 sessions |

Each part works on its own and can be tested on Staging before the next.

---

## Part 1: Question bank and embeddings

AI reads every worksheet once and turns it into a searchable bank of questions. Part 2 uses it for answer keys and Part 3 searches it.

- **Extract:** for each worksheet in the Lesson library, Claude reads the PDF and returns its questions as JSON: number, question text, answer, accepted forms, marks, skill and difficulty (1 to 3). If you have answer sheets, those are sent too.
- **Check:** a teacher or admin looks over each worksheet's questions and clicks **Approve**. The approved answers are that worksheet's answer key.
- **Embed:** each approved question (text, skill and lesson) is turned into an embedding with Voyage AI's `voyage-4` model, the embedding provider Anthropic recommends, and stored in Supabase with **pgvector**. No new database service is needed.
- **Search:** a Supabase function `match_questions(text, year, limit)` returns the closest questions by meaning, so "adding fractions with different denominators" finds questions that never use those words.
- **New tables:** `worksheet_versions`, `questions`, `question_versions` and `worksheet_version_questions` (see Versioning); the embedding is a `vector(1024)` column on `question_versions`.
- **Eval:** 20 test searches ("Year 5, rounding to the nearest 100") with the questions a teacher expects. Target: the right question in the top 5 for at least 18 of 20.

**Prove the retrieval baseline before relying on vector search**
- **Baseline first:** plain SQL filters (year, module, lesson, skill, difficulty) plus Postgres full-text search on the question text. No embeddings needed.
- **Same test, both ways:** the 20 teacher-written test searches run against the baseline, vector search and a hybrid (both, merged). Each is scored on the right question in the top 5, reported as counts.
- **Keep embeddings only if they earn it:** if vector or hybrid search finds relevant questions the baseline misses, keep it. If not, Part 3 uses the baseline and the embeddings stay as a learning exercise, not a dependency.
- Either way you learn the most valuable lesson in retrieval: measure against a simple baseline before adding complexity.

**Pilot first:** extract and approve 5 representative worksheets (different modules, one with diagrams, one multi-step), check the search eval, then do the remaining 16 Year 5 worksheets. Later year groups follow the same path.

### How marks, skills and difficulty are set

Nothing is calculated automatically. The AI suggests each value when it reads the PDF, and the teacher confirms or changes it before clicking **Approve**.

- **Marks:** if the sheet prints marks ("(2 marks)"), the AI copies them. If not, each question starts at 1 mark. A worksheet's total is the sum of its questions.
- **Skills, from a fixed list:** each subject and year group has its own skill list, built from the Lesson plan's modules and lessons. Admins can add skills to it. The AI must pick from this list; it is the only choice allowed in its structured output. Only a teacher or admin can add a new skill. This keeps "rounding" and "round numbers" from being counted as two skills on the Possible areas to practise screen. It needs a small `skills` table, not built yet; stage 1 step 1 stores the skill as lower-case text.
- **Difficulty (optional), on a three-level guide written into the AI's instructions:**
  - 1 = recall: one step, a fact or a straight method (e.g. "Write 3/4 as a decimal").
  - 2 = apply: two or three steps, or a short word problem.
  - 3 = reason: several steps, explain, "show that", or an unfamiliar problem.
- **Checked against real results later (with Part 2):** once there are enough teacher-approved results, the app shows the share of students who got each question right. A mismatch, such as a level 1 question that under half the students get right, is flagged so the teacher can re-tag it in a new worksheet version.

### Versioning (the source of truth for Parts 2 and 3)

Every mark must stay explainable after a key changes, so questions are never edited in place.

| Table | Holds |
|---|---|
| `worksheet_versions` | One row per version of a worksheet: lesson homework, version number, the Drive file it was read from, status (draft / approved / retired), approved by and when |
| `questions` | A stable question ID that never changes, belonging to one worksheet, with its printed label (`2a`) and order. The label is display only; `2a` can appear on many worksheets |
| `question_versions` | The content of a question: text, answer type (number, fraction, text, choice), structured answer (value, units, tolerance), accepted forms, marks, marking notes, skill, difficulty, embedding, created by and when |
| `worksheet_version_questions` | Which question versions make up each worksheet version. Unchanged questions are reused, not copied |

- Any change creates a new worksheet version; old versions stay. See [Rules](#rules-that-apply-across-all-three-parts).
- Every AI check and every question result stores the exact `question_version` it used.
- Revision packs record the question versions they printed, so a pack can always be rebuilt or explained.

---

## Part 3 (built second): Revision pack builder and MCP server

A teacher asks for a revision sheet for one student, and an AI agent builds it from your own question bank and saves the PDF to the student's Drive folder. Branch: `ai/revision-packs`.

### How it works (RAG plus tool use)

1. The teacher clicks **Make revision pack** on a student page (or asks in Claude Desktop), optionally with a focus ("fractions only") and a length (10 questions).
2. Claude runs as an agent with four tools the app provides:
    - `weak_skills(student)`: the student's weakest lessons over the last 6 weeks (plain SQL). Built before Part 2, so it starts from the homework mark per lesson (e.g. 4/10 on Y5-A014), which is coarser. Once Part 2 is live it switches to per-question results in `homework_question_results`, with no change to the rest. The teacher can also type a focus.
    - `search_questions(skill, year, difficulty)`: vector search on the question bank (the "retrieve" in RAG), leaving out questions the student has already done.
    - `build_pdf(questions, tips)`: lays the questions out on A4 with `pdf-lib`, plus a separate answer page for the teacher.
    - `save_to_drive(student, pdf)`: saves it in the student's Drive Homework folder.
3. Claude picks and orders the questions, easiest first, and writes a one-line tip per skill grounded in the retrieved questions (the "generate" in RAG). Every question comes from your bank, never invented.
4. The teacher previews the pack and can **Send as homework** through the existing homework flow, or download it.

### Weak skills are worked out conservatively

- Uses **only teacher-approved results**: marks a teacher entered and, after Part 2, per-question results a teacher reviewed. Never AI suggestions that haven't been reviewed.
- **Missing, late, excused or not-handed-in homework is never counted as a weakness.** It is shown separately as "not enough evidence".
- **Minimum evidence:** a skill is only suggested with at least 2 marked homeworks on it (or, after Part 2, at least 4 reviewed questions), all within the last 6 weeks.
- The screen says **"Possible areas to practise"**, not a ranking of weaknesses. Each one shows its evidence (which homework, which marks), and the teacher ticks the skills to include before any pack is made.
- The pack, and what it was based on, is saved, so the teacher can always see why it chose those skills.

### The MCP server

- The same tools are offered as a staff-only **PencilMaths MCP server**, a route in the existing Next.js app (`/api/mcp`), so nothing extra to host.
- Built only after the app's pack flow works. First release: read-only tools for one student at a time (`weak_skills`, `search_questions`) and single-student `make_revision_pack`. Class summaries and packs for several students come later, after authorisation, audit logging and the data each tool returns have been reviewed.
- A teacher adds it to Claude Desktop as a custom connector and can ask "make Aarav a revision pack on fractions" (first release) or "which Year 5 skills did most of the class get wrong this month?" (later, once class-wide tools are allowed).
- You also learn MCP as a user from day one: connect the Supabase MCP server to Claude Code on Staging while building.

### MCP sign-in and permissions

- Teachers connect with OAuth through the existing staff login (Supabase Auth). No shared keys.
- Every tool call runs as that signed-in person, through the same Supabase RLS as the app: a teacher only reaches their own batches' students, an admin reaches everyone.
- Every call is written to an `mcp_audit_log` (who, which tool, which student, when, what came back in summary).
- Tools return only what the answer needs: skill names and scores, never dates of birth, contact details or hand-in files.
- Staging only until go-live.

### MCP comes after the app flow is proven, in two steps

- **Step A, developer only (learning):** a small local MCP server (stdio) on your computer, pointing at Staging, with one or two read-only tools. No OAuth, no hosting, nothing teachers can reach. This teaches MCP itself.
- **Step B, staff-only remote server:** only once packs are rated useful. A remote MCP server over HTTP is an **OAuth resource server**: it must validate access tokens, check their audience, advertise its authorisation server, and map each token to a staff login. This is real security work, built with the official MCP TypeScript SDK's auth support, not just a new route.
- Step B exposes only one or two proven app actions (e.g. possible areas to practise for one student, and making one pack), calling the same server code as the app.

**Eval:** 15 test students with known weak skills; a teacher rates each pack (right skills, right level, no repeats). Target: 13 of 15 rated good.

---

## Part 2 (built last): AI first-pass marking

> **Built 9 Dec 2026** on branch `ai/question-bank`, with Gemini for testing (staff-made test hand-ins on Staging only) instead of Claude: see [AI-12 AI first-pass marking](12-ai-marking.md). It is simpler than the plan below in a few places (no scheduled worker: a check that stops is run again from the marking page; no per-homework switch or batch-page badges yet; a separate `my_homework_feedback()` instead of changing `my_homework()`). AI-12 section 10 lists the differences.

When a student hands in a library worksheet, the app sends their PDF and the worksheet's answer key to Claude. The teacher sees question-by-question ticks, a suggested mark and short comments on the marking page, approves or changes them, and **Save & send** delivers the feedback to the student. Branch: `ai/marking-feedback`.

### The flow

1. **Staff, once per worksheet:** the worksheet's questions and answers are approved in Part 1.
2. **Student:** hands in as now (photos or files become one PDF in their Drive Homework folder).
3. **App, straight after the hand-in:** queues the AI check and saves the result. The student sees nothing yet.
4. **Teacher:** opens **🖊️ Mark**. An **AI check** panel lists each question as ✓, ✗ or ? with a comment, and the Mark box is pre-filled. The teacher accepts, changes or deletes each line and marks the PDF as now.
5. **Teacher:** **Save & send**. The approved per-question results are saved with the mark.
6. **Student:** My homework › Marked shows the mark, the corrected sheet, each question's ✓/✗ and comment, and "What to practise next".

Only homework from the Lesson library (Year 5 Maths for now) gets an AI check, because only those worksheets have answer keys. Other homework works exactly as today.

### Answer keys

A worksheet's answer key is its approved questions in the question bank (Part 1), so Part 2 needs no separate answer-key step.

- The Lesson library shows each homework code's status: **none / draft / approved**.
- Each question holds its number as printed (`1`, `2a`), the answer, other accepted forms (`0.5`, `1/2`), marks (default 1) and an optional method note ("must show the column method").
- If the marks don't add up to the homework's "Mark out of", the suggested mark is scaled to it.
- Any change makes a new worksheet version; the next AI check uses it (see Rules).

### Database

One new script, `20261101000001_ai_marking.sql` (the date in the name will be the day it's written), run on **Staging** only until go-live.

| Table | Change | Holds |
|---|---|---|
| `homework_ai_checks` | New | One row per run: homework, student, hand-in file, run number, status (queued / running / done / failed / skipped / superseded), attempts, model, prompt version, worksheet version, the AI's result (JSON), suggested mark, tokens and cost, time taken, error message |
| `homework_question_results` | New | What the teacher approved, one row per question: homework, student, question version used, verdict (correct / incorrect / partly / unsure / not answered), review status (AI suggested / teacher reviewed), marks, comment, skill, and source (`ai`, `ai_edited`, `teacher`) |
| `my_homework()` | Changed | Adds each marked homework's approved question results, so the student can see them |

**Who can see what (RLS)**
- `homework_ai_checks`: staff, and the class's own teacher. Never students or parents: it is a draft.
- `homework_question_results`: staff and the class's teacher read and write; the student and their family read them only through `my_homework()`, and only after the homework is marked and sent.

`homework_question_results` is the new per-question data. It feeds "What to practise next" now, and later the parent summary and Part 3's per-question weak skills.

### The AI check

One call to the Claude API per hand-in, from the server, returning structured JSON that the app checks before saving.

**When it runs**
- A hand-in adds a **job** row to `homework_ai_checks` with status `queued`. The hand-in itself never waits for AI.
- A worker picks up queued jobs: started straight away with Next.js `after()`, and also every few minutes by a scheduled call (Supabase `pg_cron`, free; Vercel's Hobby plan only runs scheduled jobs once a day).
- A job stuck in `running` for more than 10 minutes goes back to `queued`, up to 3 tries, then `failed` with the error saved.
- **No duplicates:** one active job per hand-in file (a unique key on homework, student and submission file). A second hand-in makes a new job and the old one is marked `superseded`.
- **Run AI check** on the marking page makes a new run; earlier runs are kept for audit.
- Skipped (status `skipped`) when the homework has no approved worksheet version, or AI marking is switched off.

**Claiming jobs safely (durable and idempotent)**
- `after()` is only a quick kick-off. It runs within the request's time limit and has no retries, so the scheduled worker is the real engine.
- **Claiming:** a worker takes a job with one atomic database update (`FOR UPDATE SKIP LOCKED`), setting `running` and a lease (`locked_until` = now + 10 minutes). Two workers can never claim the same job.
- **Stale jobs:** a job whose lease has run out goes back to `queued`, counting an attempt (up to 3).
- **Fewer duplicate calls:** each job has an idempotency key (hand-in file + worksheet version + prompt version + model). The AI is only called after a successful claim, and the raw response is saved before it is processed. If saving the result fails after the response is saved, a retry reuses it instead of calling the AI again. Just before each call the job is marked `calling`, with the time and attempt number.
- **Limit:** the AI call itself is not exactly-once. If the process dies after the provider accepts a request but before the response is saved, a retry can call and be charged again (at most a few cents per hand-in). A retry that finds a job left in `calling` logs it as an ambiguous outcome, and the attempt cap (3) bounds the cost. If the provider offers an idempotency mechanism for these calls when building starts, use it. So the guarantee is: never a duplicate result shown, and duplicate charges kept rare, bounded and logged.

**What is sent**
1. A fixed system prompt: "You are checking a Year 5 pupil's maths homework against an answer key. Judge each question. Never guess at unreadable writing: mark it unsure." Rules for accepted forms, working and partial marks.
2. The worksheet PDF and its approved answer key. This part is the same for the whole class, so it is **cached**, which makes the 2nd to 10th students' checks cheaper.
3. The student's hand-in PDF. **Data minimisation:** no name or date of birth in the prompt, only the homework code. A child may still write their name on the sheet, so this reduces identifying data rather than removing it.

**What comes back** (enforced by a JSON schema with structured outputs)
- For each question: number, what the student wrote, verdict (`correct` / `incorrect` / `partly` / `unsure`), marks, a one-sentence comment for the child on the first wrong step, the skill, and the page it is on.
- A suggested total, and up to two "What to practise next" skills.
- The app checks the JSON (question numbers must match the key, marks within limits) before saving it.

**Model and settings**
- The model is a setting (`AI_MARKING_MODEL`), so evals can compare models without code changes. Start the evals with the cheapest model, Claude Haiku 5.5, then Claude Sonnet 5.5, moving up only where it fails. Claude Opus 5.5 runs on a 10 hand-in slice only, to show the best result possible. You pick the cheapest one that meets the targets. Prices and model features are re-checked on the day building starts.
- `@anthropic-ai/sdk` package, adaptive thinking, the server-side refusal fallback switched on, and the prompt version saved with each result.

**Approximate cost per hand-in** (a 3-page worksheet plus 3 pages handed in; list prices as of October 2026, before caching)

| Model | Per hand-in | 2,400 hand-ins a month (300 students × 8) |
|---|---|---|
| Claude Opus 5.5 | about $0.09 | about $210 |
| Claude Sonnet 5.5 | about $0.045 | about $105 |
| Claude Haiku 5.5 | about $0.002 | about $5 |

The first eval run will measure the real token counts and replace these estimates.

### Screens

| Screen | What changes |
|---|---|
| **Settings › Lesson library** (admin) and **Worksheet review** (teachers) | Each homework code shows its worksheet version status. **Draft with AI**, **Upload answer sheet** (admin), an editable question table, **Approve** |
| **Batch page › Homework** | Each handed-in row gets a small badge: *AI checked: 7/10*, *AI unsure on 2*, or *AI check failed* |
| **Marking page (🖊️ Mark)** | New **AI check** panel beside the PDF: one line per question with ✓ / ✗ / ?, what the student wrote, the comment, and **Accept / Edit / Remove**. **Accept all** accepts only ✓ and ✗ lines; ? lines must be decided one by one, and nothing becomes zero marks automatically. The Mark box is pre-filled with the suggested mark. Clicking a line jumps to its page |
| **Save & send** (and **Save & close**, **📤 Send**) | Also saves the approved lines to `homework_question_results`, with `ai_edited` on any the teacher changed |
| **Student › My homework › Marked** | Under the mark and corrected sheet: a short list of questions with ✓ / ✗ and the teacher-approved comments, and **What to practise next** |
| **Family login** | Sees the same as the student, for each child |

The teacher still draws on the PDF as now. Putting the AI's ticks onto the PDF automatically is left for later, because the AI's idea of where a question sits on a photo is not reliable enough yet.

### Evals

Evals are built before the marking screens, so every prompt or model change is measured against the same test set instead of judged by eye.

**The test set** (about 40 hand-ins, kept out of the repo on Drive or your computer)
- Staging has only test data, so teachers make the hand-ins: complete the 21 Year 5 worksheets the way pupils do, with typical mistakes, crossings-out, blank answers and some messy writing.
- Take photos the way families do: tilted, shadowy, two pages in one photo, a few at low light.
- A teacher marks each one into a small file: the correct verdict and marks per question. That is the "right answer" the AI is scored against.
- Later, once the data protection steps are done, add real hand-ins from Prod with names removed.

**The eval script** (`web/scripts/ai-eval/`, run with `npm run eval:marking`)
- Runs the AI check on every test hand-in with a chosen model and prompt version, and prints a score table plus the cost of the run.
- Saves each run, so you can compare prompt v1 with v2, or Haiku with Sonnet.

**Scores and targets for go-live**

| Score | What it means | Target |
|---|---|---|
| Question agreement | AI verdict matches the teacher's | 95% or more |
| False "correct" | AI says correct when the teacher says wrong. The most harmful error | 2% or less |
| Unsure when unreadable | Uses ? instead of guessing on messy work | Every unreadable test case marked ? |
| Mark difference | Suggested mark vs teacher's mark | Within 1 mark on 90% of hand-ins |
| Cost and time | Per hand-in | Recorded for each model |

Every score is also broken down **by question type** (number, fraction, multi-step, diagram) and **by photo quality** (clear, tilted, faint, low light), so a good average can't hide a weak spot. Scores always show counts and denominators (see Rules).

**After launch (live eval):** every **Save & send** records how many AI lines the teacher accepted, edited or removed. Edit and removal rates are tracked by question type and photo quality. A rate above about 10% is a signal to investigate and improve the prompt, not a go-live guarantee on its own.

### Safety and data protection

The AI never speaks to a child directly here: a teacher approves everything first. Children's handwriting still goes to an outside service, so these steps come before Prod.

- **Send the least:** the homework code and the PDFs only. No names, dates of birth, emails or Drive links. Children may write their name on the sheet, so this is data minimisation, not anonymity.
- **Key kept secret:** `ANTHROPIC_API_KEY` (and `VOYAGE_API_KEY`) are server-only secrets (never `NEXT_PUBLIC_`), added on Vercel for Staging first. Prod gets its own keys at go-live.
- **Provider terms:** Anthropic's commercial API terms say API data isn't used to train models by default. Ask Anthropic whether zero data retention is available on your account, and record the answer.
- **Paperwork before Prod:** a short data protection impact assessment (DPIA), one line in the privacy notice ("we use AI to help teachers mark homework; a teacher checks every result"), and a note to parents.
- **Switches:** `AI_MARKING_ENABLED` (on/off) and a monthly spending limit set in the Anthropic Console, so it can be stopped at once without a release.
- **Logged:** every check is saved with its model, prompt version, worksheet version and cost, so any result can be traced.

### Build steps (Part 2)

About 3 coding sessions plus the teachers' eval and testing time. Each step can be tested on Staging before the next.

| # | Step | Main files | You can test | AI skill you learn |
|---|---|---|---|---|
| 0 | Set-up: Anthropic account, API key, spending limit, `npm install @anthropic-ai/sdk` | `web/.env.local`, Vercel Staging env | A "hello" call works | API basics, keys, pricing |
| 1 | Database script | `supabase/migrations/…_ai_marking.sql` | Tables exist; RLS hides checks from students | Storing AI output safely |
| 2 | Answer keys: already done by Part 1; only the worksheet version is wired in | `web/src/lib/ai/answerKey.ts` | Checks use the current approved version | Structured data as the source of truth |
| 3 | Test set and eval script | `web/scripts/ai-eval/` | A score table for Haiku, Sonnet (and Opus on 10) | **Evals**, prompt iteration, measuring cost |
| 4 | AI check job queue after hand-in, with retries | `web/src/lib/ai/checkHandin.ts`, hand-in actions, `pg_cron` job | Hand in on Staging; a check row appears | Vision on handwriting, prompt caching, background work |
| 5 | AI check panel on the marking page; saving approved lines | `batches/[id]/mark/` | Accept, edit, remove, Save & send | Human-in-the-loop design |
| 6 | Feedback on the student's Marked tab; this Help guide updated | `my_homework()`, `/me/homework` | Student and parent see approved feedback | Showing AI output to users |

**Before Prod (go-live gate)**
- [ ] Eval targets met with the chosen model, including by question type
- [ ] Two weeks of a small group of teachers using it on Staging, with false-correct and edit rates reviewed by question type
- [ ] DPIA, privacy notice line and parent note done
- [ ] You say go: the scripts run on Prod, the branch merges into `staging`, then `main`

---

## Rules that apply across all three parts

### 1. What a worksheet version is

- A worksheet version is a **fixed snapshot of the PDF and all its questions together**. Any change at all, whether a new PDF, one corrected answer, a changed mark or a new accepted form, makes a new worksheet version. There is no other kind of change.
- A question version belongs to the worksheet versions that use it (through `worksheet_version_questions`). Questions that didn't change are reused, not copied.
- **Approval is of one worksheet version as a whole** (approved by, when). Approving version 3 says nothing about version 4. Only one version per worksheet is current; approving a new one retires the old one.
- Teachers and admins can approve. A teacher can approve worksheets for a subject and year group they teach (e.g. a Year 5 Maths teacher approves Year 5 Maths worksheets); admins can approve any. Teachers get a new **Worksheet review** page for this, while importing and uploading in the Lesson library stays admin-only.
- An AI check uses the current approved version when the run starts and records it. Fixing a key doesn't change old results; a teacher can rerun to use the fix.

### 2. Which AI run is current

- A **run** is one attempt to check one hand-in file. **Retries** (up to 3) are attempts inside the same run, not new runs.
- Each hand-in's runs are numbered 1, 2, 3. The current run is the **newest run started** for the **newest hand-in file**, not the one that finished last.
- Starting a new run (a teacher's **Run AI check**, or a new hand-in) marks older runs `superseded` straight away.
- A run saves its result only if it is still current at the moment it finishes (a conditional update in the database). A superseded run that finishes late keeps its result for audit but is never shown.
- Once the teacher has saved their review, a new run never overwrites it; the panel says "a newer AI suggestion is available" and the teacher chooses.

### 3. Scores always show counts

- Every eval score is reported as a count and a percentage, with its denominator: "3 of 140 wrong answers marked correct (2.1%)", not "2%".
- False-correct is counted only over answers the teacher marked wrong, so its denominator is much smaller than the total. With about 40 hand-ins of about 10 questions, expect roughly 100 to 150 wrong answers.
- A small set can't prove a low error rate: even 0 errors in 120 only shows the true rate is probably under about 2.5%. So the targets are a minimum bar, and the live pilot adds evidence.
- Every unclear or borderline example stays in the test set. Nothing is removed because it is hard, and examples are labelled before any model is run.

### 4. Who can do what

| Action | Who | Logged |
|---|---|---|
| Switch AI marking on or off for everyone | Admin only | Yes |
| Turn the AI panel off for one homework | That class's teacher, or an admin | Yes: who, when, on or off |
| Approve a worksheet version | An admin, or a teacher of that subject and year group | Yes |
| Review AI suggestions and send | That class's teacher, or an admin | Yes: every run, edit and send |
| Use MCP tools for a student | Only students the person can already reach in the app | Yes: `mcp_audit_log` |

- **App and MCP follow the same rules.** MCP tools run with the signed-in person's own Supabase session, so the teacher login RLS rules (own batches' current students only) apply automatically. MCP never uses the server's full-rights connection for reading students.
- Where the full-rights connection is needed (e.g. saving a pack to Drive), access is checked first through the same database function the app uses, as `studentHomeworkFolder` does today.
- A test proves it: a teacher account must fail to reach a student outside their batches through the app **and** through MCP.

---

## Costs

Rough monthly AI fees at **300 students**, each handing in 8 library worksheets and getting 1 revision pack a month. List prices as of 30 October 2026, before prompt-caching savings; the first eval runs will measure real numbers.

| Item | Claude Opus 5.5 | Claude Sonnet 5.5 | Claude Haiku 5.5 |
|---|---|---|---|
| Part 2: AI marking, 2,400 hand-ins (about $0.09 / $0.045 / $0.002 each) | $210 | $105 | $5 |
| Part 3: revision packs, 300 packs (about $0.20 / $0.10 / $0.01 each) | $60 | $30 | $3 |
| Part 1: embeddings for new questions and searches (Voyage `voyage-4`, $0.06 per million tokens, 200 million free) | $0 | $0 | $0 |
| **Monthly total** | **about $270** | **about $135** | **about $8** |

**One-off costs**
- Question bank for all 285 Year 5 worksheets: about $25 with Opus 5.5, $12 with Sonnet 5.5. Embedding them uses well under 1 million tokens, inside Voyage's free allowance.
- Evals while building: allow about $50 in total across all three parts (less, since evals start with the cheapest model).

**Costs that don't change or may apply**
- Supabase and pgvector: included in your current plan; the question bank is a few MB.
- Vercel: same as now. The retry schedule uses Supabase `pg_cron`, so Vercel Pro isn't needed for that. If you're on the free Hobby plan, the 60-second limit per request may still be too short for some AI checks, and Pro is $20 a month.
- MCP server: runs inside the existing app, so $0. Each teacher using it from Claude Desktop needs their own paid Claude plan.
- Set a monthly spending limit in the Anthropic Console (for example $150) so the bill can't run away.

Sources: model prices from Anthropic's price list (October 2026); embedding prices from [Voyage AI pricing](https://docs.voyageai.com/docs/pricing).

---

## Combined timeline

The coding is about 6 to 8 sessions with me. The calendar time depends mostly on how quickly teachers make, mark and test: a few evenings of their time makes it 2 to 3 weeks, otherwise about 4.

| Stage | Coding (me) | People (you and teachers) | Done when |
|---|---|---|---|
| 1. Question bank foundation | Versioned tables, extraction, embeddings, search eval | Approve 5 pilot worksheets, then the other 16 | 21 worksheets approved; search eval at 18 of 20 |
| 2. Revision pack pilot | Retrieval baseline vs vector search; conservative "possible areas to practise"; single-student pack flow in the app with preview; local developer-only MCP server | Make and rate 15 test packs; start the 40 test hand-ins | 13 of 15 packs rated good; retrieval choice made from the test |
| 3. Marking evals before UI | Eval script, AI check job queue, scoring by question type and photo quality | Finish the test hand-ins, including hard and unreadable ones; you pick the model | Targets met, including by question type |
| 4. Suggestion-only marking pilot | Marking panel, every run saved with its worksheet version | A small group of teachers review every question on Staging | False-correct and edit rates reviewed |
| 5. Student feedback and wider access | Marked tab feedback; packs switch to per-question weak skills | DPIA, privacy notice, parent note | Quality and data protection gates met; you say go |
| 6. Staff MCP server | Staff-only remote MCP server (OAuth resource server) with one or two proven actions; class summaries later | Try it from Claude Desktop; review the MCP audit log | Shown safe and useful |

Doing Part 3 before Part 2 gives teachers a useful tool early and gives the test hand-ins for Part 2 more time to be made. The trade-off: revision packs aim at weak lessons rather than weak questions until Part 2 lands.

---

## My defaults and open questions

**Defaults (tell me if any are wrong)**
1. Only Lesson library homework is checked; other homework is unchanged.
2. Students see AI feedback only after a teacher sends it, never the raw check.
3. The class's teacher or an admin can turn the panel off for a homework and mark as today; the change is logged.
4. Comments are written to the child: short, kind, about the first wrong step, never the full answer.
5. One current check per hand-in; a new hand-in supersedes it.
6. The model is chosen from the eval results; the evals start with the cheapest model.

**Open questions**
- Do the Year 5 worksheets have answer sheets already? If yes, extraction is quicker and more accurate.
- Is every question worth 1 mark, or do some carry more (e.g. 2 marks for working)?
- Which teachers can make the 40 test hand-ins, and when?
- Do you already have an Anthropic API account? A Voyage AI account is also needed for Part 1.
