# Start Here: System Overview and Architecture

This guide is the opening tour for reviewing PencilMaths Admin. It covers the product shape, the main technologies, and how a request moves through the system. It is an orientation guide, not a verdict on whether each decision is still the right one.

## How to use this guide

Spend about 30 minutes on the first pass. Read the sections in order, open the linked files as you go, and write down questions rather than trying to understand every detail yet. The review can then go deeper into the database and feature flows.

### First-pass reading order

1. Read [the project guide](01-project-guide.md), especially its product, technology, folder-layout, and decisions sections. Treat its status and roadmap text as historical documentation to verify.
2. Read [the Help index](README.md) to see the feature guides available.
3. Open the route groups under `web/src/app/(portal)`, `web/src/app/(student)`, and `web/src/app/h`.
4. Read [middleware.ts](../web/src/middleware.ts), [auth.ts](../web/src/lib/auth.ts), and [the server Supabase client](../web/src/lib/supabase/server.ts).
5. Compare the diagram and decision prompts below with what the code actually does.

## 1. What the product does

PencilMaths Admin is a web application for running a tutoring operation. Its code currently has three main user areas:

| Area | Main purpose | Where to look |
|---|---|---|
| Staff portal | Manage students, families, teachers, batches, schedules, lessons, homework, attendance, and operational messages | `web/src/app/(portal)/` |
| Student area | Let a signed-in student see their home, schedule, lesson plan, homework, notes, and messages | `web/src/app/(student)/` |
| Homework hand-in | Let a family use a private link to submit homework without signing in | `web/src/app/h/[code]/` |

Teacher access is represented in the portal and in role checks. A teacher can be a distinct viewer with restrictions that differ from staff. The distinction is made in [auth.ts](../web/src/lib/auth.ts); database permissions also matter, so this is a topic to trace during the deeper review.

The product centers on a few connected concepts:

- A **student** belongs to a family and can have multiple **enrolments**, one per subject.
- An enrolment may be assigned to a **batch**. A batch has a teacher, subject, year group, and one or more weekly slots.
- A batch has its own lesson progress, class sessions, attendance, and homework activity.
- The lesson library holds planned lessons and worksheet references; class work uses that material over time.
- Google Drive stores files such as worksheets and submissions; the database stores the application records and file references.

For the full business glossary, see section 2 of [the project guide](01-project-guide.md). For feature-level explanations, use the guides listed in [Help/README.md](README.md).

## 2. System map

```mermaid
flowchart LR
    Browser[Browser]
    Middleware[Next.js middleware\nchecks session claims and refreshes cookies]
    App[Next.js App Router\nportal, student, hand-in, API routes]
    Viewer[Application checks\ngetViewer / requireStaff / requireAdmin]
    Supabase[Supabase\nAuth and Postgres]
    RLS[Postgres rules\nRLS, functions, triggers, constraints]
    Google[Google APIs\nDrive, Meet, Classroom]
    Vercel[Vercel\nweb hosting and scheduled cron]

    Browser --> Middleware --> App
    App --> Viewer
    Viewer --> Supabase
    Supabase --> RLS
    App --> Google
    Vercel -. hosts .-> App
    Vercel -. scheduled request .-> App
    App --> Browser
```

The typical signed-in request works like this:

1. The browser requests a page or submits a form.
2. Middleware checks the Supabase login claims and refreshes session cookies when needed. Some routes are public, including login, auth, hand-in links, and the cron endpoint.
3. A page, server action, or route handler runs in the Next.js server. `getViewer()` identifies the signed-in user as staff or teacher; helper functions such as `requireAdmin()` gate restricted operations.
4. The server uses the Supabase SSR client for database work. Postgres RLS and function permissions provide another authorization boundary for database operations.
5. When a flow needs a Drive file, server-only Google API code performs the operation. File downloads are served through app routes where the code calls for that access pattern.
6. Next.js returns the page or action result and can revalidate affected pages.

The exact path varies by feature. For example, some writes use regular Supabase table operations and some use Postgres RPC functions. A public hand-in request also has a different entry point and security model from a staff page.

## 3. Technology map

| Technology | Current role in this repo | Starting point |
|---|---|---|
| Next.js 15 App Router | Page routing, server rendering, server actions, and route handlers | `web/src/app/`, `web/package.json` |
| React 19 | UI components and interactive browser behavior | `web/src/app/`, `web/src/components/` |
| TypeScript | Application language and type checking | `web/tsconfig.json` |
| CSS and CSS Modules | Global styles and component/page styles | `web/src/app/globals.css`, `*.module.css` |
| Supabase Auth and Postgres | Login, relational data, RLS, SQL functions, and migrations | `web/src/lib/supabase/`, `supabase/migrations/` |
| `@supabase/ssr` | Supabase client integration with Next.js cookies and server rendering | `web/src/lib/supabase/server.ts`, `web/src/middleware.ts` |
| Google APIs | Drive file storage and Google Meet/Classroom-related workflows | `web/src/lib/google/` |
| Vercel | Deployment configuration and scheduled Meet check | `web/vercel.json`, `web/src/app/api/cron/meet-check/` |
| Node test runner and SQL test runner | Focused TypeScript logic tests and database behavior tests | `web/package.json`, `Automation Testing/` |

The dependency manifest is the best compact inventory: [web/package.json](../web/package.json). This project does not have a separate backend service in the repo; much of the server-side application logic lives in Next.js and in Postgres functions.

## 4. Architectural decisions to review

These are useful starting hypotheses. During the review, check each one against the code and the project’s current needs.

| Decision | Evidence in the repo | Tradeoff or question to explore |
|---|---|---|
| Use Next.js as both the web UI and application server | App Router pages, server actions, and route handlers are under `web/src/app/` | Keeps the app in one deployment; review server-action boundaries, request size/time limits, and separation of responsibilities. |
| Use Supabase for Auth and Postgres | Supabase SSR clients, auth helpers, SQL migrations, RLS, and RPC calls | Centralizes data and access rules; makes migration discipline and understanding SQL security important. |
| Enforce access in both app code and the database | `requireStaff()` / `requireAdmin()` in `web/src/lib/auth.ts`; policies in `supabase/migrations/` | Provides layered checks; review that both layers agree and that public flows have narrow permissions. |
| Store uploaded files in Google Drive and keep references in Postgres | `web/src/lib/google/drive.ts` and database file-reference records | Uses existing Drive workflows; introduces external API credentials, folder ownership, cleanup, and environment-isolation concerns. |
| Keep staff, student, and public hand-in experiences as distinct route areas | `(portal)`, `(student)`, and `/h/[code]` route groups | Allows tailored user experiences; increases the number of authentication and authorization paths to keep consistent. |
| Evolve schema through ordered SQL migrations | `supabase/migrations/` | Makes database changes reviewable in Git; requires checking that staging and production have applied the intended sequence. |

The project guide and prior audit documents record reasons and historical findings. Treat those as context; confirm them against current implementation and current deployment settings as the review proceeds.

## 5. Quick code tour

Use these files to make the diagram concrete:

- **Request gate:** [middleware.ts](../web/src/middleware.ts) — session claims, cookie refresh, and public route prefixes.
- **User identity and role:** [auth.ts](../web/src/lib/auth.ts) — staff/teacher viewer resolution and access helpers.
- **Database client:** [server.ts](../web/src/lib/supabase/server.ts) — request-scoped Supabase client using cookies.
- **Database access rules:** [20260928000003_security.sql](../supabase/migrations/20260928000003_security.sql) — initial RLS setup; later migrations add or refine rules.
- **Feature example:** `web/src/app/(portal)/lesson-library/actions.ts` — a server action that checks admin access, reads/writes Supabase, calls database functions, and coordinates Drive file cleanup.
- **Drive integration:** [drive.ts](../web/src/lib/google/drive.ts) — server-only Drive API operations.
- **Deployment hook:** [vercel.json](../web/vercel.json) and `web/src/app/api/cron/meet-check/route.ts` — scheduled request configuration and handler.

## 6. Questions to keep beside you

As you read, answer these in your own words. It is fine to leave answers open for the later deep dives.

1. Which user types can sign in, and how does the app tell them apart?
2. Where is a permission checked: middleware, application code, Postgres, or more than one place?
3. Which data belongs in Postgres, and which files live in Drive?
4. What changes when a workflow uses a SQL function instead of multiple table calls?
5. Which parts of the system are deployed together, and which depend on external services?
6. Which documented decisions still feel right for the product, and which deserve evidence or a closer look?

## Snapshot note

This guide was written from the current checkout. The working tree contains uncommitted code, documentation, migration, and test changes, along with deleted files under `Lesson Planner/`. During the review, we should treat that work as a separate snapshot and compare it with the committed baseline and Git history.
