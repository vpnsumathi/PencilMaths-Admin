# 32 · PencilMaths Admin — Full-App Engineering Audit (Nov 2026)

23 Nov 2026 · Prepared for Pencil Maths · Shared doc: https://claude.ai/artifact/1TYN84MeS2YHtDqw1X18MM

## For the owner, in plain words

**The app is soundly built for a small tutoring centre and does not need a rewrite. Its main weakness is not bad code but too much of it: features have grown faster than they have been tested and tidied.**

What is good: every database table has access rules, all 1,188 automatic database checks pass, the app's type check, lint, 132 unit tests and production build all pass, and there are no known security holes in the libraries it uses in production.

What needs fixing before you rely on it with real families:

1. **A teacher can attach any file or web link to their own students' homework or class notes**, including another family's hand-in photo or a fake login page. I proved this on a test copy of the database. (R1)
2. **Google Meet rooms are open to anyone who has the link, at any time**, and a student who has joined once can keep and share that link. For a children's class this is a safeguarding question you should decide on. (R2)
3. **The batch page can silently stop showing the newest hand-ins** once a batch has about 1,000 files, because of a Supabase row limit. (R3)
4. **Database scripts are pasted into Production by hand**, 10 are waiting, and the app has 50-odd hidden "if the script hasn't been run yet" workarounds that can hide a missed script. (R4)
5. A signed-in session can change the account's password without knowing the old one, the Staging "fresh start" script has no technical guard against being run on Production, and nothing alerts you when something fails. (R5, R9, R7)

What should be simpler: the Meet check-in feature runs from six different places, there are three separate lesson-plan systems, and dates and times are worked out by several near-identical helpers. Removing and merging these will make future changes safer than adding more.

Overall score: **6.5 out of 10**. The core admin work (students, batches, homework, hand-ins, marking) is close to ready. The newer features from 17 to 22 November are not tested on Staging yet, and several findings sit in that draft work.

Nothing was changed: no code, no database, no Production. Implementation only after you say which items to do.

## Progress

**23 Nov 2026: R1, R3, R5 and R6 built for Staging** (in the folder, not committed, not yet tried on Staging). R4 (tracked migrations) and R7 (alerts) wait until the Production date is set.

| Finding | What changed | Files |
| --- | --- | --- |
| R1 Teachers attaching any file | The server writes a receipt for each Drive file it uploads or checks for a teacher. The database now refuses a teacher's Drive file row (corrected sheet, homework sheet, class note) without a receipt, and for a corrected sheet the receipt must be for that student. It rebuilds the file's web address from the Drive id, and a corrected sheet can't be a web link. Lesson library worksheets still go out when a teacher completes a lesson. Staff are not affected. Homework and class-note links teachers paste stay allowed. | `supabase/migrations/20261126000001_teacher_files_checked.sql` (new), `web/src/lib/driveReceipts.ts` (new), `lib/homework/corrections.ts`, `lib/homework/sheets.ts`, `batches/notesActions.ts`; tests 82 (new), 20, 90 |
| R3 Lists cut at 1,000 rows | The batch page's hand-ins, corrected sheets, homework files and unsent marked sheets, and the Students and Enquiries lists, are read in pages of 1,000 until all rows are in (up to 20,000; past that the page says so). Nothing looks different. | `web/src/lib/supabase/fetchAll.ts` (new, with unit tests), `batches/HomeworkSection.tsx`, `students/page.tsx`, `enquiries/page.tsx` |
| R5 Password change without the old one | `/reset-password` needs no old password only in the hour after an invite or "Forgot password" link. Otherwise it asks for the current password, with a Sign out button for anyone who has forgotten it. | `web/src/lib/emailLink.ts` (new, with unit tests), `reset-password/page.tsx`, `actions.ts`, `components/AuthCard.module.css` |
| R6 Security headers | Every page and file now has: no framing by other sites, `Referrer-Policy`, `X-Content-Type-Options`, `Permissions-Policy` (camera for the app itself only) and content rules in report-only mode. | `web/next.config.ts` |

**23 Nov 2026, later: R14 built for Staging.** The read-only check (`r14-batches-on-topics.sql`) returned 0, so curriculum topics are retired. Any open batch without a Lesson library plan would show "No plan yet" rather than break:

| Finding | What changed | Files |
| --- | --- | --- |
| R14 Two lesson-plan systems | Every class's lesson plan is now the Lesson library. The batch page's topics list, Start/Undo/Complete topic, the topic choice on class notes and the Subjects page's curriculum screens are gone; a batch with no Lesson library plan shows "No plan yet" with a link to import one. New batches no longer get topics. The Batches list's "Lesson plan" column now counts Lesson library lessons done, and the student's "Topic now" shows the lesson their class is on: both used to read the old topics, which classes on the Lesson library never moved on, so they showed the wrong thing. Old topics, and the topic on old homework and notes, are kept read-only. | `supabase/migrations/20261127000001_retire_curriculum_topics.sql` (new), `batches/[id]/page.tsx`, `batches/page.tsx`, `batches/actions.ts`, `batches/ClassNotesSection.tsx`, `batches/new/page.tsx`, `subjects/page.tsx`, `subjects/actions.ts`, `lib/classNotes.ts`; tests 83 (new), 10, 50, 60, 80, fixtures |

**Please delete** (the folder tool can't delete): `web/src/app/(portal)/batches/CompleteTopic.tsx` and the folder `web/src/app/(portal)/subjects/[id]`. Both are emptied out for now, so the app builds either way.

To try R14 on Staging: run `20261127000001_retire_curriculum_topics.sql` after `20261126000001_teacher_files_checked.sql`. Then open a batch (Lesson plan shows the Lesson library), the Batches list (Lesson plan column shows lessons done), and a student login's home page (Topic now shows the current lesson). Production: after `20261126000001_teacher_files_checked.sql`.

Checked on a copy: type check, lint, 142 unit tests, the build and all 1,206 database checks pass; the new script runs twice safely; the headers were read from the built app, and the sign-in page showed no content-rule warnings. The fresh start script now also clears the receipts.

**24 Nov 2026: R11 marks and pen marks checked by the database.** You chose a maximum of 100 marks.

| Finding | What changed | Files |
| --- | --- | --- |
| R11 Marks above the maximum, any JSON as pen marks | For every login: a homework's maximum is at most 100; a mark (and an unsent mark) is from 0 to the maximum, or to 100 with no maximum; the maximum can't be lowered below a mark already given; pen marks must have the marking page's shape (at most 20,000 marks, 2 MB). The forms and server checks stop at 100 too. Rows saved earlier are left as they are; Help/09 section 8 has a query that lists any that break the rules. | `supabase/migrations/20261128000001_mark_checks.sql` (new), `lib/options.ts` (MAX_MARK), `batches/actions.ts`, `batches/HomeworkSection.tsx`, `batches/CompleteLesson.tsx`, `batches/[id]/mark/actions.ts`, `batches/[id]/mark/Marker.tsx`; test 84 (new, 19 checks); tests 60, 76, 77 now save empty pen marks in the real shape |

To try R11 on Staging: run the Help/09 section 8 query, then `20261128000001_mark_checks.sql` (after `20261127000001`). Then mark a homework as a teacher (full marks, a half mark, a pen-marked sheet) and set a homework out of 100. Checked on a copy: type check, lint, build, 146 unit tests and all 1,225 database checks pass; the script runs twice safely.

**24 Nov 2026: "Simplify" items from the over-engineering report (section 5).** No database script; app files only.

| Item | What changed | Files |
| --- | --- | --- |
| R13 Meet check-in from six places | Kept: the live view (pages showing a class that is on now), the nightly check and Refresh from Meet. Removed: the catch-up after dashboards, the Attendance page and the student login, the student login's own check, and the server's in-memory caches (`recent`, `finals`, `running`). The saved check row (final, checked time) already decides whether Google is asked again, so nothing changes for users; finished classes nobody looked at are now checked only by the nightly run. | `lib/meetCheck.ts`, `attendance/page.tsx`, `class-schedule/page.tsx`, `class-schedule/TeacherSchedule.tsx`, `_dashboard/Today.tsx`, `(student)/me/page.tsx`; guide 21 section 15 |
| R17 UK time helpers | One file, `lib/ukTime.ts`: `ukNow`, `ukDate`, `ukTime24`, `ukClock`, `ukMoment`. Removed the copies: `todayInUk` (options), `ukTime24` and `formatClock` (format), `ukNow`/`ukClock`/`ukStamp`/`ukMoment` (liveClass), `ukClock24`/`ukClock`/`ukDate` (extraClasses), `ukDateOf`/`ukClockOf` (student home). The class window stays as a constant in `lib/classLink.ts` (pages need it without a database call); a new unit test pins it to the same 15/60/10 that database test 65 pins for `class_window()`, so the two can't drift. | `lib/ukTime.ts` and `lib/ukTime.test.ts` (new), about 45 files changed imports only |
| R21 Two pollers | One `useAutoRefresh` hook in `components/AutoRefresh.tsx`; the Class Schedule's `LiveRefresh` uses it (same 30 seconds, same Refresh button). | `components/AutoRefresh.tsx`, `class-schedule/LiveRefresh.tsx` |
| R16 Generated database types | Not done yet: it needs the type generator run against a database. See the note below. | — |
| Narrative comments | Not done as a sweep: trimmed only in the files changed here (the check-in header). | — |

Checked on a copy: type check, lint, the build and 146 unit tests pass (4 new). No SQL changed, so the database checks were not re-run (all 1,206 passed after R14).

**R16 next step:** on your computer, in `web`, run `npx supabase gen types typescript --project-id <Staging project id> > src/lib/database.types.ts` (it asks you to sign in to Supabase once). Then the hand-written shapes can be replaced with the generated ones.

**To try R1, R3, R5, R6 on Staging:**
1. Run `20261126000001_teacher_files_checked.sql` in the Staging SQL editor (any order with the app deploy). Production: after `20261125000001_lesson_library_delete.sql`.
2. Signed in as a teacher: set homework with a file, upload a corrected sheet, mark a sheet in the browser and Send it, add a class note with a file, complete a lesson that has a library worksheet. Each should work as before.
3. Signed in as staff, open `/reset-password`: it asks for your current password. Then use Forgot password on the sign-in page: the email link lets you choose one without it.
4. In the browser's developer tools (Console), use a few pages and look for "Content-Security-Policy-Report-Only" warnings. Send me any, and once there are none, the rules can be switched on.

## 1. Executive summary and method

The application is a server-rendered Next.js 15 app on Vercel over a Supabase Postgres database, with Google Drive, Classroom and Meet reached from the server with one owner refresh token. The architecture fits the problem; the risk is accumulated feature complexity, a few authorization gaps where the database trusts teachers too much, and a manual release process.

| Area | Honest assessment |
| --- | --- |
| Architecture | Appropriate and consistent: server components, server actions, RLS, no client-side data layer. Business rules are split between large SQL functions and TypeScript models. |
| Code quality | Strict TypeScript with zero `any`, clean lint. But 200-plus type casts (no generated types), several 500-line files, duplicated time helpers, and very long narrative comments. |
| Reliability | Good patterns in the hand-in and Classroom flows (idempotent, clean-up on failure). Weak spots: silent row caps, manual migrations with in-app fallbacks, no alerting. |
| Security | No confirmed critical hole. One high-severity insider issue (R1), an open-by-design Meet room (R2), missing headers, password change without re-authentication. |
| Maintainability | Well documented in Help, 1,188 database checks. Three lesson-plan systems and a six-trigger Meet sync raise the cost of every change. |
| Over-engineering | Moderate. Few dependencies and no needless frameworks, but some features are built far beyond what a small centre needs (Meet check-in, teacher join minutes). |
| Production readiness | Core admin: ready after R1, R3, R5, R9 and a tracked migration routine. 17 to 22 Nov features: not ready until tested on Staging. |

### What was executed and what was only read

Everything ran on an isolated copy in my own workspace. Nothing ran on your computer, Staging, Production or Google.

| Check | How | Result |
| --- | --- | --- |
| Install from lock file | `npm ci` (Node 22) | OK |
| Type check | `npx tsc --noEmit` | Pass, 0 errors |
| Lint | `npm run lint` | Pass, 0 warnings |
| Unit tests | `npm test` | 132 of 132 pass |
| Production build | `npm run build` with placeholder settings | Pass. Largest page `/batches/[id]/mark` 341 kB (PDF viewer); shared JS 137 kB |
| Library advisories | `npm audit --omit=dev` | 0 in production libraries; 6 moderate in lint tooling only |
| Database suite | `run-database-tests.sh` on local Postgres 16, 43 migrations + seed | 1,188 of 1,188 pass |
| Permission probe | 19 extra checks I wrote, run as teacher, office, student, family, anonymous | Confirmed R1 and R11; confirmed date of birth and hand-in code are hidden from teachers |
| Schema inspection | Catalog queries on the built database | 45 tables, all with RLS; 84 policies; 201 functions, 107 security definer, all with a fixed search path |

**Not executed:** anything against the real Supabase projects, Google APIs or Vercel settings; browser or end-to-end tests; load tests. **Not seen:** two route files nested too deep for the folder tool (`batches/[id]/lesson-tracker/excel/route.ts`, `me/homework/file/[id]/route.ts`), the AI migration folder, `.env.local` (left alone on purpose), and git history (no git access on the device), so which files are committed is not verified.

Finding IDs here are R1 to R29. Earlier IDs (F from guide 17, D from 18, P from 19, E from 23, A from 25, H from 27) are cross-referenced where they overlap. "Draft" marks findings in the uncommitted 17 to 22 November work.

## 2. Architecture assessment

The app is one Next.js project with no separate API server, no client-side database access and no state library. That is the right shape for this size. The one structural concern is the server's secret key: it is now used in 14 files, so for Meet, Classroom, notes and hand-ins the access check lives in app code, not in the database.

```text
 Office / admin        Teachers          Students and families
        \                 |                  /
         +----------- browser (HTTPS) -----+
                          |
        Next.js app on Vercel (one project)
        middleware: session refresh + sign-in gate
        pages, server actions, route handlers
        nightly cron 23:30 UTC (Meet check-in)
           |                 |                      |
   Supabase as the     Supabase secret key     Google APIs, one owner
   signed-in person    (14 files: Meet,        refresh token: Drive,
   (RLS on 45 tables)  Classroom, notes,       Classroom, Meet
                       hand-ins)
           \_________ Supabase Postgres _________/
```

(The shared doc has the same picture as a drawn diagram.)

Every browser request passes the middleware (session refresh, sign-in gate), then a page or action that checks the viewer and queries Supabase as that person. Google is only ever called from the server.

### Verified stack

| Part | Version or detail | Source |
| --- | --- | --- |
| Next.js | 15.5.29, App Router, Turbopack build | `web/package.json` |
| React | 19.1.0 | `web/package.json` |
| Supabase | `@supabase/ssr` 0.12.7, `supabase-js` 2.117.2; publishable key + secret key | `web/package.json`, `lib/supabase/*` |
| Other runtime libraries | `pdf-lib`, `pdfjs-dist` 6.5, `write-excel-file`, `server-only` (9 in total) | `web/package.json` |
| TypeScript | strict mode, 0 uses of `any` | `web/tsconfig.json` |
| Database | 43 migrations (8,556 lines of SQL), 45 tables, 4 views (all `security_invoker`), 201 functions | `supabase/migrations`, catalog |
| Scheduled job | 1 Vercel cron, nightly 23:30 UTC | `web/vercel.json` |
| Settings read by code | `NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`, `NEXT_PUBLIC_SITE_URL`, `SUPABASE_SECRET_KEY`, `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET`, `GOOGLE_REFRESH_TOKEN`, `CRON_SECRET` | grep of `process.env` |
| Code size | 242 TypeScript files, about 22,000 lines plus 1,100 lines of unit tests; 48 client components, 30 server action files, 9 route handlers | file count |

Secrets are only read in files marked `server-only`; no secret name starts with `NEXT_PUBLIC_`. `.env*` is git-ignored in `web/.gitignore`. I did not open `.env.local`.

### Is the architecture appropriate?

Yes. Server components plus server actions plus RLS is the most direct Next.js and Supabase design, and it is used consistently. No circular dependencies, repositories, factories or custom frameworks were found. What does not fit the size is where logic lives: some features compute the same result in a large SQL function and again in a TypeScript model (section 5).

## 3. Engineering scorecard

Overall **6.5 / 10**, down from 7 on 11 November (guide 23): no new critical faults, but more work is waiting untested: six feature sets built 17 to 22 November have not been tried on Staging.

| Category | Score | Why |
| --- | --- | --- |
| Architecture | 7 | Right shape for the size and used consistently. Loses points for logic split between SQL and TypeScript and the growing use of the secret key. |
| Code clarity | 6 | Readable names and explanations, strict types. But 202 `as` casts, 34 `as unknown as`, two `ukClock` functions, files of 500+ lines, and comments that often outweigh the code. |
| Reliability | 6 | Hand-in and Classroom flows recover well. Silent 1,000-row caps (R3), hand-run migrations with hidden fallbacks (R4), nothing alerts on failure (R7). |
| Effectiveness | 7 | Features do what the guides describe and the tests check the rules. Some features solve more than was asked (teacher join minutes, six Meet sync triggers). |
| Simplicity | 5 | Few libraries and no needless layers, but three lesson-plan systems, 53 "script not run yet" branches and a 1,124-line migration for extra classes. |
| Security | 6 | RLS everywhere, secrets server-only, hand-in hole (E2) closed. Teacher file injection (R1), open Meet rooms (R2), no headers (R6), password change without re-auth (R5). |
| Maintainability | 6 | Excellent Help guides and 1,188 database checks. Hand-written types for SQL results and duplicated rules make changes risky. |
| Next.js usage | 7 | Server components, server actions, `after()`, loading and error files used well. Some side effects in GET routes and page renders; one form drives state with effects. |
| Database design | 7 | Good keys, constraints, fast policy pattern (D1 done), security-definer functions all pin `search_path`. Polymorphic `file_links` without foreign keys; marks not checked against the maximum. |
| Google integrations | 7 | Token caching, timeouts, one safe retry, idempotent Classroom setup, Drive folder ids saved. Meet room policy (R2) and heavy Meet polling. |
| Testing | 7 | Strong database suite, 132 unit tests. No browser tests, and CI is not proven to run (R12). |
| Deployment and operations | 4 | Manual SQL to Production, 10 scripts waiting, backups and region unverified, no monitoring, destructive script without a guard. |

## 4. Detailed findings

No finding is Critical: I found no way for an outsider or a family to reach another family's data. Four are High. Verified = reproduced or read in code; Suspected = strong evidence but not reproduced; Check = needs a look at a live setting. Effort: S under half a day, M one to two days, L more.

| ID | Severity | Finding and where | Evidence | Recommended fix | Effort | Kind | Earlier ID / Draft |
| --- | --- | --- | --- | --- | --- | --- | --- |
| R1 | High | A teacher can add any Google Drive file id or any web link as a corrected sheet for their own student, and any Drive id as a class note. The student's download route then fetches that file with the app's Drive key. So one family can be shown another family's hand-in, or a fake login page. `file_links` and `class_notes` teacher insert policies; `my_homework_file()` | Verified: probe inserted Lee's hand-in id as Sam's correction, and an `https://evil.example` link; both accepted | Take direct INSERT on `file_links` and `class_notes` away from teachers. Record corrections and notes only through server actions that first check the Drive file sits in that student's or batch's folder (the check `checkMarkedFile` already does). Add a database test | M | Functional, security | E3, F17 |
| R2 | High | Meet rooms are created OPEN and kept permanently. Anyone with the link joins without knocking, at any hour. Students are redirected to the raw `meet.google.com` address, so they can keep and share it. `lib/google/meet.ts:14`, `lib/meetRoom.ts` | Verified in code; Google behaviour per the code note "tested on Staging 14 Nov" | Decide the safeguarding rule. Options: TRUSTED with the teacher as co-host who admits students; or recreate rooms each term and after any leak. Document the choice in guide 21 | S to M | Functional, safeguarding | A-series (guide 25) |
| R3 | High | Batch page reads every hand-in and corrected sheet for every homework the batch ever had, oldest first, with no limit. Supabase returns at most 1,000 rows, so the newest files silently disappear. Students and Enquiries lists are also unbounded. `batches/HomeworkSection.tsx:48-63`, `students/page.tsx:22`, `enquiries/page.tsx:19` | Verified in code | Load files only for the homework shown (latest open sheet, others on demand), newest first; add a range to lists and say when more exist | S | Functional | D6, E4, F2. Draft (touched 20 Nov) |
| R4 | High | Database changes are pasted into the Production SQL editor by hand, with no record of what ran. 10 scripts wait in strict order. The app hides missing scripts with 53 "not run yet" fallbacks, so a skipped script shows as an empty feature, not an error | Verified in code and project notes | Adopt Supabase CLI migrations (`supabase db push`) or at least a `schema_migrations` table filled by each script and checked by a go-live query. Then remove the fallbacks (R15) | M | Structural | F6, E12 |
| R5 | Medium | `/reset-password` lets any signed-in session set a new password without the old one or a fresh email link. `app/reset-password/actions.ts` | Verified in code | Only allow it straight after an invite or recovery link (check the session's `amr` claim for `otp`/`recovery`), otherwise ask for the current password as `/me/password` already does | S | Functional, security | E7 |
| R6 | Medium | No security headers: no `frame-ancestors`, `X-Frame-Options`, `Referrer-Policy`, `Permissions-Policy` or CSP, so the portal can be framed by another site. `next.config.ts` | Verified in code | Add a `headers()` block in `next.config.ts` with those five; start CSP in report-only mode | S | Structural, security | E6 |
| R7 | Medium | Nothing alerts anyone when something fails: 165 `console.error` calls, a nightly cron whose failures only reach Vercel logs | Verified in code | Turn on Vercel log alerts or a free Sentry plan for server errors; have the cron email the owner on failure | S | Structural | F21 |
| R8 | Medium | Sign-in runs on the server, so Supabase sees every attempt as coming from Vercel. Per-IP limits either lock out everyone or protect nobody. No limit on the public hand-in upload either | Suspected (needs a live test) | Enable Supabase CAPTCHA (Turnstile) on sign-in and reset, or sign in from the browser client; add a simple per-code daily upload cap in `handin_record` | S to M | Functional, security | E5, F22 |
| R9 | Medium | `supabase/clear_all_people_data.sql` deletes every family, teacher and batch. Only a comment says "Staging only" | Verified in code | Add a one-row `app_environment` table ("staging" / "production") and make the script stop unless it says staging | S | Functional, data safety | new |
| R10 | Medium | Any active staff member (not only admins) can delete students, families and batches and see everything | Verified (probe P11) | Decide which deletes are admin-only; change those policies to `is_admin()` | S | Functional | E14 |
| R11 | Medium | A teacher can save a mark above the homework's maximum (9,999 of 10) and any JSON as pen marks | Verified (probes P1, P5) | Check constraint or trigger `mark <= max_mark`; a `jsonb` shape check on markups | S | Functional | E3, F24 |
| R12 | Medium | CI is not proven to run. `.github/workflows/automation-tests.yml` exists on disk but is an older copy than `Automation Testing/setup/` and lacks the unit-test step; whether it is committed is unknown. Backups, Vercel region and `jit` are also unverified | Verified file difference; Check the rest | Copy the newer file, commit, confirm one green run; check Point-in-Time Recovery or daily backups, region `lhr1`, `show jit` | S | Structural | E8, E10, P1, D5 |
| R13 | Medium | Meet check-in runs from six places (page views, student login, catch-up after dashboards and the Attendance page, nightly cron, buttons), with in-memory caches per server copy and a 12 kB `save_meet_check` | Verified in code | Keep live view, nightly cron and Refresh; remove page-load catch-up and the in-memory caches (section 5) | M | Structural | A-series. Draft (19 Nov) |
| R14 | Medium | Three lesson-plan systems: curriculum topics (`batch_topics`), Lesson library planner (`lessons`, `batch_lessons`) and Lesson Tracker (`batch_trackers`) | Verified in schema | Choose one model going forward and migrate; at least freeze the oldest | L | Structural | F14. Draft (Tracker 18 Nov) |
| R15 | Medium | 53 places in the app treat a missing table or function as normal; types mark fields "missing until the script has run" | Verified in code | Remove once R4 is in place | M | Structural | new. Draft |
| R16 | Medium | No generated database types: 202 `as` casts including 34 `as unknown as`, and RPC results typed by hand | Verified in code | `supabase gen types typescript` into `lib/database.types.ts`; pass it to `createServerClient<Database>` | M | Structural | F8 |
| R17 | Low | Rules and helpers duplicated: class window 15/60/10 in SQL `class_window()` and TS `CLASS_WINDOW`; two different `ukClock` functions (`lib/liveClass.ts:103`, `lib/extraClasses.ts:30`) plus `todayInUk`, `ukNow`, `ukTime24`; dashboard figures shaped in SQL and again in `_dashboard/model.ts` | Verified in code | One `lib/ukTime.ts`; read the class window from the database only | S | Structural | new. Draft (dashboard) |
| R18 | Low | Very large files: `batches/actions.ts` 574 lines, `attendance/page.tsx` 529 lines, batch page with 12 queries; extra-classes migration 1,124 lines | Verified | Split by feature when next touched; no rewrite | M | Structural | F13 |
| R19 | Low | Side effects in reads: `refreshClassroom` writes during the batch page render; `GET /extra-classes/[id]/meet` creates rooms; Class Schedule asks Meet every 30 s per open screen | Verified in code | Move writes to buttons or the cron; keep reads pure | S | Structural | new |
| R20 | Low | `ExtraClassForm.tsx` sets state from other state inside effects, with 5 `exhaustive-deps` rules switched off | Verified in code | Compute those values during render or in the change handlers | S | Structural | new |
| R21 | Low | Two pollers (`AutoRefresh`, `LiveRefresh`) do the same thing | Verified | Keep one component with an `active` flag | S | Structural | new. Draft (messages) |
| R22 | Low | Site address built two ways (`siteUrl()` from headers; `NEXT_PUBLIC_SITE_URL` for the hand-in link) | Verified | Use one | S | Structural | new |
| R23 | Low | Upload limits disagree: server actions 5 MB, Vercel 4.5 MB, app checks 4 MB | Verified | Set the server action limit to 4.5 MB | S | Structural | new |
| R24 | Low | `wordToPdf` calls Google without timeout or retry | Verified | Use `send()` like the rest | S | Structural | F10 |
| R25 | Low | Hand-made `.xlsx` reader inflates without a size cap (admin upload only) | Verified | Cap inflated size, or accept CSV | S | Security | F11 |
| R26 | Low | Secret key used in 14 files; access rests on each caller checking first | Verified in code; callers I read do check | Keep, but route each use through a small set of functions that take a checked viewer; add a lint rule or review check | M | Structural | new |
| R27 | Low | `file_links` points at owners by type and id with no foreign key | Verified | Leave, or add delete triggers per owner type | M | Structural | F16 |
| R28 | Low | Two sources of truth for Production SQL: `Prod Sql/01-04` and `supabase/migrations` | Verified | Retire `Prod Sql` once R4 is in place | S | Structural | F6 |
| R29 | Low | No formatter; `login/actions.ts` still has tutorial remnants ("Piece 5") and odd indentation; `web/README.md` is the default text | Verified | Add Prettier and run it once | S | Structural | F20, F19 |

## 5. Over-engineering report

The codebase avoids the usual AI-generated bloat: no service classes, repositories, factories, context providers, state libraries, ORMs or UI kits, and only 9 runtime libraries. The complexity is in **features**, not in layers: several were built well beyond what a small centre needs, and old and new ways of doing the same thing were both kept.

| What | Verdict | Reason and what to do |
| --- | --- | --- |
| Next.js server components + server actions + RLS | Keep | The simplest correct design for this stack. |
| Large read functions in SQL (`dashboard_summary`, `homework_tracker_*`, `my_home`) | Keep, with a rule | One round trip and access rules in one place. But stop re-shaping the same numbers in TypeScript (`_dashboard/model.ts`, 17 kB); let SQL return what the page shows. |
| `bulk_import` SQL function (17.5 kB) | Keep | Atomic import with clear errors is worth it. |
| Classroom setup with saved steps and fixed alias | Keep | Prevents duplicate classes on retry; proportionate. |
| Drive folder id table + one retry in `send()` | Keep | Small and fixes real duplicate-folder races. |
| Meet check-in: six triggers, per-server caches (`recent`, `finals`, `running`), catch-up after page loads | Simplify (done 24 Nov) | Keep the live view, the nightly cron and the Refresh button. Remove catch-up from the dashboard, Attendance page and student login, and the in-memory caches, which do nothing reliable on serverless. (R13) |
| Teacher join time, minutes in call and drop-out records | Remove or park | You chose this as record keeping (19 Nov). It is the heaviest part of check-in: extra tables, SQL and screens. Keep it only if someone will read these records; otherwise park it. |
| "Script not run yet" fallbacks (53) and optional fields | Remove | They exist only because SQL is applied by hand; they hide mistakes. Remove after R4. |
| Three lesson-plan systems | Redesign | Choose one model (most likely Lesson library + Tracker) and retire `batch_topics`. (R14) |
| `Prod Sql/` consolidated scripts | Remove | Duplicate of the migrations once migrations are tracked. |
| Two pollers, two `ukClock`s, several "today in UK" helpers | Simplify | One of each. (R17, R21) Done 24 Nov. |
| Hand-written TypeScript shapes for every SQL result | Simplify | Generate types; delete the hand copies. (R16) |
| Extra classes (1,124 lines of SQL, 18 kB form, events history) | Simplify when next touched | The feature is reasonable; the change history and problem list are heavier than needed. Do not rewrite now. |
| Hand-made `.xlsx` reader | Keep | About 90 lines instead of a large library; add a size cap. |
| Narrative comments on nearly every line | Simplify | Valuable for you as owner, but they double file length. Keep the why, drop the what. |
| `withinTime`, `backoffMs` helpers with tests | Keep | Small, tested, used by the cron. |

**Rule of thumb for the next features:** build the smallest version, test it on Staging, use it for two weeks, then extend. Most of the over-built parts above came from building the extended version first.

## 6. Security report

No confirmed vulnerability lets a signed-out person or a family reach another family's data. The confirmed issues need a teacher login (R1, R11), a signed-in session left open (R5), or a leaked Meet link (R2).

### Confirmed

| ID | Issue | Who could exploit it | Fix |
| --- | --- | --- | --- |
| R1 | Teacher can attach any Drive file or link to a student's corrected sheet or class notes; the app then serves that file | A teacher (insider) | Server-only recording with a folder check |
| R5 | Password change without old password or fresh link | Anyone at an unlocked, signed-in device | Check `amr` or ask for current password |
| R6 | No anti-framing or other security headers | A hostile site framing the portal | `headers()` in `next.config.ts` |
| R11 | Marks above maximum and arbitrary JSON accepted | A teacher | Constraints in SQL |
| R10 | Office staff can delete families, students and batches | Any staff login | Admin-only deletes |

### Potential risks needing a decision or a live check

| ID | Risk | What to check |
| --- | --- | --- |
| R2 | OPEN Meet rooms with permanent links in a children's class | Your safeguarding policy; whether teachers admit people |
| R8 | Sign-in brute force and lock-out, since all attempts come from Vercel | Supabase Auth rate-limit settings; try 10 wrong passwords on Staging |
| R12 | Backups and restore never tested | Supabase plan's backup setting; one test restore to a scratch project |
| R26 | Secret key in 14 files | Any new use must check the viewer first |

### Verified as sound

- All 45 tables have RLS switched on; all 4 views use `security_invoker`; all 107 security-definer functions pin `search_path`.
- Teachers cannot read date of birth or hand-in code (column grants; probes P6, P7 refused). Teachers see only their own batches' results (P10).
- Students and families cannot read tables directly (P13); they use `my_*` functions that check `current_student_id()`.
- The public hand-in link: 32-character random code (122 random bits), can be reset by staff, recording is server-only and builds the link from the Drive id (E2 fix, tested by `40-handin-link`).
- Secrets (`SUPABASE_SECRET_KEY`, Google client secret and refresh token, `CRON_SECRET`) are only read in `server-only` modules; the cron route refuses calls without the secret.
- Logins use `getClaims()`, which verifies the token; `getSession()` is not used for access decisions.
- No `dangerouslySetInnerHTML`, no SQL built from strings in the app; the Drive search query escapes quotes. Redirect targets are checked (`/auth/confirm`, Classroom and Meet links pass `cleanClassLink` or a Meet pattern).
- Production libraries: 0 known advisories. Lint tooling has 6 moderate advisories (not shipped).
- Logs: no `console` call prints emails, phone numbers or tokens.

### Google access scope

Drive uses `drive.file`, so the app can only see files it created, which limits damage if the token leaks. Classroom and Meet need broader scopes on the same owner token. Keep the token only in Vercel's encrypted settings, never in `.env` files you share, and rotate it if a laptop with `.env.local` is lost.

## 7. Reliability report

The Google flows handle failure better than most small apps: uploads are recorded after they succeed and binned if recording fails, Classroom setup resumes from its last good step, and every Google call has a timeout and one safe retry. The weak points are silent data limits, the manual release, and the lack of anyone being told when something breaks.

### Database and Google consistency, scenario by scenario

| Scenario | What happens today | Verdict |
| --- | --- | --- |
| Hand-in uploads to Drive, then the database record fails | File is moved to the Drive bin; family sees "upload failed, try again" (`lib/homework/handin.ts`) | Good |
| Database record made, upload never happened | Cannot happen: the record is written only after Drive returns the id | Good |
| Same photo sent twice (double tap, retry) | Two files and two records; the 20-file cap is enforced with a row lock | Acceptable: staff see both |
| Marked sheet uploaded by the browser, then Save fails | File stays in the student's Homework folder; a later save replaces it and bins the old draft | Acceptable: small orphan risk |
| Lesson library delete | Database rows deleted first, then files binned in batches of 6 with a 40 s deadline; leftovers logged | Good; files recoverable for 30 days |
| Drive folder deleted by hand | Next upload gets a 404, the saved folder id is forgotten, the next try recreates it | Good |
| Google token revoked or expired | Every Drive, Classroom and Meet call fails with "Google sign-in failed"; pages show a message; nobody is alerted | Weak: add an alert (R7) |
| Google slow | 8 s timeout on Classroom and Meet; Drive has none, so a large file can use the whole function time | Acceptable |
| Classroom setup interrupted | Saved alias means a retry finds the same class instead of making a second | Good |
| Meet unreachable at class time | Student still goes to the Classroom link; check-in falls back to the Join press; nightly cron fills in later | Good, but complex (R13) |
| Nightly cron fails | Logged in Vercel only; classes stay "not final" | Weak (R7) |
| A batch passes 1,000 hand-in rows | Newest files silently missing on the batch page | Bad (R3) |
| A script was not run on Production | The feature shows empty or "not set up"; no error reaches anyone | Bad (R4, R15) |
| Staging wipe script run on Production | Every family, teacher and batch deleted | Bad (R9) |
| Two staff edit the same student | Last save wins; no conflict warning | Acceptable at this size |

### Error handling consistency

- Server actions return a friendly message or redirect with `?error=`; database messages raised on purpose (code P0001) are shown, others are logged and replaced with a generic line. This is consistent across the files I read.
- Error boundaries exist at the root, portal and student levels, plus `not-found` pages.
- Not consistent: some reads ignore the `error` from Supabase and show an empty list (23 places read only \`data\` and drop the error, for example the batch page and its homework section), which looks the same as "no data".

### Recovery

There is no written restore procedure and no evidence a backup has been restored (E10 still open). Drive files rely on Google's 30-day bin. For a business holding children's records, one tested restore to a scratch Supabase project is the most valuable reliability step after R1 to R4.

## 8. Performance report

No performance problem was measured in this audit, because no live data or browser timings were available. The issues below are supported by the code and by the earlier measured reviews; nothing here justifies new caching or infrastructure.

| Issue | Evidence | Impact | Action |
| --- | --- | --- | --- |
| Batch page loads every file row for every homework ever | `HomeworkSection.tsx:48-63` | Grows with each term; also the correctness bug R3 | Fix with R3 |
| Class Schedule refreshes every 30 s per open screen, and each refresh can ask Google Meet for participants | `LiveRefresh.tsx`, `loadLive()` | Fine for 2 or 3 screens; Meet API quota if many teachers keep it open | Keep, but pause after class time (already partly done) |
| Page loads start background Meet checks | `checkAfterPage` in dashboard, Attendance, `/me` | Extra Google calls and function time after every page view | Remove with R13 |
| Batch page runs about 12 queries plus per-section queries, and may call Google Classroom during render | `batches/[id]/page.tsx` | Queries run in parallel, so wait is the slowest one; Google call adds up to 8 s when stale | Move the Classroom refresh to a button or the cron (R19) |
| Marking page is 341 kB of JavaScript | build output | Only on that page; PDF viewer is needed there | Keep |
| Shared JavaScript 137 kB, most pages 150 to 160 kB | build output | Normal for Next.js 15 | Keep |
| Database access rules | D1 to D4 done (guide 18); new policies use the fast `in (select my_…())` pattern | Good | Keep |
| Homework Tracker | H1 to H8 done (guide 27): one school year at a time | Good | Keep |
| Vercel and Supabase in the same region | Supabase is London; Vercel region not verified (P1) | Each query pays the distance if Vercel runs in the US | Check Vercel Function Region is `lhr1` in both projects |

The largest measurable gain left is probably the region check: it costs nothing and affects every page.

## 9. Recommended architecture

Keep the same shape: one Next.js app on Vercel, Supabase for auth and data, Google reached only from the server. The improvements are about where rules live and how changes reach Production, not about new layers.

1. **The database owns every rule that protects data.** Who may write what, mark limits, which Drive file belongs to which student. App checks stay for friendly messages only. Teachers write files and notes only through server actions that verify the Drive folder (R1, R11).
2. **The secret key is used in one small folder.** `lib/server-admin/` with a handful of functions that each take an already-checked viewer: record hand-in, Meet room link, Classroom setup, invite login. Nothing else imports `createAdminClient` (R26).
3. **Reads are pure; writes are explicit.** Pages and GET routes never write or call Google to change state; the nightly cron and buttons do (R13, R19).
4. **One migration path.** Supabase CLI migrations applied by the same release step on Staging and Production, a recorded list of what ran, generated TypeScript types from the schema. Then delete the 53 fallbacks and `Prod Sql/` (R4, R15, R16, R28).
5. **One model per concept.** One lesson-plan system, one UK time helper, one poller, one place for the class window (R14, R17, R21).
6. **SQL returns what the page shows.** Large read functions are fine; the TypeScript layer formats, it does not recompute.
7. **Operations as part of the design.** Error alerts, a tested restore, region pinned to London, a guard that stops Staging-only scripts on Production (R7, R9, R12).

| Concern | Today | Target |
| --- | --- | --- |
| Access rules | RLS plus checks in app code for secret-key paths | RLS and SQL functions; secret key only in `lib/server-admin/` |
| Schema changes | Pasted by hand; fallbacks in app | Tracked migrations; no fallbacks |
| Types | Hand-written, 202 casts | Generated from the schema |
| Meet check-in | Six triggers, in-memory caches | Live view + nightly cron + Refresh |
| Lesson plans | Three systems | One |
| Monitoring | Logs only | Alerts on server errors and cron failure |

## 10. Prioritised remediation roadmap

Phases 1 and 2 are **mandatory** before real families use the newer features; phases 3 to 6 are optional improvements, best done when the area is next touched. Each item is small enough to approve on its own. All work on `staging` and Staging Supabase first.

### Phase 1: security and data integrity (mandatory, about 3 to 4 days)

- [ ] R1 Server-only recording of corrected sheets and class-note files, with a folder check, plus database tests
- [ ] R2 Decide the Meet room rule (OPEN or TRUSTED, rotation) and apply it
- [ ] R9 Environment guard on the Staging wipe script
- [ ] R5 Re-authentication for password change
- [x] R11 Mark and pen-mark constraints (built 24 Nov, maximum 100; see Progress)
- [ ] R12 Confirm backups and do one test restore

### Phase 2: reliability and correctness (mandatory, about 3 days)

- [ ] R4 Tracked migrations; run the 10 waiting scripts through it at the next go-live
- [ ] R3 Bounded file and list queries on the batch, Students and Enquiries pages
- [ ] R7 Alerts for server errors and cron failure
- [ ] R12 Commit the current CI workflow and see one green run
- [ ] Test the 17 to 22 November features on Staging before any of them reach Production

### Phase 3: architectural simplification (optional)

- [ ] R13 Meet check-in down to live view, nightly cron and Refresh
- [ ] R15 Remove the 53 "not run yet" fallbacks (after R4)
- [x] R14 Choose one lesson-plan system (Lesson library; built 23 Nov, see Progress)
- [ ] R26 Move secret-key use into one folder
- [ ] R19 No writes or Google changes during page loads

### Phase 4: code quality and maintainability (optional)

- [ ] R16 Generated database types
- [ ] R17, R21, R22, R23 One time helper, one poller, one site-address helper, one upload limit
- [ ] R20 Rewrite the effects in the extra-class form
- [ ] R29 Prettier, tidy `login/actions.ts`, real `web/README.md`
- [ ] R18 Split the largest files when next changed

### Phase 5: performance (optional)

- [ ] Check Vercel Function Region is London (`lhr1`) for both projects
- [ ] Check `show jit;` on both databases (D5)
- [ ] Move the batch page's Classroom refresh out of the render

### Phase 6: testing and long-term (optional)

- [ ] Two or three Playwright browser tests: sign in, hand in a photo by link, mark and send
- [ ] A database test for every new rule, in the same change (already the habit)
- [ ] R6 Security headers, then a report-only CSP
- [ ] R8 CAPTCHA on sign-in and reset; daily cap on public uploads
- [ ] R10 Admin-only deletes, if you want that split

## 11. Engineering standards

Ten rules for every future change, in the order they matter most.

1. **Smallest version first.** Build the minimum that solves the stated need, test it on Staging, use it, then extend.
2. **Rules that protect data live in the database.** Every new table gets RLS and a test file; every write a teacher or student can make is checked in SQL, not only in the action.
3. **The secret key is the exception.** New code uses the signed-in person's session. Using `createAdminClient` needs a written reason and a viewer check in the same function.
4. **One way to do each thing.** Before adding a helper, component or table, search for an existing one and extend it.
5. **Schema changes are migrations, applied by tool.** No feature code that copes with a missing table.
6. **Types come from the schema.** No `as unknown as`; a cast needs a comment saying why it is safe.
7. **Reads never write.** Pages and GET routes only read; writes happen in server actions, buttons or the cron.
8. **Every list is bounded.** Any query that can grow with time has a limit, an order and a "more" path.
9. **Failures reach a person.** Errors in actions, routes and the cron are logged and alerted; users see a plain message.
10. **Comments say why, not what.** Short; the Help guides hold the long explanations.

### Direct answers

| Question | Answer |
| --- | --- |
| Is it well engineered? | Mostly yes for its size: sound foundations, strong database tests. Grown faster than it was simplified. |
| Is the architecture appropriate? | Yes. Keep it. |
| Is the code understandable? | Yes, helped by the comments and guides; harder than it should be because of casts, duplicates and very long files. |
| Is anything unnecessarily complicated? | Meet check-in, three lesson-plan systems, migration fallbacks, duplicated helpers. |
| Hidden security or reliability risks? | R1 (teacher file injection), R2 (open Meet rooms), R3 (row cap), R4 (manual migrations), R9 (wipe script), no alerts or tested restore. |
| Are the integrations correct? | Next.js and Supabase: yes, with the gaps above. Drive: good and consistent with the database. Classroom: good and idempotent. Meet: works, over-built, room policy needs a decision. Vercel: correct config; operations unverified. |
| What should be fixed? | Phases 1 and 2. |
| What should be simplified or removed? | Section 5: fallbacks, Meet triggers, `Prod Sql/`, duplicate helpers, one of the lesson-plan systems. |
| What should stay untouched? | Server components and actions, RLS pattern, hand-in flow, Classroom setup, Drive helpers, database test suite, the small dependency list. |
| Best practical design? | Section 9: the same app with rules in the database, one admin-key folder, tracked migrations and generated types. |

## 12. Cross-check with guide 31

A second audit was saved the same evening as `Help/31-comprehensive-engineering-audit-2026-11-23.md` (findings A-01 to A-12). It reaches the same overall view: keep the architecture, tighten teacher writes in the database, settle one migration path, and bound the large lists. This audit is guide 32. The two map like this:

| Guide 31 | Here | Note |
| --- | --- | --- |
| A-01 Staging and Production share a Drive folder | Not raised | Your 12 Nov Production setup moved Prod Drive to its own Google account, so this is closed as long as Vercel Production holds that account's token (not checked from here). `Help/13` section 9 still says "shared for now" and should be updated. |
| A-02 Teacher writes skip the app's checks | R1, R11 | Same finding. R1 was proved with a test login. |
| A-03 Worksheet upload can leave a stray Drive file | **R30 (new, Low)** | Confirmed in `lesson-library/actions.ts` `uploadWorksheet`: the file is uploaded first, and if the database update then fails, the new file is not moved to the bin. Fix: bin it on failure, as the hand-in upload already does. |
| A-04 No rate limit on the public hand-in upload | R8 | Same. |
| A-05 Migration path and `Prod Sql/` can drift | R4, R28 | Same. |
| A-06 Test runner's `ALLOW_TEST_HOST` escape | **R31 (new, Low)** | Confirmed in `run-database-tests.sh`: with `ALLOW_TEST_HOST=yes`, any server without "supabase" in its name passes the guard (the database name must still contain "test"). Fix: name the allowed test host exactly. |
| A-07 Lists without paging | R3 | Same. |
| A-08 Meet rooms open to anyone with the link | R2 | Same. |
| A-09 50 MB class-note downloads through Vercel | Not raised | Same as E11 in guide 23, still untested. Worth one test on Staging over a phone connection. |
| A-10 Two lesson-plan systems | R14 | This audit counts three, including the Lesson Tracker. |
| A-11 Large action files | R18 | Same. |
| A-12 `npm test` not in the GitHub workflow | R12 | Same. |

**Different results on the same checks.** Guide 31 reports the type check, the build and one unit-test file failing, because packages are missing from `web/node_modules` on your computer (`fflate`, `write-excel-file`). In a clean install here (`npm ci` from the same `package-lock.json`) all of them pass, with 132 of 132 unit tests. Running `npm install` in `web` on your computer should clear those errors. Guide 31 did not run the database tests; here all 1,188 checks passed on a throwaway local database.

R30 and R31 belong in Phase 4 of the roadmap.
