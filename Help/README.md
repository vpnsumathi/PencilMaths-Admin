# PencilMaths-Admin — Help guides

Start here. The guides are numbered in reading order.

| # | Guide | Read it for |
|---|---|---|
| 01 | [Project guide](01-project-guide.md) | The main living guide: what the project is, setup on a new computer, everyday workflow, Git, login page, design system, decisions, roadmap, change log |
| 02 | [Database (Supabase)](02-database-supabase.md) | What each database script does and what every table is for |
| 03 | [Core admin screens](03-core-admin-screens.md) | Staff roles, Subjects and curriculum, Teachers, Batches, Students, the analytics dashboard, deploying to Vercel, shared building blocks |
| 04 | [Enquiries](04-enquiries.md) | Leads: stages, history, convert to student |
| 05 | [Google Drive: setup](05-gdrive-setup.md) | Google Cloud steps, secrets (local and Vercel), checklist, connection test |
| 06 | [Google Drive: code](06-gdrive-code.md) | How `lib/google/drive.ts` and the test page work |
| 07 | [Google Drive: student folders](07-gdrive-student-folders.md) | A Drive folder for every student (Phase 3) |
| 08 | [Homework hand-in link](08-homework-handin-link.md) | The WhatsApp link families use to upload homework into Drive (Phase 4) |
| 09 | [Setting and marking homework](09-homework-marking.md) | Set homework, see submissions, enter marks (Phase 5) |
| 10 | [Testing guide](10-testing-guide.md) | How to test the app |
| 12 | [Student login](12-student-login.md) | Student sign-in, dashboard, homework and hand-in for students |
| 13 | [Staging and Production](13-staging-and-production.md) | The two environments, daily routine on `staging`, going live, Vercel settings, admin passwords |
| 14 | [Lesson planner](14-lesson-planner.md) | Lesson library (import the term plan, upload worksheets), the batch page Term/Module lesson plan, sending Hw-1/2/3, corrected sheets, **Lesson Tracker** (a date for every class, Lesson plan with dates, Excel download) |
| 15 | [Teacher login](15-teacher-login.md) | Inviting teachers, what a teacher sees (their own batches and students only), the database rules behind it |
| 16 | [Settings and Bulk import](16-bulk-import.md) | The Settings menu (Staff moved there), importing students, batches, teachers and class times from a spreadsheet, the standalone script |
| 20 | [Automation testing](20-automation-testing.md) | The automated tests in the `Automation Testing` folder: what they check, running them on GitHub before every go-live, reading a failure, adding a test |
| 21 | [Google Classroom link and attendance](21-class-link-attendance.md) | Each batch's Google Classroom class (a pasted link, or made from the app with **Create Google Classroom**, which also invites the teacher), Join class and portal check-ins, the attendance register, the Attendance page and the student card, the Class Schedule (staff, and each teacher's own), checking in from Google Meet and the teacher's join (section 15), setup and testing |
| 22 | [Class notes and documents](22-class-notes.md) | Notes, documents and links on a batch (optionally for one lesson plan topic), for the whole batch, chosen students or one student (personal notes on the student page), the students' Class Notes/Documents tab, where the files go in Drive, the database rules |
| 24 | [Extra classes](24-extra-classes.md) | One-off classes such as catch-ups for one or more students: booking with the clash check, the class page, register and Meet room, the Extra classes page (filters, Needs attention, History, CSV), what teachers, students and families see, testing on Staging |
| 26 | [Homework Tracker](26-homework-tracker.md) | Admins and office staff pick Year, Batch and Student to review every homework: the batch grid (students × homework, a tab per term), a student's history with tiles, rates and Needs action (one school year at a time), homework never given, and Upcoming homework from the Lesson Tracker (including homework never sent) |
| 28 | [Dashboard](28-dashboard.md) | The landing page (rebuilt 20 Nov 2026): the Today band (classes today, timeline, Attendance not taken, Live now, Next up), This week tiles with 6-week trends, Needs you (the 5 most urgent groups, chips by area), At a glance, what a teacher sees, how each number is counted, and its speed on 5 school years of test data |
| 29 | [Messages](29-messages.md) | Private messages between the office and each student (built 20 Nov 2026): sending to one student, a batch, a year group or everyone, the inbox (Needs reply, All, Sent to groups), the conversation and the student page card, what students and family logins see and how they reply privately, unread numbers, the database rules, testing on Staging |

## Process Improvement / Optimization

Reviews of how fast, safe and simple the app is, with the findings and the fixes to make. Each guide has a status line under every finding saying what has been built since, and the change log in `01-project-guide.md` records when each fix was built.

| # | Guide | Read it for |
|---|---|---|
| 17 | [Architecture review](17-architecture-review.md) | The 3 Nov 2026 review of how the app is built (findings F1–F24), what has been fixed since, and what to do next |
| 18 | [Database performance review](18-database-performance-review.md) | The 5 Nov 2026 check of all migration scripts (findings D1–D8): slow access rules for staff, missing indexes, the batch list view, the batch page's 1,000-row limit, timings before and after, and good practice for new scripts. D1–D4 built on 6 Nov as `20261106000001_faster_database.sql` |
| 19 | [Page speed review](19-page-speed-review.md) | The 3 Nov 2026 check of how fast pages feel (findings P1–P9): loading skeletons, fewer login checks, queries side by side, the dashboard, Vercel and Supabase regions, what not to do, and what has been done since |
| 23 | [Full engineering audit](23-engineering-audit.md) | The 11 Nov 2026 audit of the whole codebase (findings E1–E14): where every earlier finding (F, D, P) stands today, library security updates, the hand-in link and teacher checks the database doesn't make yet, the 1,000-row limit in numbers, backups, the GitHub test run, and a suggested order of work |
| 25 | [Google Meet join and attendance: audit and plan](25-meet-attendance-audit.md) | The 19 Nov 2026 audit of Join class, Meet rooms, the live In Meet checks, matching people in the call and saving attendance (findings A1–A16, with timings on 4 years of test data), and the plan for taking Checked in from Google Meet instead of the button press, with teachers included (built 19 Nov, guide 21 section 15) |
| 27 | [Homework Tracker: speed audit](27-homework-tracker-speed-audit.md) | The 19 Nov 2026 check, on 5 school years of test data, of whether the Homework Tracker slows the app or is slow to load and draw (findings H1–H8): a student's history and long-running batches grew without limit (5–8 MB pages), the page sent its tables twice, two steps read every homework; all fixed (one school year at a time, grid and table sent as data), with timings before and after |
| 31 | [Comprehensive engineering audit](31-comprehensive-engineering-audit-2026-11-23.md) | A second read-only audit of 23 Nov 2026 (findings A-01 to A-12): Drive separation between Staging and Production, teacher writes the database should check, migration drift, lists without paging, Meet room access, tests in the GitHub workflow. Mapped to guide 32 in its section 12 |
| 32 | [Full-app engineering audit](32-engineering-audit-full-app.md) | The 23 Nov 2026 audit of the whole app (findings R1–R31, score 6.5/10): a plain summary for the owner, scorecard, over-engineering (keep / simplify / remove / redesign), security, reliability, performance, the recommended design, a six-phase plan and engineering standards. Shared doc: https://claude.ai/artifact/1TYN84MeS2YHtDqw1X18MM |

## AI

Plans and guides for AI features, kept in `Help/AI/`. AI database scripts are kept in `supabase/migrations/AI/` (run them in date order together with the other scripts).

| # | Guide | Read it for |
|---|---|---|
| AI-01 | [AI plan: marking and revision pack builder](AI/01-ai-plan.md) | The plan agreed on 3 Nov 2026 (saved here 10 Nov): question bank with embeddings (Part 1), revision pack builder with RAG, tool use and an MCP server (Part 3), AI first-pass marking checked by teachers (Part 2). Versioning, run and permission rules, evals, costs and the six build stages |
| AI-02 | [Question bank](AI/02-question-bank.md) | Stage 1 step 1 (10 Nov 2026; run on Staging): worksheet versions with questions and answers, approval by admins or teachers of that subject and year, frozen approved versions, keyword search as the retrieval baseline, the functions the app will call, and how to run it |
| AI-03 | [Skill list](AI/03-skill-list.md) | Stage 1 step 2a (8 Dec 2026; run on Staging): a fixed list of skills per subject and year group, started from the Lesson library's lesson names, a main skill plus up to 3 extra skills per question, retiring instead of deleting, who may change it, the Skill list page, and the AI read log for the next step |
| AI-04 | [Read with AI](AI/04-read-with-ai.md) | Stage 1 step 2b (8 Dec 2026): Google Gemini (free tier) reads a blank worksheet PDF into draft questions with answers, marks and skills from the skill list; the checks before saving; settings (GEMINI_API_KEY); `npm run ai:read` to try it on your computer with an answer check |
| AI-05 | [Question bank and Worksheet review](AI/05-worksheet-review.md) | Stage 1 step 2c (8 Dec 2026): the Question bank list and the Worksheet review page (PDF beside the questions): Read with AI, check and edit each question with main and extra skills, save, approve, discard; who can do what; how to check it |
| AI-06 | [AI accuracy and search test](AI/06-accuracy-and-search.md) | Stage 1 step 3 (8 Dec 2026): the AI accuracy page (what the AI wrote vs what was approved, by field and question type), the Search the bank page (keyword search), and `npm run search:test` (20 teacher searches, top 5, target 18 of 20) that decides whether embeddings are needed |
| AI-07 | [Possible areas to practise](AI/07-practice-areas.md) | Part 3 step 1 (8 Dec 2026): on the student page, lessons where corrected homework in the last 6 weeks was below 70% (at least 2 corrected), with the evidence; missing or uncorrected homework never counts; the skills and bank questions a revision pack could use |
| AI-08 | [Make revision pack](AI/08-revision-packs.md) | Part 3 step 2 (8 Dec 2026): tick areas on the student page, check the unseen bank questions picked (easiest first), make a PDF with an answer page, saved in the student's Drive folder; no AI. Section 9: students download their packs, answers once staff show them. Section 10: AI tips per area, checked by staff |
| AI-09 | [Build with AI](AI/09-build-with-ai.md) | 8 Dec 2026: on an approved worksheet, the AI writes new practice questions like it into a separate Extra practice (AI) set, checked and approved in the same editor; revision packs can use them |
| AI-10 | [8 Dec 2026: day guide and audit](AI/10-day-guide-and-audit-2026-12-08.md) | Everything built on 8 Dec in one page: the order to run the 7 AI scripts on Staging, an end-to-end test walk-through, audit findings (run-order guards, double-press buttons, PDF size check fixed) and long-term flags (script tracking, Vercel time limit, Gemini free tier, uncommitted work) |
| AI-11 | [Report a problem with a question](AI/11-report-a-problem.md) | 9 Dec 2026: staff, teachers and students report a wrong or unclear question (worksheet page, pack page, student Revision Packs tab); reported questions are left out of new packs until a reviewer fixes it (closes by itself on approval), marks it Not a problem, or keeps it out of packs; no AI |
| AI-12 | [AI first-pass marking](AI/12-ai-marking.md) | 9 Dec 2026 (AI plan Part 2, Gemini for testing, staff-made test hand-ins on Staging only): after a Lesson library hand-in the AI checks each question against the approved key; the teacher decides, edits or hides each line on the marking page and Save & send shows the checked lines to the student; evals with `npm run eval:marking` |

## The homework feature end to end

```
04 Enquiries ──► 07 Drive folder ──► 08 Hand-in link ──► 09 Marking
 (lead → student)  (per student)       (family uploads)    (staff mark, family sees result)
          set up once: 05 Google Drive setup · 06 Drive code
```

## Conventions

- **Names:** `NN-topic.md`, lower case with hyphens, no spaces, so they sort in reading order and link cleanly.
- **New guide:** take the next number, add a row to the right table above (reviews and optimization work go under **Process Improvement / Optimization**), and add a change log entry in `01-project-guide.md`.
- **Edit with care:** guides are only changed when asked; commit them with the change they describe.
