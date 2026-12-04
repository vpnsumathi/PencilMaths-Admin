# PencilMaths Admin — Comprehensive Engineering Audit

**Review date:** 23 November 2026  
**Reviewed snapshot:** branch `staging`, HEAD `6d2090d` (`lesson library delete`), plus the current uncommitted working tree.  
**Style:** read-only engineering review; no application code or database was changed by this audit.

## Executive summary

The application has a coherent architecture for its current size: a single Next.js App Router application, Supabase Auth and Postgres, row-level security, a small set of server-only Google API clients, and feature-oriented route folders. The design does not call for a rewrite or another service/repository layer. Several choices are notably sound: using Postgres functions for multi-row transactions, separating staff/student/public route areas, using server-only guards around privileged integrations, and keeping the Drive OAuth scope narrow as documented.

The main production risks are at boundaries between systems and roles:

1. Staging and Production are documented as sharing the same Google Drive account/root. The code finds or creates the same `PencilMaths` root in both. This makes test and real files easy to mix; the actual deployed credentials were not inspected.
2. Teacher RLS policies restrict which rows a teacher can modify, but still allow some values that the application UI validates. Direct authenticated Supabase requests can bypass those UI checks. Marks, corrected-file references, and saved marking data need database-level invariants.
3. Database rollout remains partly manual and has more than one representation: chronological migrations, a production SQL snapshot, and an AI migration folder intentionally kept outside the production snapshot. The live migration state was not available to compare.
4. The current working tree contains substantial uncommitted changes. App-level validation is therefore a snapshot check, and the database suite was not run because its runner drops and rebuilds its target database.

This re-audit also changes the status of some older findings: the public hand-in database write is now server-only, the project has focused unit tests, and the runnable workflow exists under `.github/workflows`. Historical audit text that says otherwise should be treated as stale. However, the actual workflow still does not run `npm test` (see A-12).

**Overall assessment:** well-shaped and understandable for a small tutoring operation, with meaningful security work already present. I would keep the overall architecture. I would resolve the Drive environment boundary and database write invariants, and verify release/recovery operations, before treating the production posture as fully established.

## Scope and evidence

The repository scan found 416 tracked or visible project files after excluding dependency/build output, 207 app files under `web/src/app`, and 44 top-level or AI SQL migration files. The code review covered the package manifest and lockfile, route organization, middleware and auth helpers, representative server actions and route handlers, Google Drive/Classroom/Meet clients, the initial and later database migrations, CI configuration, and prior audit documentation.

The current working tree includes changes to application code, SQL, database tests, setup workflow files, and Help documents, plus untracked migrations and test files and deletions under `Lesson Planner/`. This report reviews the checkout as observed and calls out the working-tree state where it affects confidence. It does not assume those changes are committed or deployed.

### Validation actually run

| Check | Result |
|---|---|
| `npm run lint` | Passed. |
| `npm test` | 128 tests passed; one test file failed to load because local `node_modules` lacks `write-excel-file/node`. |
| `npx tsc --noEmit` | Failed to resolve `fflate` and `write-excel-file/node` from local `node_modules`. Both dependencies are declared in `package.json` and `package-lock.json`; a clean install was not performed. |
| `npm run build` | Failed to resolve `write-excel-file/node`; it also could not fetch Geist from Google Fonts in this environment. |
| Database automation suite | Not run. `Automation Testing/run-database-tests.sh` drops and recreates its configured database; no disposable local database was established for this audit. |
| `npm audit` / live cloud configuration | Not run/inspected. Current dependency advisories, Supabase project settings, Vercel environment values, actual Google OAuth grants, and backup configuration remain unverified. |

These results do not establish a clean CI build. The local dependency installation is incomplete, and the production build has a separate external-font network dependency. CI’s `npm ci` and its latest run should be checked after the intended working-tree changes are committed.

## 1. Actual architecture

```mermaid
flowchart LR
    Browser[Browser]
    Middleware[Next middleware\nchecks Supabase claims and cookies]
    App[Next App Router\nportal, student, public hand-in, APIs]
    Roles[App access helpers\ngetViewer / requireStaff / requireAdmin]
    Supabase[Supabase Auth and Postgres]
    DBRules[Postgres RLS, grants, functions, triggers]
    Google[Google Drive, Classroom, Meet APIs]
    Vercel[Vercel deployment and cron]

    Browser --> Middleware --> App
    App --> Roles --> Supabase --> DBRules
    App --> Google
    Vercel -. hosts .-> App
    Vercel -. scheduled call .-> App
    App --> Browser
```

### Main areas

- `web/src/app/(portal)/`: staff and teacher workflows, including students, batches, schedules, homework, attendance, lesson library, messages, and settings.
- `web/src/app/(student)/`: signed-in student/family-facing pages.
- `web/src/app/h/[code]/`: public-by-link homework hand-in.
- `web/src/lib/`: shared domain helpers, auth, Supabase clients, and Google API clients.
- `supabase/migrations/`: schema evolution, SQL functions, RLS policies, triggers, and indexes. `supabase/migrations/AI/` contains the separately scoped question-bank migration.
- `Automation Testing/`: SQL fixtures and database checks; `web/src/**/*.test.ts` contains focused logic tests.

Most server rendering and data loading are in Next.js server components. Writes generally use server actions; file streams, exports, Meet links, and scheduled work use route handlers. Supabase’s query client is the main database access layer. The app has no separate backend service and no extra frontend state-management framework.

### Recommended architecture

Keep the deployed shape simple:

1. Next.js handles pages, server actions, and the small number of streaming/API endpoints.
2. `lib/` contains shared domain logic and server-only integrations; avoid adding generic service/repository layers around Supabase without a repeated need.
3. Postgres owns authorization that protects records and invariants that must hold for every writer. The UI may repeat checks for friendly messages, but it should not be the only enforcement point.
4. Google operations remain server-side. Put explicit timeouts on bounded operations, clean up files after failed database writes, and isolate Staging from Production at the credential/account level.
5. Keep one clearly documented migration/release path and validate that path in CI or a disposable database.

## 2. Engineering scorecard

Scores describe the repository snapshot, not a certification of the live deployment.

| Area | Score | Assessment |
|---|---:|---|
| Architecture | 8/10 | A good fit for a small domain-heavy application. Responsibilities are reasonably separated among Next.js, SQL, and Google APIs. The parallel lesson-plan paths are the largest avoidable architecture burden. |
| Code clarity | 7/10 | Feature folders, plain TypeScript, CSS Modules, comments, and operational guides help. Some large files and long SQL functions make changes harder to review. |
| Reliability | 6/10 | Several important database writes are atomic, and errors are presented to users. Cross-system operations still have orphan/timeout risks; backup and restore behavior is not verified. |
| Effectiveness | 7/10 | The implementation addresses real tutoring workflows end to end and avoids a large framework stack. Deployment-state evidence is incomplete. |
| Simplicity | 7/10 | No unnecessary client state library or backend service is apparent. Some complexity is justified by attendance and lesson history; parallel lesson systems and concentrated action modules should be reduced over time. |
| Security | 6/10 | Good foundations: RLS, role helpers, server-only integrations, secret-key separation, narrow documented Drive scope, and a corrected server-only hand-in write. A few teacher-writable columns still lack database-level value validation, and Drive/Meet boundaries need operational decisions. |
| Maintainability | 7/10 | Documentation and database tests are unusually thorough. Manual/snapshot migration handling, large feature modules, and a busy uncommitted tree reduce confidence in repeatable changes. |
| Performance | 6/10 | Dashboard aggregation and selected indexes show targeted work. Some list queries are unpaginated and can meet the Supabase row cap; large note streaming and live query timings have not been measured. |
| Testing and QA | 7/10 | Strong SQL behavior coverage and useful pure-logic tests exist. This run could not reproduce the full suite due to incomplete local dependencies, and database tests were intentionally not run. |
| Production readiness | 5/10 | The code has production-minded controls, but environment isolation, migration status, restore drills, monitoring, and current CI results require external verification. |

## 3. Detailed findings

### P1 — High priority

#### A-01 — Staging and Production share a Drive namespace

- **Category / disposition:** Security, reliability; **Redesign the environment boundary**.
- **Evidence:** `web/src/lib/google/drive.ts` uses a shared `PencilMaths` folder name. `Help/13-staging-and-production.md` explicitly says both sites share the folder and Google connection for now. Student folder names are derived from database-generated student codes, and separate Supabase databases can generate overlapping codes.
- **Problem:** A Staging upload can find or create folders used for Production. With shared OAuth credentials, both deployments can access files created by the same app connection. A test student can therefore collide with, or place test files alongside, a real student’s Drive data.
- **Recommendation:** Give Staging and Production separate Google accounts or at least separate OAuth credentials/tokens with separate Drive ownership. Add an explicit configured root folder ID/name as a secondary guard, and verify all Drive paths use it. Inventory existing folders before changing roots.
- **Benefit / effort / type:** Prevents accidental cross-environment file writes; small-to-medium operational and code change; security/configuration change.
- **Verification needed:** Inspect actual Vercel Preview and Production variable values and Google account ownership. Repository documentation proves the intended current arrangement, not the live values.

### P2 — Medium priority

#### A-02 — Teacher row-level permissions do not enforce all field-level business rules

- **Category / dispocan call Supabase directly with their own session.
- **Problem:** A teacher can bypass the UI and save an over-maximum mark, arbitrary marking JSON, or an external URL presented as a corrected file. The latter can expose students to a misleading link; malformed marking JSON can break later rendering.
- **Recommendation:** Make sensitive teacher writes go through narrow SQL functions, or add equivalent database constraints/triggers. Enforce `mark <= homework_sheets.max_mark`, validate the marking JSON shape/size, and derive correction URLs from validated Drive IDs or disallow external correction rows. Keep row-scope checks as well.
- **Benefit / effort / type:** Preserves correct grades and safe file references regardless of entry path; medium effort; functional security/data-integrity change.
- **Status:** The earlier audit described these gaps; the current migrations inspected here still contain the relevant broad value-level policies. The SQL test suite should add direct authenticated-role regression checks.
sition:** Security, data integrity; **Simplify toward database-owned write functions/constraints**.
- **Evidence:** `supabase/migrations/20261106000001_faster_database.sql` gives teachers update access to their own `homework_results` and insert/update access to `homework_markups`; the schema checks marks are nonnegative but does not tie them to a sheet’s `max_mark`. The `file_links` teacher insert policy permits a correction row for the teacher’s own student/sheet without constraining `provider`, `external_id`, or `url`. The student file route redirects to `file.url` for non-Drive records. The UI has checks, but authenticated users 
#### A-03 — Lesson worksheet upload can leave orphaned Drive files

- **Category / disposition:** Reliability; **Simplify cleanup**.
- **Evidence:** `web/src/app/(portal)/lesson-library/actions.ts`, `uploadWorksheet()`: it uploads to Drive, then updates `lesson_homework`. If that database update fails, the catch returns an error but does not move the newly uploaded Drive file to the bin. The hand-in path in `web/src/lib/homework/handin.ts` already demonstrates cleanup after a failed database record.
- **Problem:** Repeated retries can leave unreferenced worksheets in Drive and make it unclear which file is current.
- **Recommendation:** Keep the uploaded ID in scope and attempt `trashFile(uploaded.id)` when the database write fails; log cleanup failure distinctly. Consider an idempotency key only if real duplicate retry cases appear.
- **Benefit / effort / type:** Prevents orphaned assets; small code change; reliability improvement.

#### A-04 — Public homework upload has no app-level rate limit

- **Category / disposition:** Security/reliability; **Keep the token design, add a simple abuse boundary if needed**.
- **Evidence:** `web/src/app/h/[code]/actions.ts` accepts an unauthenticated submission using a 32-hex hand-in code. Files are limited to 4 MB and the database serializes a maximum of 20 files for each student/homework pair, which are good safeguards. No per-IP or per-code upload throttle is visible in the application.
- **Problem:** Anyone holding a forwarded/leaked link can repeatedly consume Drive storage/API calls up to the per-homework limits, across many assignments. The code is difficult to guess, so brute-force is not the practical concern; abuse by a link holder is.
- **Recommendation:** First monitor Drive/API usage and rejected uploads. If abuse or cost warrants it, add a modest rate limit at Vercel/WAF or an atomic per-code counter. Avoid adding a distributed rate-limit service without evidence it is needed.
- **Benefit / effort / type:** Limits abuse and unexpected API/storage cost; small if provided at the edge, medium if database-backed; security/operations improvement.

#### A-05 — Migration release path and production SQL snapshot can drift

- **Category / disposition:** Deployment/maintainability; **Simplify to one authoritative rollout process**.
- **Evidence:** `Prod Sql/README.md` documents `01_schema.sql` as generated from migrations only through `20261111000003_handin_server_only.sql`; the repository now has many later migrations. The runner has a `PROD_SQL=yes` path that applies post-snapshot migrations, but `.github/workflows/automation-tests.yml` runs the normal migration path only. Help docs describe later SQL as manually applied. The AI migration is intentionally outside the production snapshot.
- **Problem:** A green normal migration-based database test does not prove the documented Production bootstrap plus subsequent migration sequence is correct. It is also hard to establish which SQL has been applied to each Supabase project without inspecting its state.
- **Recommendation:** Pick and document one canonical release model: Supabase CLI migration tracking, or a generated snapshot plus a verified ordered tail. Add CI coverage for the chosen production path. Record the applied migration version for each environment, and keep the AI schema explicitly separate until it is intended for release.
- **Benefit / effort / type:** Reduces schema drift and deployment surprises; medium operational/CI effort; structural release-process improvement.
- **Verification needed:** Inspect Staging and Production migration state before any rollout. No cloud database was accessed for this audit.

#### A-06 — Destructive database test runner still has an opt-in remote-host path

- **Category / disposition:** Reliability/data safety; **Simplify the guard**.
- **Evidence:** `Automation Testing/run-database-tests.sh` calls `dropdb` then `createdb`. By default it permits local hosts and requires `TEST_DATABASE` to contain `test`, but `ALLOW_TEST_HOST=yes` permits a non-local host as long as the hostname does not contain `supabase`.
- **Problem:** A mistaken remote connection string to another managed Postgres provider can pass the host guard if the database name contains “test”; the runner will drop that database. The escape hatch is useful for containers but the exclusion is provider-specific, not proof of disposability.
- **Recommendation:** Keep the default local-only behavior. For containerized CI, use a dedicated ephemeral service. If remote test hosts remain supported, use an explicit exact host allowlist and exact database-name prefix, with a conspicuous confirmation variable; never permit a production connection through a generic override.
- **Benefit / effort / type:** Lowers accidental data-loss risk; small shell-script change; test-infrastructure safety change.

#### A-07 — Several high-growth reads have no explicit pagination

- **Category / disposition:** Performance/reliability; **Simplify by bounding user-facing result sets**.
- **Evidence:** The Students list in `web/src/app/(portal)/students/page.tsx` orders `student_list` but does not request a page/range. The batch page loads all homework rows for a batch and associated results. Supabase/PostgREST has a configured response row cap; the project’s live cap was not inspected.
- **Problem:** When a result exceeds the configured cap, a page can show an incomplete list or summary without an obvious error. This is correctness before it is a raw speed concern.
- **Recommendation:** Add server-side pagination for the Students list and bounded/filtered data needs on batch pages. For aggregates, use existing SQL summaries or a focused aggregate query rather than retrieving every row. Confirm the project’s Max Rows setting and test beyond it.
- **Benefit / effort / type:** Complete, predictable lists and lower payloads; small-to-medium; functional/performance improvement.

#### A-08 — Meet access is configured as “anyone with the link”

- **Category / disposition:** Product/security boundary; **Keep only as an explicit owner-approved choice**.
- **Evidence:** `web/src/lib/google/meet.ts` sets `MEET_ACCESS = 'OPEN'`; its comment says any link holder can join. The app uses Meet for children’s classes, and the link is distributed through class interfaces.
- **Problem:** A forwarded or leaked meeting URL can admit a person outside the intended class. This is an exposure inherent in the configured access mode, even if the UI only displays links to enrolled users.
- **Recommendation:** Confirm that open-link access is a deliberate requirement for families using non-Workspace accounts. Document the risk and expected handling. If the requirement changes, use a restricted/knocking mode and test the teacher/student experience before changing it.
- **Benefit / effort / type:** Aligns privacy with actual class-access needs; requires product decision and possibly workflow change.

#### A-09 — Large class-note downloads depend on a Vercel function streaming the full file

- **Category / disposition:** Reliability/performance; **Keep the current path until measured**.
- **Evidence:** Class notes support files up to 50 MB per Help guide; portal and student note routes proxy Drive downloads through Next.js. The application cannot provide Drive’s own account access directly to teachers/students.
- **Problem:** Large transfers consume serverless duration and bandwidth and can fail on slow mobile connections. Runtime limits and actual file sizes/usage were not inspected.
- **Recommendation:** Measure a large note on Staging over a representative mobile connection and inspect Vercel duration logs. If failures occur, reduce the supported size or use a short-lived authorized download mechanism that preserves student-level access.
- **Benefit / effort / type:** Evidence-based reliability improvement; validation first, implementation only if needed.

#### A-10 — Legacy curriculum topics and Lesson Library both drive batch plans

- **Category / disposition:** Simplicity/maintainability; **Simplify gradually**.
- **Evidence:** The batch page selects a lesson library plan when matching lessons exist and otherwise loads `batch_topics`; homework can reference either source. The Help guide describes the split.
- **Problem:** Two plan models expand the number of paths for lesson completion, homework association, display, and testing. The fallback may be useful while subjects/years migrate, so removing it immediately could break real batches.
- **Recommendation:** Keep current behavior while both sources are in use. Decide whether topics are a migration fallback or a permanent alternative, track which batches still depend on them, and retire the older path only after its data and history have a clear destination.
- **Benefit / effort / type:** Reduces ongoing feature complexity once migration is complete; medium/large, staged structural work.

#### A-11 — Feature action modules concentrate several concerns

- **Category / disposition:** Maintainability; **Simplify when touched**.
- **Evidence:** `web/src/app/(portal)/batches/actions.ts` handles batch writes plus lesson/homework-related actions; the batch page loads many independent relations and flags.
- **Problem:** Large feature modules make review, tests, and ownership harder, although there is no evidence that another abstraction layer would help.
- **Recommendation:** Split actions by feature inside the existing route folder when editing those areas (batch lifecycle, lessons, homework). Keep direct Supabase use and small shared domain helpers; do not introduce generic repositories or service classes just to shorten files.
- **Benefit / effort / type:** Easier navigation and smaller diffs; small incremental refactor; structural improvement.

#### A-12 — Focused TypeScript tests are not part of the triggered CI workflow

- **Category / disposition:** Testing/maintainability; **Simplify the workflow**.
- **Evidence:** TypeScript tests exist under `web/src/**/*.test.ts` and `web/package.json` defines `npm test`. The runnable `.github/workflows/automation-tests.yml` runs database checks, dependency audit, type check, lint, and build, but does not call `npm test`. The changed `Automation Testing/setup/automation-tests.yml` is outside GitHub's workflow directory and does not itself run automatically.
- **Problem:** A clean lint/type/build can miss regressions in the focused date, dashboard, message, and tracker logic tests. The current local test command also fails to load one test file because the local dependency install is incomplete.
- **Recommendation:** Add `npm test` to the actual `.github/workflows` job after `npm ci`; keep setup templates clearly distinguished from runnable workflow files. Confirm the latest GitHub run passes.
- **Benefit / effort / type:** Makes existing coverage effective on pushes/PRs; small CI change; testing improvement.

## 4. What is working well (keep)

- **Keep the single Next.js application.** It matches the team and workload; no separate backend or frontend state store is justified by the code reviewed.
- **Keep route areas and role distinctions.** `middleware.ts` checks session claims and refreshes cookies; `auth.ts` differentiates staff and teacher; the student area and public hand-in path have separate flows. Database permissions are the durable backstop.
- **Keep RLS and narrow server-only admin access.** The app uses a publishable key with user cookies for ordinary queries and a secret key in `web/src/lib/supabase/admin.ts` for explicitly privileged tasks. The secret client is marked server-only.
- **Keep the hand-in server-write fix.** `20261111000003_handin_server_only.sql` revokes browser execution of `handin_record`, the server checks the hand-in target, uploads to Drive, records a URL derived from the file ID, and bins the file if recording fails.
- **Keep atomic Postgres functions for multi-row invariants.** They prevent partial batch, schedule, and lesson-progress writes and are an appropriate use of SQL here.
- **Keep the thin Google API clients.** Direct `fetch` wrappers avoid bringing in large SDKs for the small set of APIs used. Google token refresh is cached in-process, and Classroom/Meet calls have short timeouts and bounded retry behavior.
- **Keep feature-local files and CSS Modules.** The organization is discoverable and avoids a component framework dependency.
- **Keep the SQL test suite and app logic tests.** The tests are valuable; make the runner harder to point at persistent data and ensure its exact production build path is covered.

## 5. Security report

### Confirmed good controls

- Session claims are verified with Supabase Auth; the app avoids trusting a cookie-only `getSession()` result for identity.
- Most routes require a session in middleware, while actions perform role checks and RLS limits data. Public routes are explicit.
- Sensitive Supabase and Google clients are protected with `server-only`; the secret key is read from environment variables and is not prefixed `NEXT_PUBLIC_`.
- The public homework link uses a high-entropy code, file type/size validation, a database file-count lock, and a server-only write function.
- SQL security-definer functions inspected generally set a fixed `search_path`; grants are explicitly revoked/granted in the feature migrations.
- Student date-of-birth and hand-in-code access is restricted at the column level in the schema/security migrations.
- No `.env` file is tracked by Git in the inspected file list; `web/.gitignore` ignores environment files. Secret values were not printed or included in this report.

### Risks / unverified controls

- A teacher with a valid login can call Supabase directly, so server-action validation is not sufficient for values writable under teacher RLS (A-02).
- The Google Drive credential is a shared owner-level integration rather than a per-user permission model; isolate environments (A-01) and verify the actual OAuth grant in Google Cloud.
- Meet rooms are open to anyone with the link (A-08).
- The public hand-in endpoint has no app-level rate limiter (A-04).
- No explicit security headers or Content Security Policy were found in the inspected Next/Vercel configuration. This is a defense-in-depth improvement, not evidence of a current exploit; choose a CSP only after checking Google and PDF viewer requirements.
- Dependency advisories were not checked against a live advisory database in this run. The lockfile pins dependency resolution, but it does not by itself prove that versions are currently vulnerability-free.
- OAuth consent configuration, callback allowlists, Supabase Auth rate limits, Vercel secrets, backup settings, and production data permissions require console access and remain unverified.

## 6. Reliability and performance report

Positive design choices include atomic SQL operations for multi-row writes, typed result unions for interactive actions, local error boundaries, Google API timeouts for Classroom/Meet, one retry for selected transient responses, and cleanup of failed public hand-in records. The code generally logs technical errors and shows a short user-facing message.

Remaining reliability risks are the Drive/database orphan case (A-03), manual migration status (A-05), download duration for large notes (A-09), and lack of a confirmed restore drill. The public hand-in route limits each file to 4 MB and each homework to 20 files, but a holder of multiple links can still create API/storage load (A-04).

The app has some deliberate performance work: aggregate dashboard functions, indexes for common homework paths, cached auth checks per render, and parallel page data loading. I did not run against representative production data or inspect query plans, row caps, bundle reports, or Vercel timing logs. The Students and batch homework queries should be bounded before growth causes silent truncation (A-07). Avoid broader optimization until timings or query plans identify a bottleneck.

## 7. Google integrations

### Drive

The code uses OAuth refresh-token exchange server-side, caches the short-lived access token, and uses the `drive.file` scope as documented. It creates/locates folders, stores folder IDs, uploads/downloads files, and bins replaced assets. The main integration risks are shared environment ownership (A-01), cleanup after lesson worksheet record failure (A-03), and runtime duration for larger transfers (A-09). Actual OAuth scopes, account owner, storage retention, API quotas, and Preview/Production variables were not inspected.

### Google Classroom

The code uses the same server-held Google account as Drive, creates a course with a stable batch alias, handles duplicate creation, stores only validated Classroom URLs/codes, and checks teacher membership/invitations before showing teacher access. The API surface is intentionally narrow; course work and grading synchronization are not implemented in the inspected client. Verify Classroom scopes and API access in Google Cloud, and confirm that the owner-account model matches the school’s intended ownership and offboarding process.

### Google Meet

Meet room records are stored by batch, links are refreshed from Google, call data is paginated with a finite cap, and a cron route checks recent classes. Cron authorization checks a bearer secret. The most important product choice is open-link admission (A-08). Also verify the live cron schedule, Vercel function duration, timezone expectations, Meet API scopes, and that the nightly check recovers cleanly after a missed run.

## 8. Over-engineering assessment

| Classification | Recommendation |
|---|---|
| **Keep** | Next.js + Supabase + direct Google API clients; feature-oriented route files; CSS Modules; SQL functions for atomic and role-sensitive rules; current local component state. |
| **Simplify** | Divide oversized batch actions by feature when those files next change; explicitly choose the long-term status of `batch_topics` versus Lesson Library; make migration/release steps unambiguous. |
| **Remove** | No specific dependency, service layer, or framework was proven unnecessary from the evidence reviewed. Do not remove the legacy lesson path until its live data usage is understood. |
| **Redesign** | Isolate the Staging and Production Drive connections and centralize database invariants for teacher writes. |

The number of SQL functions and migrations is not automatically over-engineering: many protect multi-row state and role boundaries. The complexity should be judged by the domain rules they enforce, not by line count alone.

## 9. Prioritized remediation roadmap

### Phase 1 — Security and data integrity

1. Separate Staging and Production Google Drive credentials/accounts and confirm folder ownership (A-01).
2. Add SQL-level constraints/functions for teacher-written marks, correction file references, and markup JSON; add direct-role database tests (A-02).
3. Confirm whether open Meet links are an accepted requirement and document the decision (A-08).

### Phase 2 — Reliability and functional correctness

4. Clean up newly uploaded lesson worksheets when their database update fails (A-03).
5. Add an abuse response for public uploads, starting with monitoring and a simple throttle if justified (A-04).
6. Measure large class-note downloads and confirm backup/restore and Drive recovery processes (A-09).

### Phase 3 — Release and migration process

7. Choose a canonical migration process, make CI exercise it, and record the applied state per environment (A-05).
8. Narrow the destructive test runner’s remote-host override (A-06).

### Phase 4 — Maintainability

9. Track legacy-topic batches and decide the Lesson Library migration endpoint (A-10).
10. Split large batch action modules gradually, keeping the current feature-first architecture (A-11).

### Phase 5 — Performance

11. Bound/paginate Students and batch-level high-growth reads; verify the Supabase row cap (A-07).
12. Use query plans and Vercel timings to identify any further work before optimizing.

### Phase 6 — Testing and operations

13. Run a clean `npm ci`, type check, unit tests, lint, and build in CI; resolve or explain any failure. Keep the Google font fetch as an explicit build dependency or self-host the font if offline builds are required.
14. Run the database suite only against a confirmed disposable local/CI database. Add regression tests for A-02 and test the actual production bootstrap/migration path.
15. Add the TypeScript unit suite to the runnable CI workflow and confirm a clean run (A-12).
16. Verify live OAuth grants, Vercel variables and cron behavior, Supabase row cap and migration status, backups/restore, and monitoring.

## 10. Concise engineering standards

1. **Authorization:** every server action and route handler states its audience; database policies/functions enforce record scope and sensitive field invariants.
2. **Secrets:** publishable keys may be browser-visible; service-role/secret keys and Google tokens remain in server-only modules and server environment variables.
3. **Writes:** use one database transaction/RPC for related row changes. For external services, define cleanup or reconciliation for partial success.
4. **Validation:** validate shape and limits at the boundary and enforce lasting data rules in Postgres.
5. **Reads:** paginate or bound lists; make row-cap behavior explicit; aggregate in SQL when returning raw rows would be wasteful.
6. **Errors:** log technical context server-side, show safe actionable messages, and test failed external/database paths for critical workflows.
7. **Migrations:** maintain one canonical ordered release path, test it from an empty database, and record which version is applied per environment.
8. **Testing:** prioritize role/RLS boundaries, transaction invariants, public hand-in, file cleanup, and date/time behavior.
9. **Complexity:** prefer direct Next.js/Supabase capabilities. Add a wrapper, dependency, retry layer, or abstraction only for a repeated need with a clear benefit.
10. **Operations:** verify environment isolation, backups, restore, monitoring, and scheduled-job behavior before relying on them in Production.

## 11. What remains untouched

No code or database changes are recommended as part of this audit report. Preserve the current application behavior while reviewing the findings. In particular, do not remove the topics lesson path, alter Meet access, change database grants, or change Drive roots without confirming the user workflow and environment state first. The findings are review recommendations, not permission to implement them.
