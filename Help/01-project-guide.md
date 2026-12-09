# PencilMaths-Admin — Project Help Guide

> **Living document.** Update this file every time you change the project (see [How to update this guide](#15-how-to-update-this-guide)).
> Keep it in the repository at `PencilMaths-Admin/Help/01-project-guide.md` and commit it together with the change it describes.

| | |
|---|---|
| **Last updated** | 8 December 2026 |
| **Current stage** | Pieces 1–10 done, plus Students, Teachers, Batches, dashboard, Enquiries and the WhatsApp homework feature (Phases 1–5). Teacher login, Settings menu and Bulk import (Staging). Next: staff invites (Part 9.3) and audit log. |
| **Where this guide lives** | `PencilMaths-Admin/Help/01-project-guide.md` (master copy). A copy is kept in the Claude project's files. |
| **Reference project** | `pencil-maths-portal-phase1/pencil-portal` (the original phase 1 portal, used as a guide; we do not edit it) |

---

## Contents

1. [What this project is](#1-what-this-project-is)
2. [Key business terms](#2-key-business-terms)
3. [Technology used and why](#3-technology-used-and-why)
4. [Project folder layout](#4-project-folder-layout)
5. [Setting up on a new computer](#5-setting-up-on-a-new-computer)
6. [The database (Supabase)](#6-the-database-supabase)
7. [The web app (Next.js)](#7-the-web-app-nextjs)
8. [The login page in detail](#8-the-login-page-in-detail)
9. [Design system: colours and layout rules](#9-design-system-colours-and-layout-rules)
10. [Everyday workflow](#10-everyday-workflow)
11. [Git: saving your work](#11-git-saving-your-work)
12. [Troubleshooting](#12-troubleshooting)
13. [Decisions we made and why](#13-decisions-we-made-and-why)
14. [Roadmap: what comes next](#14-roadmap-what-comes-next)
15. [How to update this guide](#15-how-to-update-this-guide)
16. [Glossary of technical terms](#16-glossary-of-technical-terms)
17. [Change log](#17-change-log)

---

## 1. What this project is

**PencilMaths-Admin** is the internal web portal for the Pencil Maths operations team. Pencil Maths is a tutoring business that teaches children (school years 3–13) in small groups.

**Who uses it:** office staff only, not parents, students or (yet) teachers. Every staff member has one of three roles:

| Role | Who | Purpose |
|---|---|---|
| `admin` | Owners / managers | Everything, including managing staff accounts |
| `operations` | Office team | Day-to-day work: students, enquiries, class updates |
| `head_teacher` | Lead teacher | Assigning teachers, checking lesson plans and marks |

**What the portal will do** (based on the phase 1 reference project):

| Module | What it does | Status in PencilMaths-Admin |
|---|---|---|
| Sign in | Invite-only login, password reset | Login page designed; not yet connected |
| Dashboard | Student counts by status; students waiting for a teacher or batch | Not started |
| Students | List, search, filters, profile (overview, family, notes), add/edit | Not started |
| Teachers | List, profile, add/edit | Not started |
| Batches | Small groups with weekly class times, lesson plan, attendance, homework | Not started |
| Class updates | Logging each class a teacher reports | Not started |
| Enquiries | A parent's journey from first contact to enrolment | Not started |
| Import | Loading students from a spreadsheet (.xlsx or CSV) | ✅ Settings › Bulk import (Staging), guide 16 |
| **Admin module** | Manage staff, subjects, curriculum; audit log | Planned (main goal of this project) |

---

## 2. Key business terms

Understanding these words makes the rest of the project easy to follow.

| Term | Meaning | Example |
|---|---|---|
| **Student** | A child being tutored. Has a year group (3–13) and a status. | Aisha Khan, Year 9 |
| **Student status** | Where the student is in their journey: `active`, `trial`, `paused`, `leaving`, `left` | Trial = first few weeks |
| **Family** | Groups brothers and sisters together. | "Khan family" |
| **Guardian** | A parent or carer's contact details, stored on the family (not the student) so a future teacher login can be blocked from seeing them. | Mother, phone, email |
| **Subject** | `maths`, `science`, `english`, `eleven_plus` (11+ Prep) | Maths |
| **Enrolment** | **One student taking one subject.** A student taking Maths and Science has two enrolments. Each enrolment can have a teacher and a batch. | Aisha → Maths |
| **Teacher** | Teaches one subject to a range of year groups. | Maths, Years 7–11 |
| **Batch** | A small class (up to about 3 students) with one teacher, one subject and fixed weekly times. | B-004: Maths Year 9, Tue & Thu 17:00 |
| **Batch slot** | One weekly class time of a batch (weekday + start time, UK time). | Tuesday 17:00 |
| **Curriculum topic** | A topic in the default lesson plan for a subject. When a batch is created, it gets its own copy. | "Pythagoras' theorem" |
| **Class session** | One class that actually happened, with attendance. | B-004 on 3 Oct 2026 |
| **Enquiry** | A parent asking about lessons, before the child is a student. | E-201 |
| **Staff** | A person who can sign in to the portal. | You |

**The most important idea:** *enrolment* vs *batch*. An enrolment says "this student takes this subject". A batch is "the group they sit in, with a teacher and class times". A student can be enrolled but not yet in a batch: the dashboard highlights these students.

---

## 3. Technology used and why

| Tool | What it is | Why we use it | Installed how |
|---|---|---|---|
| **Node.js (LTS)** | Runs JavaScript on your computer | Needed to run Next.js | Installer from nodejs.org |
| **npm** | Downloads libraries | Comes with Node.js | Automatically with Node |
| **Git** | Tracks every change to the code | Undo mistakes, see history, share code | Installer from git-scm.com |
| **VS Code** | Code editor with a built-in terminal | Edit files and run commands in one window | Installer from code.visualstudio.com |
| **Next.js 15** | Framework for building web apps with React | Pages, routing, server code in one project | Downloaded by `create-next-app` into the project |
| **React 19** | Library for building user interfaces | Comes with Next.js | Downloaded with Next.js |
| **TypeScript** | JavaScript with types | Catches mistakes before the app runs | Chosen during `create-next-app` |
| **ESLint** | Code checker | Warns about mistakes as you type | Chosen during `create-next-app` |
| **Supabase** | Hosted Postgres database + user login service | Database, sign-in and security in one place | **Website, nothing to install** (supabase.com) |
| **Plain CSS / CSS Modules** | Styling | Simple, no extra tools to learn | Built into Next.js |

> **Note:** Next.js and Supabase are *not* installed on the computer like normal programs. Next.js is downloaded into the project's `web\node_modules` folder by npm. Supabase runs in the cloud and you use it through its website.

---

## 4. Project folder layout

```
PencilMaths-Admin/                 ← the project folder (one Git repository)
├── .git/                          ← Git's history (hidden; never edit)
├── Help/                          ← help guides
│   ├── README.md                  ← index of all guides (start here)
│   ├── 01-project-guide.md        ← this guide (setup, workflow, decisions, roadmap, change log)
│   ├── 02-database-supabase.md    ← database scripts and tables
│   ├── 03-core-admin-screens.md   ← Staff, Subjects, Teachers, Batches, Students, dashboard, Vercel
│   ├── 04-enquiries.md            ← Enquiries (leads)
│   ├── 05-gdrive-setup.md         ← Google Drive: Google Cloud setup and secrets
│   ├── 06-gdrive-code.md          ← Google Drive: how the code works
│   ├── 07-gdrive-student-folders.md ← a Drive folder per student
│   ├── 08-homework-handin-link.md ← WhatsApp hand-in link (families upload homework)
│   └── 09-homework-marking.md     ← set and mark homework on the batch page
├── supabase/
│   ├── migrations/                ← database scripts, run in order
│   │   ├── 20260928000001_schema.sql
│   │   ├── 20260928000002_views_and_functions.sql
│   │   ├── 20260928000003_security.sql
│   │   ├── 20260928000004_student_functions.sql
│   │   └── AI/                    ← AI database scripts (question bank, …), run in date order with the others
│   └── seed.sql                   ← subjects + curriculum topics (reference data)
└── web/                           ← the Next.js app
    ├── package.json               ← app's name, commands and libraries
    ├── package-lock.json          ← exact library versions (commit it)
    ├── node_modules/              ← downloaded libraries (NOT committed; recreate with npm install)
    ├── .gitignore                 ← tells Git which files to skip
    ├── next.config.ts             ← Next.js settings
    ├── tsconfig.json              ← TypeScript settings (defines the @/ shortcut)
    ├── public/                    ← images and files served as-is
    └── src/
        ├── app/                   ← every folder here is a web address (route)
        │   ├── layout.tsx         ← frame around every page (font, title)
        │   ├── page.tsx           ← "/" home page; currently redirects to /login
        │   ├── globals.css        ← colours (design tokens) and base styles
        │   ├── favicon.ico        ← browser tab icon
        │   └── login/             ← "/login"
        │       ├── page.tsx       ← page layout + brand panel
        │       ├── LoginForm.tsx  ← the form (runs in the browser)
        │       ├── actions.ts     ← runs on the server when the form is sent
        │       └── login.module.css ← login page styles
        └── components/
            └── icons.tsx          ← shared line icons
```

**Rule of thumb:** a folder inside `src/app` with a `page.tsx` becomes a web page. `src/app/login/page.tsx` → `http://localhost:3000/login`.

**Why the app lives in `web/`:** npm does not allow capital letters in app names, so `PencilMaths-Admin` cannot be the app folder itself. Keeping the app in `web/` also leaves room for `supabase/` and `Help/` beside it.

---

## 5. Setting up on a new computer

Follow these steps in order. Windows is assumed.

### 5.1 Install the tools

1. **Node.js LTS** from https://nodejs.org (accept defaults).
2. **Git** from https://git-scm.com (accept defaults).
3. **Visual Studio Code** from https://code.visualstudio.com.

Check in PowerShell (or the VS Code terminal):

```powershell
node -v          # e.g. v22.x.x
npm -v           # e.g. 10.x.x
git --version    # e.g. git version 2.x
```

If one says *"not recognized"*, close and reopen the terminal; if it still fails, reinstall that tool.

First-time Git setup (once per computer):

```powershell
git config --global user.name "Your Name"
git config --global user.email "you@example.com"
```

### 5.2 Get the project

- **If the project is on GitHub** (later): `git clone <repository-url>`
- **If you have the folder:** copy `PencilMaths-Admin` to your computer.

Open it in VS Code: **File → Open Folder → PencilMaths-Admin**, then click **Yes, I trust the authors**.

### 5.3 Install the app's libraries

Open the terminal (**Ctrl+`**) and run:

```powershell
cd web
npm install
```

This recreates `node_modules` from `package.json` and `package-lock.json`.

### 5.4 Set up the database

See [section 6](#6-the-database-supabase). A new developer normally uses their **own** Supabase project for practice, so they never damage real data.

### 5.5 Connection settings (from Piece 5)

From Piece 5 onwards the app needs a file `web\.env.local` with your Supabase details. This file is **never committed to Git** (it holds keys; `.env*` is already in `web/.gitignore`).

**Step 1. Install the Supabase libraries** (in `PencilMaths-Admin\web`):

```powershell
npm install @supabase/supabase-js @supabase/ssr
```

`supabase-js` talks to the database; `ssr` keeps the signed-in user in browser cookies so server code can see who they are. These are the same libraries the reference project uses.

**Step 2. Copy your project's address and public key**

1. Open https://supabase.com/dashboard and choose the **PencilMaths-Admin** project.
2. Click **Connect** at the top (or **Project Settings → API Keys**).
3. Copy the **Project URL** (looks like `https://abcdefgh.supabase.co`).
4. Copy the **anon / publishable** key (older projects call it `anon` `public`; newer ones show a key starting `sb_publishable_`). Either works.

> ⚠️ Never copy the **service_role** / **secret** key into the app. It ignores all security rules.

**Step 3. Create `web\.env.local`**

In VS Code, right-click the `web` folder → **New File** → `.env.local`, and paste (with your own values):

```
NEXT_PUBLIC_SUPABASE_URL=https://abcdefgh.supabase.co
NEXT_PUBLIC_SUPABASE_ANON_KEY=paste-the-anon-or-publishable-key-here
NEXT_PUBLIC_SITE_URL=http://localhost:3000
```

No quotes and no spaces around `=`. `NEXT_PUBLIC_` means the value may be sent to the browser, which is safe for these three.

**Step 4. Add the server connection helper**

Create `web\src\lib\supabase\server.ts` (same as the reference project):

```ts
import { createServerClient, type CookieOptions } from '@supabase/ssr';
import { cookies } from 'next/headers';

type CookieList = { name: string; value: string; options: CookieOptions }[];

// Use this in server code (pages, server actions) to talk to Supabase as the signed-in user.
export async function createClient() {
  const cookieStore = await cookies();
  return createServerClient(process.env.NEXT_PUBLIC_SUPABASE_URL!, process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!, {
    cookies: {
      getAll: () => cookieStore.getAll(),
      setAll: (list: CookieList) => {
        try { list.forEach(({ name, value, options }) => cookieStore.set(name, value, options)); }
        catch { /* called from a Server Component; the middleware refreshes the session instead */ }
      },
    },
  });
}
```

**Step 5. Restart the app.** `.env.local` is only read when the app starts: press **Ctrl+C** in the app terminal, then `npm run dev` again.

**Step 6. Check the connection** with a temporary page `web\src\app\check\page.tsx`:

```tsx
import { createClient } from '@/lib/supabase/server';

// Temporary page to prove the app can reach Supabase. Delete after Piece 5.
export default async function Check() {
  const supabase = await createClient();
  const { data, error } = await supabase.from('subjects').select('name');
  if (error) return <p>Not connected: {error.message}</p>;
  return <p>Connected to Supabase. Subjects visible: {data.length}</p>;
}
```

Open http://localhost:3000/check (type the address directly; the home page still goes to `/login`).

| You see | Meaning |
|---|---|
| `Connected … Subjects visible: 0` | ✅ Working. It shows 0 because row-level security (section 6.7) only lets signed-in staff read subjects. You will see 4 after Piece 6 (real sign-in). |
| `Invalid API key` | Wrong key copied, or the app was not restarted after editing `.env.local` |
| `fetch failed` / `ENOTFOUND` | Wrong Project URL, or no internet |
| `supabaseUrl is required` | `.env.local` is missing, misnamed, or not in the `web` folder |

**Step 7. Save your work.** Run `git status` and make sure `.env.local` is **not** listed (it must stay private). Then commit (section 11.2), e.g. `Connect app to Supabase`.

### 5.6 Run the app

```powershell
cd web          # if not already there
npm run dev
```

Open http://localhost:3000. You should be taken to the login page.

---

## 6. The database (Supabase)

### 6.1 Create the Supabase project

1. Sign up at https://supabase.com.
2. **New project**
   - **Name:** `PencilMaths-Admin` (our development project)
   - **Database password:** click **Generate** and store it safely (password manager).
   - **Region:** London (West EU / eu-west-2) — keeps UK pupils' data in the UK.
   - **Plan:** Free (for development)
3. Wait 1–2 minutes for it to finish setting up.

### 6.2 Run the database scripts

Run each file **once**, **in this order**, using **SQL Editor → New query → paste → Run**:

| Order | File | What it creates |
|---|---|---|
| 1 | `migrations/20260928000001_schema.sql` | All 20 tables, value lists (enums), ID number sequences, triggers that keep data consistent |
| 2 | `migrations/20260928000002_views_and_functions.sql` | Summary views (`student_list`, `student_stats`, `batch_list`) and `expected_classes()` |
| 3 | `migrations/20260928000003_security.sql` | Row-level security: only active staff can read or change anything |
| 4 | `migrations/20260928000004_student_functions.sql` | `save_student()` (saves a student, guardian and subjects in one go), "student left" trigger, `teacher_list` view |
| 5 | `seed.sql` | Reference data: 4 subjects and 54 curriculum topics |

How to copy a file: open it in VS Code → **Ctrl+A** → **Ctrl+C** → paste into the SQL Editor with **Ctrl+V** → **Run**. Wait for *"Success. No rows returned"* before the next file.

If Supabase warns about tables without row-level security while running file 1, choose to run anyway: file 3 switches security on.

### 6.3 What `seed.sql` contains (and why we ran it)

`seed.sql` holds **reference data only**: no students, teachers, parents or staff. It is safe to run more than once (existing rows are skipped).

- **Subjects (4):** Maths, Science, English, 11+ Prep. **Required**: you cannot save a teacher or student without a subject.
- **Curriculum topics (54):** Maths 16, Science 14, English 12, 11+ Prep 12. Copied into each new batch as its lesson plan.

> **To do:** the topics are a generic UK curriculum written by the original developer. Ask the person who owns the teaching plan to review them.

### 6.4 Check the database is correct

Run in a new SQL query:

```sql
-- Expect: BASE TABLE 20, VIEW 4
select table_type, count(*)
from information_schema.tables
where table_schema = 'public'
group by table_type;

-- Expect: maths 16, science 14, english 12, eleven_plus 12
select subject_id, count(*) from curriculum_topics group by subject_id;
```

In **Table Editor**, `subjects` has 4 rows and every other table is empty.

### 6.5 The tables at a glance

```
staff ── one row per person who can sign in (linked to Supabase Auth users)

families ─< guardians                 (parent contacts)
families ─< students ─< enrolments >─ subjects
                            ├──> teachers  (optional until assigned)
                            └──> batches   (optional; teacher copied from batch)

teachers ─< batches ─< batch_slots       (weekly times)
                 ├─< batch_topics        (lesson plan)
                 ├─< class_sessions ─< attendance
                 └─< homework_sheets ─< homework_results

enquiries ─< enquiry_subjects, enquiry_events
students  ─< student_notes
file_links  (Google Drive folder links, ready for phase 2)
```

`─<` means "one to many" (one family has many students).

### 6.6 Automatic rules inside the database

The database enforces these itself, whichever screen changes the data:

- ID numbers are generated: students `PM-1001…`, teachers `T001…`, batches `B-001…`, enquiries `E-201…`.
- A student can have only one open enrolment per subject.
- An enrolment's batch must be the same subject; its teacher is set from the batch automatically.
- When a student's status becomes `left`, they lose their batch places and `left_on` is filled in.
- A new batch automatically receives a copy of the curriculum topics; topic 1 is set to "in progress".
- `updated_at` columns update themselves on every change.

### 6.7 Security (row-level security)

Every table has a rule: **only a signed-in user with an active row in `staff` can read or change data.** Someone who signs in but is not in `staff` sees nothing. Only `admin` users can change the `staff` table.

> Roles (`operations`, `head_teacher`) are stored but not yet enforced differently. That is part of the admin module work.

**Teachers** (since 27 Oct 2026) are not staff: a teacher login gets its own rules that show only that teacher's open batches and the students in them, and nothing about families, enquiries or other staff. Date of birth and the hand-in code on `students` can't be read directly by anyone signed in; staff read them through `student_private()`. See guide 15.

---

## 7. The web app (Next.js)

### 7.1 How the app was created

From `PencilMaths-Admin` in the VS Code terminal:

```powershell
npx create-next-app@15 web
```

| Question | Answer | Reason |
|---|---|---|
| TypeScript? | Yes | Catches mistakes early; reference project uses it |
| ESLint? | Yes | Code checking |
| Tailwind CSS? | No | We use plain CSS (simpler, matches reference project) |
| `src/` directory? | Yes | Same layout as the reference project |
| App Router? | Yes | Modern Next.js routing |
| Turbopack for `next dev`? | Yes | Faster reloads |
| Customize import alias? | No | Keep the default `@/*` |

`@15` pins Next.js version 15 to match the reference project (version 16 renames some files, e.g. `middleware.ts`).

### 7.2 Important files

| File | Purpose |
|---|---|
| `web/package.json` | Lists the app's commands (`dev`, `build`, `start`, `lint`) and libraries |
| `web/tsconfig.json` | TypeScript settings; defines `@/` as a shortcut for `web/src/` |
| `web/src/app/layout.tsx` | The frame around every page. Loads the Geist font, sets the browser tab title (`Sign in · Pencil Maths Admin`), language `en-GB`, mobile viewport, and asks search engines not to index the portal |
| `web/src/app/page.tsx` | The home page `/`. For now it immediately redirects to `/login` (on the server, so there is no loading flash). It will become the dashboard |
| `web/src/app/globals.css` | Design tokens (colours) and base styles used by every page |
| `web/src/components/icons.tsx` | Shared icons drawn inline as SVG (no icon library needed) |

### 7.3 Server code vs browser code

Next.js runs code in two places:

| Where | Marked by | Used for | Example |
|---|---|---|---|
| **Server** (default) | Nothing, or `'use server'` for actions | Reading the database, checking passwords, secrets | `login/page.tsx`, `login/actions.ts` |
| **Browser** | `'use client'` at the top of the file | Clicks, typing, showing/hiding things | `login/LoginForm.tsx` |

Keep as much as possible on the server; only use `'use client'` when something needs to react to the user.

### 7.4 Commands

Run these in `PencilMaths-Admin\web`:

| Command | What it does |
|---|---|
| `npm run dev` | Starts the app for development at http://localhost:3000, with hot reload |
| `npm run build` | Builds the production version (also checks all types; good final check) |
| `npm run start` | Runs the production build |
| `npm run lint` | Checks the code with ESLint |
| `npm install` | Downloads the libraries listed in `package.json` |

---

## 8. The login page in detail

**Address:** http://localhost:3000/login

### 8.1 What it looks like

- **Desktop (1024 px and wider):** split screen.
  - **Left:** indigo brand panel with a grid-paper texture and large faded maths symbols (+ ÷ × π √ ∑ = %). Shows the logo, the headline *"Every student, class and teacher. One place."* and three feature cards (Students & families, Batches & classes, Homework & progress), plus a copyright line.
  - **Right:** the sign-in form, sitting directly on the page.
- **Phone / tablet (below 1024 px):** the brand panel is hidden. The logo sits above a white rounded card containing the form.

The design was inspired by the existing PencilMaths admin sidebar (indigo accent, slate greys, large rounded corners, bold headings).

### 8.2 What the form does

| Feature | Detail |
|---|---|
| **Sign in mode** | Email + password + *Sign in* button |
| **Reset mode** | Click *Forgot password?* → the same card shows only email + *Send reset link* + *Back to sign in* |
| **Show/hide password** | Eye button inside the password box |
| **Email remembered** | The email stays filled in after an error and carries over to reset mode |
| **Loading state** | Button shows a spinner and *Please wait…* while the server responds |
| **Messages** | Red box for errors, green box for success |
| **Invitation note** | *"Access is by invitation only. Ask an admin if you need an account."* |

> **Current limitation:** sign-in and reset are **not connected to Supabase yet**. The server checks that the email and password are filled in and look valid, then shows *"Sign-in is not connected yet…"*. Piece 5 connects it.

### 8.3 The four files and how they work together

```
browser                                   server
───────                                   ──────
login/page.tsx  (layout, brand panel) ◄── rendered on the server
   └─ LoginForm.tsx ('use client')
         │ user clicks "Sign in"
         │ form data (email, password) ─────────► actions.ts → signIn()
         │                                         checks the input
         │ ◄──────────── { error } or { ok } ─────  (Piece 5: asks Supabase)
         └─ shows the message
login.module.css  styles for all of the above
```

| File | What to know |
|---|---|
| `login/page.tsx` | Server component. Builds the two-column layout and brand panel. Sets the tab title to *Sign in*. Feature cards come from the `FEATURES` list at the top: edit that list to change them. |
| `login/LoginForm.tsx` | Client component. Holds the mode (`signin`/`reset`), show-password and email state. Uses React's `useActionState` to send the form to the server actions and receive their result (`state`) and loading flag (`pending`). |
| `login/actions.ts` | `'use server'`. `signIn()` and `sendReset()` read the form, validate it and return `{ error }` or `{ ok }`. Validation also happens here (not only in the browser) because the browser can be bypassed. |
| `login/login.module.css` | A **CSS Module**: class names are private to this page, so `.card` here cannot clash with a `.card` elsewhere. Used in code as `styles.card`. |

### 8.4 Accessibility and mobile details

- Every input has a visible `<label>`.
- Error messages use `role="alert"` so screen readers announce them.
- Inputs use 16 px text so iPhones don't zoom in when tapping a field.
- Buttons and the eye toggle are at least 44 px tall (comfortable finger size).
- Keyboard focus shows a clear indigo ring.
- `autocomplete` attributes let password managers fill the form.
- Respects the phone's safe area (notch) and *reduced motion* setting.

### 8.5 How to test it

1. Run `npm run dev` and open http://localhost:3000 (redirects to `/login`).
2. **Phone view:** press **F12**, then **Ctrl+Shift+M**, choose e.g. *iPhone 12 Pro*.
3. Enter an email and password → *Sign in* → you should see the "not connected yet" message and the email stays filled in.
4. Click *Forgot password?* → reset form; *Back to sign in* returns.
5. Click the eye icon → password becomes visible.

### 8.6 Password reset

How "Forgot password" works (Piece 6).

#### Overview

```
/login  "Forgot password"  →  sendReset()  →  Supabase emails a link
                                                     ↓
/reset-password  ←  /auth/accept (reads the sign-in from the link)  ←  user clicks link
       ↓
updatePassword()  →  password saved  →  home page (signed in)
```

1. The user enters their email on the login page.
2. Supabase emails them a one-time link.
3. The link opens `/auth/accept` (the same page invite emails use), which signs them in for this browser.
4. `/reset-password` lets them choose a new password, then sends them to the home page.

(Until 3 Nov 2026 the link went to `/auth/callback`. Nothing used that page any more, so it was removed.)

#### Supabase settings

**Authentication → URL Configuration**

| Setting | Value | Why |
|---|---|---|
| Site URL | `http://localhost:3000` | Default address used in emails |
| Redirect URLs | `http://localhost:3000/**` | Supabase only sends users to listed addresses |

Add the live address (e.g. `https://portal.pencilmaths.com/**`) when the site goes live.

#### Files

| File | Job |
|---|---|
| `web/src/app/login/actions.ts` → `sendReset` | Asks Supabase to send the reset email |
| `web/src/app/auth/accept/page.tsx` | Landing point for the email link (invites and resets); signs the user in |
| `web/src/app/auth/confirm/route.ts` | Not used yet. Kept for when we send emails through our own email service (custom SMTP) |
| `web/src/app/reset-password/page.tsx` | The "Choose a new password" screen |
| `web/src/app/reset-password/actions.ts` → `updatePassword` | Checks and saves the new password |

#### The code, briefly

**`sendReset`** (login/actions.ts)

```ts
await supabase.auth.resetPasswordForEmail(email, {
  redirectTo: `${await siteUrl()}/auth/accept`,
});
```

- `resetPasswordForEmail` makes Supabase send the email.
- `redirectTo` is where the link leads: `/auth/accept`, then `/reset-password`.
- The same message is shown whether the email exists or not, so strangers can't find out who has an account.

**`/auth/accept`** (page.tsx)

- The link carries the sign-in in the address after `#`. The page saves it with `setSession`, clears it from the address bar, then goes to `/reset-password`.
- If the link was already used or has run out, it says so and offers a new link.

**`/reset-password`** (page.tsx)

- Runs `getUser()`; if nobody is signed in (link not used), redirects to `/login`.
- Shows two password fields and any `?error=` message from the address bar.
- The form calls `updatePassword`.

**`updatePassword`** (reset-password/actions.ts)

```ts
if (password.length < 8) redirect('/reset-password?error=Use at least 8 characters.');
if (password !== confirm) redirect('/reset-password?error=The passwords do not match.');
await supabase.auth.updateUser({ password });
redirect('/');
```

- Checks length and that both fields match; errors come back to the page in the address.
- `updateUser({ password })` saves it for the signed-in user.
- Real errors are written to the terminal with `console.error`; the user sees a friendly message.

#### How to test

1. Sign out. On `/login`, click **Forgot password**, enter your email, send.
2. Open the email **in the same browser** and click the link.
3. On **Choose a new password**, save a new one → you land on the home page.
4. Sign out and sign in with the new password.

| Problem | Fix |
|---|---|
| No email | Check spam. Supabase's built-in email allows only a few per hour, and only to your Supabase team's addresses. |
| Link goes back to `/login` | Opened in a different browser, link already used, or the address is missing from **Redirect URLs**. Request a new link. |
| "Could not save the password" | Session expired; request a new link. Check the terminal for the real error. |

#### Later

- Style `/reset-password` to match the login page.
- Use a proper email service (custom SMTP) before going live, to lift the email limit.

---

## 9. Design system: colours and layout rules

All colours are defined once in `web/src/app/globals.css` as **CSS variables** ("design tokens"). Use the variable, never the raw colour code, so the look can be changed in one place.

| Token | Colour | Used for |
|---|---|---|
| `--brand` | `#4f46e5` (indigo) | Buttons, links, focus, logo |
| `--brand-strong` | `#4338ca` | Button hover, gradients |
| `--brand-deep` | `#312e81` | Dark end of the brand panel gradient |
| `--brand-ring` | indigo at 18% | Focus ring around inputs |
| `--bg` | `#f8fafc` | Page background |
| `--surface` | `#ffffff` | Cards and inputs |
| `--border` / `--border-strong` | `#e2e8f0` / `#cbd5e1` | Borders, hover borders |
| `--text` | `#0f172a` | Main text |
| `--muted` | `#64748b` | Secondary text |
| `--subtle` | `#94a3b8` | Placeholders, icons |
| `--danger`, `--danger-soft`, `--danger-border` | reds | Error messages |
| `--ok`, `--ok-soft`, `--ok-border` | greens | Success messages |

**Layout rules used so far:**

- **Breakpoints:** 480 px (larger card padding), 1024 px (desktop split layout).
- **Corner radius:** 14 px inputs/buttons, 24 px cards, 18 px feature cards.
- **Font:** Geist (loaded by `layout.tsx`), falling back to the system font.
- **Mobile first:** styles are written for phones, then `@media (min-width: …)` adds the desktop layout.

Example of using a token in CSS:

```css
.myButton { background: var(--brand); color: #fff; }
.myButton:hover { background: var(--brand-strong); }
```

---

## 10. Everyday workflow

### 10.1 Start working

1. Open VS Code → **File → Open Folder → PencilMaths-Admin** (or File → Open Recent).
2. Open the terminal: **Ctrl+`** (backtick, above Tab). It opens in `PencilMaths-Admin`.
3. Start the app:
   ```powershell
   cd web
   npm run dev
   ```
4. **Ctrl+click** `http://localhost:3000`.
5. Open a **second terminal** with the **+** button for Git and other commands; leave the first one running the app.

### 10.2 Which folder for which command

Always check the folder shown in the prompt (`PS C:\...\PencilMaths-Admin\web>`) before running a command.

| Command type | Run in |
|---|---|
| `npm ...` (run dev, install, build) | `PencilMaths-Admin\web` |
| `git ...` | Anywhere inside `PencilMaths-Admin` (usually the top folder) |

Moving between folders: `cd web` (go into), `cd ..` (go up one level).

### 10.3 Making a change

1. Edit a file and save (**Ctrl+S**). The browser updates by itself (*hot reload*).
2. Check it on desktop and phone view (**F12**, **Ctrl+Shift+M**).
3. Update this guide (section 17 change log and any section affected).
4. Commit and push to the `staging` branch (section 11). Production only changes when you merge into `main`: see [13 Staging and Production](13-staging-and-production.md).

### 10.4 Stop working

Click the terminal running the app and press **Ctrl+C**. If asked `Terminate batch job (Y/N)?`, type **Y**.

---

## 11. Git: saving your work

### 11.1 Key ideas

- **Repository:** a folder Git tracks. Created with `git init`, which adds a hidden `.git` folder.
- **Commit:** a saved checkpoint of the project with a message.
- **Staging:** choosing which changes go into the next commit (`git add`).
- **`.gitignore`:** a list of files Git must not save (e.g. `node_modules`, `.next`, `.env*`).

### 11.2 The commit routine

From `PencilMaths-Admin`:

```powershell
git status                       # what has changed (red = not staged)
git add .                        # stage everything
git status                       # now green = staged
git commit -m "Short description of the change"
git log --oneline                # list of checkpoints
```

**Good commit messages** say what changed, in the present tense: `Add login page design`, `Fix email cleared after error`, `Update HELP guide for Piece 5`.

### 11.3 Never commit

- `web/node_modules/` (huge; recreated by `npm install`)
- `web/.next/` (build output)
- `web/.env.local` or any file with keys or passwords

These are already in `web/.gitignore`.

### 11.4 Seeing hidden `.git`

- File Explorer: **View → Show → Hidden items**.
- Terminal: `ls -Force`.
- Never edit or delete `.git`: it holds the whole history.

---

## 12. Troubleshooting

Problems we met while setting up, and their fixes.

| Message / symptom | Cause | Fix |
|---|---|---|
| `node` / `git` *is not recognized* | Terminal opened before install, or install failed | Close and reopen the terminal; reinstall if needed |
| Can't see a `.git` folder after `git init` | It is hidden | `ls -Force`, or Explorer → View → Show → Hidden items. Check with `git status` |
| `fatal: not a git repository` | Running Git outside the project | `cd` into `PencilMaths-Admin` |
| `npm error enoent Could not read package.json` | Running npm in the wrong folder (e.g. `PencilMaths-Admin` instead of `web`) | `cd web`, then run the command again |
| `npm warn deprecated eslint@9…` | Information only: ESLint 10 exists | Ignore. Next.js 15 is built for ESLint 9; do **not** upgrade |
| `A new version of create-next-app is available` | Next.js 16 exists | Ignore. We deliberately use version 15 |
| Can't name the app `PencilMaths-Admin` | npm forbids capital letters | App lives in the lowercase `web` folder |
| SQL: `… already exists` | That script was already run | Skip it and run the next file |
| SQL: `… does not exist` | A script was skipped or run out of order | Run the earlier script first |
| SQL: warning about tables without row-level security | File 1 creates tables before file 3 secures them | Run anyway; then run file 3 |
| `LF will be replaced by CRLF` | Windows vs Mac/Linux line endings | Harmless; ignore |
| `adding embedded git repository: web` | `web` got its own `.git` | Ask for help before continuing (remove `web\.git`, re-add) |
| `Terminate batch job (Y/N)?` after Ctrl+C | Windows asking to confirm stop | Type `Y` |
| Port 3000 already in use | App already running in another terminal | Use that one, or stop it with Ctrl+C |
| Browser shows old page | Cache | Refresh with Ctrl+Shift+R |
| `Invalid API key` / `supabaseUrl is required` | Supabase details missing or wrong in `web/.env.local` | See the table in section 5.5, step 6 |
| `git status` shows `?? supabase/` | The database scripts were never added to Git | `git add supabase` then commit (section 11.2) |

`npm warn` = information, keep going. `npm error` / `npm ERR!` = something failed; read the last lines.

---

## 13. Decisions we made and why

| # | Decision | Reason | Date |
|---|---|---|---|
| 1 | Build a **new project** (`PencilMaths-Admin`) instead of editing the downloaded phase 1 folder | Learn by building; keep the original as a clean reference | 3 Oct 2026 |
| 2 | **Next.js 15** (not 16) | Matches the reference project, so its code can be reused directly | 3 Oct 2026 |
| 3 | **Supabase** (Postgres + Auth) | Same as the reference project; database security built in | 3 Oct 2026 |
| 4 | Supabase region **London** | UK pupils' data stays in the UK | 3 Oct 2026 |
| 5 | Run the **schema migrations and `seed.sql`**, but **no test data** | `seed.sql` is reference data (subjects, curriculum), not dummy records | 3 Oct 2026 |
| 6 | App in a **`web/`** subfolder; `supabase/` and `docs/` beside it | npm naming rules; keeps database scripts and docs with the code | 3 Oct 2026 |
| 7 | **No Tailwind**; plain CSS + CSS Modules | Fewer tools to learn; matches reference project. Can be added later if we reuse the Tailwind admin sidebar | 3 Oct 2026 |
| 8 | **Inline SVG icons** (`components/icons.tsx`) instead of an icon library | No extra install; same look as lucide icons | 4 Oct 2026 |
| 9 | Login design: **split screen on desktop, single card on mobile**, indigo brand | Modern, mobile-friendly; inspired by the existing PencilMaths admin sidebar | 4 Oct 2026 |
| 10 | Home page **redirects to `/login` on the server** | Instant, no loading spinner flash (the old admin used a browser redirect) | 4 Oct 2026 |
| 11 | Work in the **VS Code terminal** | Files and commands in one window | 3 Oct 2026 |

---

## 14. Roadmap: what comes next

| Piece | Goal | Status |
|---|---|---|
| 1 | Learn what the app does | ✅ Done |
| 2 | Install Node.js, Git, VS Code | ✅ Done |
| 3 | Supabase project + database scripts | ✅ Done |
| 4 | Create project folder, Next.js app, first commit, login page design | ✅ Done |
| 5 | Connect the app to Supabase: install libraries, `.env.local`, show subjects from the database | ✅ Done |
| 6 | Real sign-in: invite yourself, add your `staff` row as `admin`, sign in/out, password reset links | ✅ Done |
| 7 | Protect pages: only signed-in staff can see the portal (middleware + layout check) | ✅ Done |
| 8 | App shell: sidebar navigation (mobile menu) and dashboard | ✅ Done (dashboard now interactive analytics) |
| 9 | Admin module: manage staff (list, role, deactivate) | ✅ Done, except 9.3 invite by email (skipped for now) |
| 10 | Admin module: subjects and curriculum topics | ✅ Done |
| — | Students, Teachers, Batches screens | ✅ Done |
| — | Enquiries (leads, convert to student) | ✅ Done |
| — | WhatsApp homework: Drive setup, student folders, hand-in link, marking (Phases 2–5) | ✅ Done |
| — | Teacher login: teachers see only their own batches and students | ✅ Done (Staging) |
| — | Settings menu (Staff moved there) and Bulk import from a spreadsheet | ✅ Done (Staging) |
| — | Extra classes: one-off classes such as catch-ups, with the clash check, a Meet room and a register (guide 24) | ✅ Built (Staging), to test |
| 9.3 | Invite staff by email | ⏭ Next |
| 11 | Audit log | Planned |
| — | Classes and attendance logging screen | Planned |

---

## 15. How to update this guide

Update this file **in the same commit** as the change it describes.

1. Update **Last updated** and **Current stage** at the top.
2. Change any section the work affects (e.g. new files in section 4, new commands in section 7.4, new problems in section 12, new decisions in section 13).
3. Tick off or add pieces in section 14.
4. Add an entry at the **top** of the change log (section 17) using this template:

```markdown
### YYYY-MM-DD — Short title
**Who:** your name
**What changed:**
- …
**Files added / changed / removed:**
- `path/to/file` — what and why
**How to check it works:**
- …
**Notes / follow-ups:**
- …
```

5. Commit: `git add .` → `git commit -m "…"`.

### 15.1 Adding help with Claude

You can also ask Claude, in the PencilMaths Admin project, to add new help information. Claude will:

1. Put the information in the right section of `Help/01-project-guide.md` (or add a new section and list it in Contents).
2. Update **Last updated** at the top and add a change log entry (section 17).
3. Share the updated file back in the project so the project's copy matches.

You then commit `Help/01-project-guide.md` as usual (section 11).

---

## 16. Glossary of technical terms

| Term | Meaning |
|---|---|
| **Terminal / PowerShell** | Text window where you type commands |
| **`cd`** | "Change directory": move into a folder (`cd web`) or up (`cd ..`) |
| **npm** | Node Package Manager: downloads libraries and runs project commands |
| **`npx`** | Runs a tool from npm without installing it permanently |
| **`package.json`** | The app's ID card: name, commands, libraries |
| **`node_modules`** | Folder of downloaded libraries; never edit or commit |
| **localhost:3000** | Your own computer, port 3000: where the dev app runs |
| **Hot reload** | The browser updates automatically when you save a file |
| **Component** | A reusable piece of interface written as a function (`LoginForm`) |
| **Server component** | Runs on the server; can read the database safely |
| **Client component** | Runs in the browser (`'use client'`); handles clicks and typing |
| **Server action** | A server function a form can call directly (`'use server'`) |
| **Route** | A web address; in Next.js, a folder in `src/app` |
| **CSS Module** | A `.module.css` file whose class names only apply to the file that imports it |
| **Design token** | A named value (e.g. `--brand`) used instead of a raw colour |
| **Migration** | A database script that changes the structure; run once, in order |
| **Seed** | Script that inserts starting/reference data |
| **Schema** | The structure of the database: tables, columns, rules |
| **View** | A saved query that behaves like a read-only table |
| **Trigger** | Database code that runs automatically when data changes |
| **RLS (row-level security)** | Database rules deciding which rows each user may see or change |
| **Enum** | A column that only allows values from a fixed list |
| **Environment variable** | A setting kept outside the code (e.g. in `.env.local`) |
| **Repository** | A folder tracked by Git |
| **Commit** | A saved checkpoint in Git |

---

## 17. Change log

Newest first.

### 2026-12-09 — Student page: Student details first and open; Areas to practise collapsible (no SQL)
**What changed:**
- Staff student page: the student form (**Student**, Parent or guardian, Subjects, Folder, with Save changes) now comes first, straight after the Drive folder prompt. **Student** starts open and can be closed; the others start closed as before. The section bar lists them first too.
- **Save changes** and **Cancel** are now inside the sections (each of Student, Parent or guardian, Subjects and Student folder has them, so the open section can always be saved; all parts save together). Add student keeps one button at the bottom.
- **Possible areas to practise** (AI branch) is now a section that opens and closes like the others, closed at first, with a summary ("2 to practise"). Staff and teacher views.
- Code: `students/[id]/page.tsx`, `students/StudentForm.tsx`, `students/PracticeAreasCard.tsx` (AI). Copy of the page without the AI card for the `staging` branch: `/mnt/project-files/student-page-collapse/staging-only/page.tsx` (updated).

**How to check it works:** open a student: the Student section is first and open; close it and reload the tab: it stays closed for the visit. Areas to practise opens and closes.

### 2026-12-09 — Question bank moved under Settings (admin menu, no SQL)
**What changed:**
- Admin menu: **Question bank** and **Skill list** are now under **Settings** (with Staff and Bulk import), and the Settings page has a tile for each. The page addresses (`/question-bank`, `/question-bank/skills`) are unchanged. Teachers keep their own **Question bank** link (they have no Settings).
- **Settings** in the menu is closed by default; the arrow next to it opens and closes it (it starts open only while one of its pages is in use). A teacher's Question bank works the same way.
- Code: `web/src/components/AppShell.tsx`, `web/src/app/(portal)/settings/page.tsx`.

**How to check it works:** as an admin, open Settings: four tiles. Open Question bank: Settings opens in the menu with Question bank highlighted; open Skill list: Skill list is highlighted. As a teacher, Question bank is still in the menu.

### 2026-12-09 — Staff menu fits small screens (no SQL)
**What changed:**
- The left menu now stays on screen from 768px wide (small or zoomed laptop screens, half-screen windows, tablets): 224px wide up to 1199px, the full 264px from 1200px. Before, anything under 1024px hid it behind a button.
- When the window is short, the menu links scroll and the name and Sign out stay at the bottom; links are a little tighter under 760px tall. Before, the lower links were cut off.
- Phones (under 768px) keep the top bar; its button now reads **☰ Menu**.
- Code: `web/src/components/AppShell.tsx`, `AppShell.module.css`. Same for admin, office and teacher logins.

**How to check it works:** make the browser window about 900px wide and 600px tall: the menu shows on the left, scrolls to Settings, and Sign out is visible. At 400px wide the Menu button opens it.

### 2026-12-09 — My homework: Module and Lesson filters (guide 12 section 3.3)
**What changed:**
- Student and family logins: under the Assigned, Submitted and Corrected tabs on **My homework**, a **Module** and a **Lesson** dropdown (from the Lesson library) narrow all three lists. **Other homework** lists homework not made from the Lesson library. The choice stays when the tab changes; **Show all** clears it; the tab counts follow the filter.
- Database: new script `supabase/migrations/20261209000002_my_homework_lessons.sql` (one new function, `my_homework_lessons()`; nothing else changes). Staging first; Production after `20261128000001_mark_checks.sql`. Until it has run, the page shows no dropdowns and otherwise works as before.
- This is not AI work, but `me/homework/page.tsx` and `student.module.css` also hold uncommitted AI marking changes on the AI branch. Copies without the AI parts, for the `staging` branch: `/mnt/project-files/worklog/2026-12-09-homework-filters/staging-only/`.

**How to check it works:** guide 12 section 3.3 Quick test. Tests: database test 86 (16 checks; all 1,581 pass on the AI branch), `npm test` (6 new unit tests in `filters.test.ts` pass).

### 2026-12-09 — AI: first-pass marking (guide AI-12, branch ai/question-bank)
**What changed:**
- After a student submits a Lesson library homework whose worksheet has an approved answer key, the AI checks each question (✓, ✗, part marks, not answered, or ? when it can't tell) and writes a short comment for wrong answers. Also **Run AI check** on the marking page.
- Marking page: **AI check** box. The Mark box fills in from the lines' total (the teacher can still type their own mark). The teacher changes, decides or hides each line, ticks **I have checked these lines**, and Save & send (or Save & close, then Send) saves them. The student sees them under **My homework › Corrected** (a **View corrected answers** button opens Question by question and What to practise next) once the marked sheet is sent. Students never see the AI's own suggestions.
- Gemini for testing, staff-made test hand-ins on Staging only; switched on with `AI_MARKING_ENABLED=true`; refused on the live site while the provider is the Gemini free tier.
- Evals: `npm run eval:marking -- "<folder>"` scores the AI against a teacher's marking (agreement, false "correct", unreadable marked ?, mark within 1; by question type and photo quality).
- Database: new script `supabase/migrations/AI/20261214000001_ai_marking.sql` (Staging only, replaces nothing). The marking page and hand-in pages now allow 120 seconds (Vercel Fluid compute).

**How to check it works:** guide AI-12 section 5. Tests: database test 103 (61 checks; all 1,565 pass on the AI branch), `npm test` (13 new unit tests pass).

### 2026-12-09 — AI: report a problem with a question (guide AI-11, branch ai/question-bank)
**What changed:**
- Staff and teachers can report an approved question on the Worksheet review page or a revision pack's page (**Problem with this question?**: wrong answer, unclear or has a mistake, needs a picture, something else). Students report by question number on their **Revision Packs** tab.
- A reported question is left out of new revision packs until a reviewer deals with it: approving a version that changes or removes it closes the report as fixed; **Not a problem** closes it; **Keep out of packs** keeps it out until **Put back in packs**. Packs already made are not changed.
- Question bank list: **Reported questions** at the top. Worksheet page: **Reported problems** box with the actions.
- Database: new script `supabase/migrations/AI/20261213000001_question_reports.sql` (Staging only). It replaces `choose_revision_questions`, so `20261210000001_extra_practice.sql` now stops if run again after it.

**How to check it works:** guide AI-11 section 5. Tests: database test 102 (50 checks; all 1,504 pass on the AI branch), `npm test` (34 pass).

### 2026-12-08 — AI: audit of the day's work + day guide (guide AI-10, branch ai/question-bank)
**What changed:**
- New guide AI-10: everything built today, the Staging run order for the 7 AI scripts, an end-to-end walk-through, and the audit findings with long-term flags.
- Fixes: older AI scripts (`20261110000001`, `20261204000001`, `20261208000001`, `20261209000001`) now stop with a clear message if a newer script that replaces their functions has already run; slow pack buttons can't be pressed twice (`components/PendingButton.tsx`); Read/Build with AI refuse PDFs over 14 MB before calling the AI; README AI-02/AI-03 status corrected.
- No new script to run; the guards only matter if an old script is pasted again.

**How to check it works:** guide AI-10 section 3. Tests: all 1,454 database checks pass, `npm test` (29 pass).

### 2026-12-08 — AI: tips for each area of a revision pack (guide AI-08 section 10, branch ai/question-bank)
**What changed:**
- Pack page: **Tips for each area** box. **Write tips with AI** drafts one short tip per area (method only, never an answer); staff edit, tick **Show to student** and **Save tips**. Ticked tips print under each area heading in every PDF of the pack, including the student's; the Drive copy is remade when they change.
- The AI gets only subject, year, area names and question texts (no student details, no answers); a tip that contains an answer is thrown away.
- Database: new script `supabase/migrations/AI/20261212000001_revision_pack_tips.sql` (Staging only; `revision_pack_tips` table, `set_revision_pack_tips`, `my_revision_pack_tips`).

**How to check it works:** guide AI-08 section 10. Tests: database test 101 (17 checks; all 1,454 pass on the AI branch), `npm test` (29 pass).

### 2026-12-08 — Student page: every section opens and closes (guide 03 section 7)
**What changed:**
- The staff student page (admin and teacher view) now works like the batch page: every section starts **closed** and opens when its header is pressed. A bar under the title names each section and has **Expand all** / **Collapse all**. Each closed section shows a one-line summary (for example "85% attended · 17 of 20 · 12 weeks", the parent's name and phone, the subjects taken). A section remembers being opened for the rest of the visit, so **Save changes** does not fold it away again.
- Sections: WhatsApp homework link, Student login, Attendance, Extra classes, Notes and documents, Messages, Student, Main parent or guardian, Subjects, Student folder. Teacher view: Attendance, Extra classes, Notes and documents, Classes with you. **Save changes** stays visible under the closed sections. The "no Google Drive folder yet" box stays open, as it asks for something to be done. **Add student** is unchanged (all parts open).
- No database change.

**Files changed:** `web/src/app/(portal)/students/[id]/page.tsx`, `StudentForm.tsx`, `AttendanceCard.tsx`, `attendanceCard.module.css`, `ExtraClassesCard.tsx`, `StudentNotesCard.tsx`, `MessagesCard.tsx`, `HandInLink.tsx`, `PortalAccess.tsx` (all in `students/`). Uses the existing `components/Section.tsx` and `SectionNav.tsx`.

**How to check it works:** open a student as admin: all sections are closed with a summary; open Subjects, change a batch, **Save changes**: Subjects is still open after the page reloads. Press an Attendance period button: the section stays open. Sign in as a teacher and open one of their students: four closed sections. **Add student** still shows every part open.

**Notes / follow-ups:** on the AI branch the "Possible areas to practise" card is still a plain card (AI files not touched); it can be made a section when the AI work is next changed.

### 2026-12-08 — AI: revision packs in the student login (guide AI-08 section 9, branch ai/question-bank)
**What changed:**
- Students and family logins see their revision packs: a new **Revision Packs** tab and page **/me/revision-packs** (in the phone account menu too; nothing on the home page). They download the questions; the answers only after staff press **Show answers to student**; they can tick **Mark as done**.
- Staff pack page: answers shown / done status, **Show / Hide answers**, **Delete pack** (Drive PDF to the bin). The student page's packs list shows "answers shown" and "done by student".
- Database: new script `supabase/migrations/AI/20261211000001_student_revision_packs.sql` (Staging only; `answers_shown_at` and `done_at` on revision packs, five functions). Answers never leave the database before they are shown.

**How to check it works:** guide AI-08 section 9. Tests: database test 100 (26 checks; all 1,437 pass on the AI branch), `npm test` (24 pass).

### 2026-12-08 — AI: Build with AI, extra practice questions (guide AI-09, branch ai/question-bank)
**What changed:**
- Worksheet review page: **Build with AI** (5, 10 or 15 questions) on an approved worksheet. The AI writes new questions like the worksheet's into a separate **Extra practice (AI)** set, with its own draft, versions and approval in the same editor. Revision packs can use approved extra practice even for students who were sent the worksheet. Question bank list shows "+ N extra (AI)".
- Database: new script `supabase/migrations/AI/20261210000001_extra_practice.sql` (Staging only; `kind` on worksheet versions and questions, `purpose` on the AI log, replaced question bank and revision pack functions). Fixes practice-area skills coming from old approved versions. Never run an older AI script again after it.
- Files: `lib/ai/readWorksheet.ts`, `lib/ai/worksheetQuestions.ts` (+ tests), `lib/ai/buildPrompt.test.ts` (new), `question-bank/actions.ts`, `question-bank/BuildWithAI.tsx` (new), `question-bank/[id]/page.tsx`, `question-bank/page.tsx`, `Automation Testing/database/99-extra-practice.test.sql` (new).

**How to check it works:** guide AI-09 section 6. Tests: database test 99 (29 checks; all 1,411 pass on the AI branch), `npm test` (23 pass).

### 2026-12-08 — AI Part 3 step 2: Make revision pack (guide AI-08, branch ai/question-bank)
**What changed:**
- The **Possible areas to practise** card has tick boxes and a **Make revision pack** button. The new page shows the questions picked from the approved question bank for each ticked area (only ones the student hasn't been sent, easiest first) to check and untick. **Make the PDF** saves the pack and makes a PDF (questions by area, then an answer page) in the student's Drive folder › Revision packs. Each pack has its own page with Download PDF and Open in Drive. No AI.
- Database: new script `supabase/migrations/AI/20261209000001_revision_packs.sql` (Staging only; tables `revision_packs`, `revision_pack_questions`; functions `choose_revision_questions`, `save_revision_pack`, `set_revision_pack_file`). Safe to run twice.
- Files: `web/src/lib/revisionPack/` (new: `pdf.ts`, `pdf.test.ts`, `packs.ts`), `students/PracticeAreasCard.tsx`, `students/[id]/revision-pack/` (new), `Automation Testing/database/98-revision-packs.test.sql` (new), `90-database-checks.test.sql`.

**How to check it works:** guide AI-08 section 5. Tests: database test 98 (25 checks; all 1,382 pass on the AI branch), `npm test` (5 new).

### 2026-12-08 — AI Part 3 step 1: possible areas to practise (guide AI-07, branch ai/question-bank)
**What changed:**
- Student page card **Possible areas to practise**: lessons where the student's corrected Lesson library homework in the last 6 weeks adds up to below 70%, with at least 2 corrected homeworks. Not submitted, excused or uncorrected homework never counts. Each shows its evidence and the bank skills a revision pack could use. No AI.
- Database: new script `supabase/migrations/AI/20261208000001_practice_areas.sql` (Staging only; function `practice_areas`). Safe to run twice.
- Files: `web/src/app/(portal)/students/PracticeAreasCard.tsx` (new), `students/[id]/page.tsx`, `Automation Testing/database/97-practice-areas.test.sql` (new).

**How to check it works:** guide AI-07 section 5. Tests: database test 97 (16 checks; all 1,357 pass on the AI branch).

### 2026-12-08 — AI stage 1: AI accuracy report and search test (guide AI-06, branch ai/question-bank)
**What changed:**
- New page **AI accuracy** (`/question-bank/accuracy`): for approved worksheets read with AI, how much of what the AI wrote was kept (answers, by question type, skills, marks, difficulty, text), and what was changed per question. Nothing to fill in.
- New page **Search** (`/question-bank/search`): keyword search over approved questions, filter by skill and difficulty.
- `npm run search:test`: runs the searches in `web/scripts/search-tests/maths-year5.json` (5 examples; add up to 20) and reports how many found a right question in the top 5. Target 18 of 20; embeddings only if keyword search misses it.
- Question bank page: Open on Maths, Year 5; one row per lesson; Search and AI accuracy buttons.
- No database change. Files: `web/src/lib/ai/accuracy.ts` (+ test), `question-bank/accuracy/`, `question-bank/search/`, `question-bank/versionQuestions.ts`, `web/scripts/search-test.ts`, `web/package.json`.

**How to check it works:** guide AI-06. Unit tests: `npm test` (7 new).

### 2026-12-08 — AI stage 1: Question bank and Worksheet review page (guide AI-05, branch ai/question-bank)
**What changed:**
- New page **Question bank** (`/question-bank`, menu for admins and teachers, with Skill list under it): every worksheet of a subject and year with its review status.
- New **Worksheet review** page: the PDF beside the questions, **Read with AI** (Gemini), edit each question (answer, accepted forms, marks, main skill + up to 3 extra skills, difficulty), Save draft, Approve, Discard.
- Teachers review worksheets for the subjects and years they teach; other staff look only.
- No new database script (uses the two AI scripts already on Staging). The AI call now gives up after 55 seconds (page limit 60).
- Files: `web/src/app/(portal)/question-bank/` (page.tsx, actions.ts, QuestionEditor.tsx, PdfPages.tsx, ReadWithAI.tsx, question-bank.module.css, [id]/page.tsx, [id]/pdf/route.ts), `web/src/components/AppShell.tsx`, `web/src/lib/ai/readWorksheet.ts`.

**How to check it works:** guide AI-05 section 5.

### 2026-12-08 — AI stage 1: Read with AI (guide AI-04, branch ai/question-bank)
**What changed:**
- The AI reader: Google Gemini (free tier, `gemini-3.8-flash`) reads a blank worksheet PDF and returns every question, split into parts, with its answer, accepted forms, marks (1 unless printed), main and extra skills from the skill list, and difficulty. The app checks the answer before using it.
- Only blank worksheets are sent (the free tier may be used by Google to improve its products). Switch provider before AI marks student work.
- `npm run ai:read -- "<pdf>"` tries it on your computer and checks the answers against `web/scripts/ai-read-expected/<code>.json` (Y5-A001 added).
- Settings: `GEMINI_API_KEY` (required), `AI_PROVIDER`, `AI_WORKSHEET_MODEL` in `web/.env.local`.
- No database change. The Read with AI button comes with the Worksheet review page (next step).
- Files: `web/src/lib/ai/` (new: readWorksheet.ts, worksheetQuestions.ts, worksheetQuestions.test.ts), `web/scripts/ai-read-worksheet.ts` and `web/scripts/ai-read-expected/` (new), `web/package.json` (`ai:read` script).

**How to check it works:** guide AI-04 section 4. Unit tests: `npm test` (8 new).

### 2026-12-08 — AI stage 1: skill list (guide AI-03, branch ai/question-bank)
**What changed:**
- A fixed list of skills per subject and year group, started from the Lesson library's lesson names (e.g. "digits and their places"), with finer skills added by hand (e.g. "partitioning numbers"). Skills are retired, never deleted.
- Each question has one main skill and up to 3 extra skills. Once a subject and year has a list, questions can only use skills from it.
- New page **Skill list** (`/question-bank/skills`, in the menu for admins and teachers). Opens on Maths, Year 5.
- A log table for AI worksheet reads, used from the next step.
- Database: new script `supabase/migrations/AI/20261204000001_question_bank_skills.sql` (Staging only; after `AI/20261110000001_question_bank.sql`). Safe to run twice. Adds the `skills` and `worksheet_ai_reads` tables and the `question_versions.extra_skills` column, and replaces three question bank functions.
- Files: `web/src/app/(portal)/question-bank/skills/` (new), `web/src/components/AppShell.tsx` (menu link), `Automation Testing/database/96-question-bank-skills.test.sql` (new), `90-database-checks.test.sql` (38 teacher rules where the AI scripts have run).

**How to check it works:** guide AI-03 section 7. Tests: database test 96 (53 checks; all 1,341 pass on the AI branch, 1,225 on staging).

### 2026-12-02 — Database guide brought up to date (guide 02)
**What changed:**
- `Help/02-database-supabase.md` now covers all 48 database scripts (46 tables, 4 views, 13 enums), up to `20261128000001_mark_checks.sql`. It had stopped at the 8 Nov GCSE script.
- New sections: "Who can see what" (staff, teachers, students and families, the hand-in link, the server), Part B (every area added since 20 Oct: logins, homework, Lesson library and Tracker, batches, Drive, attendance and Google Meet, class notes, extra classes, messages, dashboard), Part C (what has been retired), and "Keeping this guide up to date".
- Corrected: curriculum topics are shown as retired, and hand-ins as recorded by the server only.
- No code or database change.

### 2026-11-24 — Marks checked by the database, maximum 100 (guide 32, R11)
**What changed:**
- A homework can be out of at most 100. A mark is from 0 to the homework's maximum (or to 100 when it has none), for every login, even outside the app. A maximum can't be lowered below a mark already given.
- Pen marks from the marking page must have the page's own shape and size.
- Database: new script `20261128000001_mark_checks.sql` (Staging first; Production after `20261127000001_retire_curriculum_topics.sql`). Safe to run twice. Run the Help/09 section 8 query first to list old rows that break the rules (they are left as they are).

**How to check it works:** guide 09 section 8 and guide 32 Progress. Tests: database test 84 (19 checks; all 1,225 pass).

### 2026-11-24 — Simpler Meet check-in, one UK time helper, one auto-refresh (guide 32, section 5)
**What changed:**
- Meet check-in now runs from three places: pages showing a class that is on now, the nightly check, and Refresh from Meet. The catch-up after dashboards, the Attendance page and the student login is gone, and so are the server's in-memory caches. Nothing changes for users (guide 21 section 15).
- All UK time helpers are in `lib/ukTime.ts` (`ukNow`, `ukDate`, `ukTime24`, `ukClock`, `ukMoment`); the copies in options, format, liveClass, extraClasses and the student home are removed.
- One auto-refresh (`useAutoRefresh` in `components/AutoRefresh.tsx`) for Messages and the Class Schedule.
- No database script.

**How to check it works:** `npm test` (146 pass, including the new `lib/ukTime.test.ts`). On Staging: open the Class Schedule during a class (updates every 30 seconds, Refresh works), a batch's attendance during a class, and Messages (new messages appear within 30 seconds).

### 2026-11-23 — Curriculum topics retired: the Lesson library is the only lesson plan (guide 32, R14)
**What changed:**
- The read-only check returned 0 open batches on curriculum topics, so they are retired. Every class's lesson plan is the Lesson library (with the Lesson Tracker's dates).
- Removed: the topics list and Start / Undo / Complete topic on the batch page, the topic choice on class notes, and the curriculum screens on the Subjects page. A batch whose subject and year has no Lesson library plan shows "No plan yet" with a link to the Lesson library. New batches no longer get topics.
- Fixed on the way: the Batches list's "Lesson plan" column and the student's "Topic now" read the old topics, which classes on the Lesson library never moved on. They now show Lesson library lessons.
- Kept read-only: old topics, and the topic shown on older homework and class notes.
- Database: new script `20261127000001_retire_curriculum_topics.sql` (Staging first; Production after `20261126000001_teacher_files_checked.sql`). Safe to run twice.
- Please delete `web/src/app/(portal)/batches/CompleteTopic.tsx` and the folder `web/src/app/(portal)/subjects/[id]` (emptied out for now).

**Files changed:** `supabase/migrations/20261127000001_retire_curriculum_topics.sql` (new), `Automation Testing/database/83-retired-topics.test.sql` (new), tests 10, 50, 60, 80 and `fixtures.sql`, `web/src/app/(portal)/batches/[id]/page.tsx`, `batches/page.tsx`, `batches/actions.ts`, `batches/ClassNotesSection.tsx`, `batches/new/page.tsx`, `batches/CompleteTopic.tsx` (emptied), `subjects/page.tsx`, `subjects/actions.ts`, `subjects/[id]/page.tsx` (emptied), `web/src/lib/classNotes.ts`, `lib/homework/sheets.ts` (comment).

**How to check it works:** guide 32, Progress section. Tests: database test 83 (10 checks; all 1,206 pass), `npm test` (142 pass).

### 2026-11-23 — Audit fixes: teacher files checked, full lists, password check, security headers (guide 32)
**What changed:**
- **Teachers' files (R1):** a teacher's login can only record Google Drive files the app uploaded or checked for them, so a corrected sheet or class note can no longer point at another family's file or a fake page. Everything teachers do in the app works as before; links they paste on homework and notes stay allowed.
- **Full lists (R3):** the batch page's hand-ins and corrected sheets, and the Students and Enquiries lists, no longer stop at 1,000 rows.
- **Password check (R5):** `/reset-password` asks for the current password unless the person has just come from an invite or "Forgot password" email link (within the hour).
- **Security headers (R6):** no other website can show the portal inside its page; content rules are in report-only mode for now.
- Database: new script `20261126000001_teacher_files_checked.sql` (Staging first; Production after `20261125000001_lesson_library_delete.sql`). The app works before and after it runs.
- R4 (tracked migrations) and R7 (alerts) are left for when the Production date is set.

**Files changed:** `supabase/migrations/20261126000001_teacher_files_checked.sql` (new), `Automation Testing/database/82-teacher-files-checked.test.sql` (new), `20-teacher-access.test.sql`, `90-database-checks.test.sql`, `supabase/clear_all_people_data.sql`, `web/next.config.ts`, `web/src/lib/driveReceipts.ts` (new), `web/src/lib/emailLink.ts` + test (new), `web/src/lib/supabase/fetchAll.ts` + test (new), `lib/homework/corrections.ts`, `lib/homework/sheets.ts`, `app/(portal)/batches/HomeworkSection.tsx`, `batches/notesActions.ts`, `students/page.tsx`, `enquiries/page.tsx`, `app/reset-password/page.tsx`, `actions.ts`, `components/AuthCard.module.css`, `Help/32-engineering-audit-full-app.md` (Progress section).

**How to check it works:** guide 32, Progress section. Tests: database test 82 (17 checks; all 1,206 pass), `npm test` (142 pass).

### 2026-11-23 — Full-app engineering audit (guide 32)
**What changed:**
- A read-only audit of the whole app, written up as `Help/32-engineering-audit-full-app.md` in **Process Improvement / Optimization** (shared doc: https://claude.ai/artifact/1TYN84MeS2YHtDqw1X18MM). No app code, migration, database or setting was changed.
- Findings R1–R31, cross-referenced to the F, D, P, E, A and H findings of guides 17–27. The top ones: a teacher can record any Drive file or web link as a corrected sheet or class note (R1, proved on a test database); Meet rooms are open to anyone with the link (R2, a decision for you); the batch page's 1,000-row file limit (R3); migrations pasted by hand with 10 waiting for Production (R4). Overall score 6.5 out of 10.
- Checked on a clean copy: type check, lint, 132 unit tests, build and all 1,188 database checks pass; `npm audit` shows no production advisories.
- A second audit from the same evening, `Help/31-comprehensive-engineering-audit-2026-11-23.md` (A-01 to A-12), is mapped to guide 32 in its section 12.

**Files added / changed / removed:**
- `Help/32-engineering-audit-full-app.md` — new. `Help/README.md` — rows 31 and 32.

### 2026-11-22 — Lesson library: admins can delete
**What changed:**
- Each lesson's code in the Lesson library opens its own page: its homework codes and worksheets, which classes each was sent to, and **Where classes have used it**.
- Admins can **Remove worksheet**, **Delete code** (a homework code never sent), **Delete lesson** (no class has used it) and, at the bottom of the library, **Delete plan** (a whole subject + year, when no lesson in it has been used; tick the box first). The rule is that history wins: a lesson a class has started or completed, sent homework from, written a class note about, or has in its Lesson Tracker dates stays. It can still be taken out of the plan by importing without it ("Removed from the plan").
- Worksheets nothing uses any more go to the Google Drive bin (restorable for 30 days), also when a worksheet is replaced by uploading again. Files that sent homework still uses stay in Drive.
- Importing again now removes a homework code whose cell was emptied (if never sent) and keeps a sent code instead of renaming it; the message lists both.
- Database: new script `20261125000001_lesson_library_delete.sql` (Staging first; Production after `20261124000001_homework_tracker_teachers.sql`). Before it runs, the lesson page says "Not set up yet" and importing works as before.

**Files changed:** `supabase/migrations/20261125000001_lesson_library_delete.sql` (new), `Automation Testing/database/81-lesson-library-delete.test.sql` (new), `web/src/app/(portal)/lesson-library/[id]/page.tsx` (new), `web/src/app/(portal)/lesson-library/page.tsx`, `actions.ts`, `web/src/lib/lessons/library.ts` and `library.test.ts` (new), `web/src/lib/google/drive.ts`; guides 14 (section 13), 20 and this guide.

**How to check it works:** guide 14, section 13.5. Tests: database test 81 (47 checks; all 1,251 pass), `npm test` (library 5).

### 2026-11-22 — Dashboard: fixed "Something went wrong" with no students
**What changed:**
- After the fresh start script emptied Staging, the Dashboard showed "Something went wrong" (`Cannot read properties of null (reading 'at')` in `model.ts`). With no students at all, `dashboard_summary()` sent the Students tile's 6-week trend as nothing (null) instead of six zeros, and the page expected a list. A new teacher with no students yet would have hit the same thing.
- The page now copes with a missing trend (no ▲/▼ note, and "Trend after 2 weeks of data" in place of the line), and the database now always sends 6 weeks (0 when there are no students).
- Database: `20261121000001_dashboard_summary.sql` changed in place (Production hasn't run it yet). Run it again on Staging; it is safe to run twice. The page change alone already stops the error.

**Files changed:** `supabase/migrations/20261121000001_dashboard_summary.sql`, `web/src/app/(portal)/_dashboard/model.ts`, `Summary.tsx`, `model.test.ts`, `Automation Testing/database/77-dashboard-summary.test.sql`; guides 20, 28 and this guide.

**How to check it works:** open the Dashboard on the emptied Staging: it loads, with 0 students. Tests: database test 77 (47 checks), `npm test` (dashboard 19).

### 2026-11-22 — Fresh start script brought up to date
**What changed:**
- `supabase/clear_all_people_data.sql` (Staging only: empties all people and class data for a fresh start) had not been updated since Extra classes (15 Nov), so the tables added since then would have kept old data or stopped the script. It now also empties class notes and who they are for, Google Classroom and Meet rooms, Lesson Tracker dates, Meet check-ins and teacher class records, attendance change history, Google account links and their history, Meet call guests, Messages, and the saved Drive folder ids (so new students get new folders).
- A table that does not exist yet on the database being cleared is skipped, so the script works on a database that has not had every new script run.
- Kept, as before: staff and their logins, subjects, curriculum topics and the Lesson library (lessons and worksheets). Enquiries are kept unless you run the optional part 3. New optional part 4: forget the uploaded worksheets, for when the app's Google account has changed and the old files can no longer be opened.
- Nothing in Google Drive, Classroom or Meet is deleted.

**Files changed:** `supabase/clear_all_people_data.sql`; this guide.

**How to check it works:** the check at the end of the script shows 0 for students, teachers, batches, homework, files, classes and saved folders, and the number of staff kept.

### 2026-11-22 — Homework Tracker for teachers
**What changed:**
- Teachers now have **Homework Tracker** in their menu (guide 26 section 9). They see only their own open batches, the students in them now, and those students' homework in those batches. **Your batch** lists their batches (no Year list), and a teacher with one batch goes straight to it. **All your batches** shows a student's homework in this teacher's batches only. Another batch's or student's address shows "not one of your batches".
- The database rules decide what a teacher gets (the tracker functions run as the signed-in person), so hiding buttons is not what keeps it safe. The one new `security definer` function, `homework_tracker_lessons()`, checks each homework itself. It fixes last year's Lesson library homework showing as Other homework for a teacher in a batch moved up a year group (guide 27, H7).
- Faster teacher rules on every teacher page: `my_batch_ids()` now tells Postgres to expect about 10 rows, not 1,000, so the rule on results, pen marks and files no longer reads every homework.
- **Homework Tracker** button on the teacher's batch page and student page.
- Database: new script `20261124000001_homework_tracker_teachers.sql` (Staging first; Production after `20261123000001_student_home.sql` at go-live). No new tables; nothing new can be written.

**Files changed:** `supabase/migrations/20261124000001_homework_tracker_teachers.sql` (new), `Automation Testing/database/76-homework-tracker.test.sql`, `web/src/app/(portal)/homework-tracker/` `page.tsx`, `BatchView.tsx`, `StudentView.tsx`, `web/src/components/AppShell.tsx`, `web/src/app/(portal)/batches/[id]/page.tsx`, `web/src/app/(portal)/students/[id]/page.tsx`; guides 15, 20, 26, 27 and this guide.

**How to check it works:** guide 26, section 7 (the teacher rows). Tests: database test 76 (67 checks).

### 2026-11-22 — Homework Tracker: Worksheet link fixed
**What changed:**
- In the Homework Tracker, clicking **Worksheet** (or Submitted / Corrected) could show "Could not open the file from Google Drive." The link asks the server to fetch the file from the PencilMaths Drive; when Google refused, the page stopped there. Now staff are sent to the file in Google Drive instead, as the batch page's links already do. Teachers, and the marking page (which reads the file itself), still get the message, as before.
- The server log line `staff file download failed:` now includes Google's reason (for example `404 File not found`), to find out why Drive refused.
- No database change.

**Files changed:** `web/src/app/(portal)/files/[id]/route.ts`, `web/src/lib/google/drive.ts`; guide 26 and this guide.

**How to check it works:** guide 26, section 7 (last row). If a file still won't open, look for `staff file download failed:` in the Vercel logs of the Staging deployment.

### 2026-11-20 — Student home page redesigned
**What changed:**
- The student and family home page (`/me`) is rebuilt around what to do next: an **Up next** card that becomes a big **I'm here, open class** button during check-in, **To do** (homework to submit, overdue first, each opening its own card), **This week** (Monday to Sunday with dots and what's coming up), **Recently corrected** with marks, **My classes** cards with attendance, and **Latest notes**. Plan: [Student home page](https://claude.ai/artifact/KaVue8PgMSrSp5LF2j2dtc) (approved 20 Nov with the recommended choices: marks shown, attendance on class cards, no streak, no student code on the home page).
- Two columns on a laptop, one on a phone in priority order. The page refreshes itself at check-in times. Wording on My classes changed to "to submit" and "corrected".
- Database: new script `20261123000001_student_home.sql` with `my_home()` (Staging first; Production after `20261122000001_messages.sql` at go-live). One call for the page; nothing waits for Google.

**Files changed:** `web/src/app/(student)/` `layout.tsx`, `student.module.css`, `me/page.tsx`, `me/classes/page.tsx`, `me/classes/JoinClassButton.tsx`, `me/classes/JoinExtraButton.tsx`, `me/homework/page.tsx`; new `me/myHome.ts`, `me/myStudents.ts`, `me/_home/` (6 files); `supabase/migrations/20261123000001_student_home.sql`; `Automation Testing/database/79-student-home.test.sql`; guides 12 (section 3.2), 13, 20 and this guide.

**How to check it works:** guide 12, section 3.2. Tests: `npm test` and database test 79.

### 2026-11-20 — Student login: phone menu at the bottom
**What changed:**
- On phones (600px wide or less) the student and family area has a slim top bar (logo and a round account button with the student's first name) and a **tab bar along the bottom**: Home, Classes, Homework, Notes, Messages (with the red number for new messages). Before, the top tabs ran off the side of a phone (the page was 519px wide on a 360px phone, hiding Plan, Notes and Messages) and the top bar took a quarter of the screen.
- The account button opens a menu with **Switch child** (family logins), **Lesson plan**, **Change password** and **Sign out**. Each class card on My classes now also has a **Lesson plan →** link.
- Laptops and tablets are unchanged (tabs in the top bar). Every phone button is at least 44px for a thumb; the bar leaves room for the iPhone home bar, and hides while the phone keyboard is open. No database change. Review: `reviews/mobile-review/student-login-phone-review.md` in the Claude project.

**Files changed:** `web/src/app/(student)/` `layout.tsx`, `StudentNav.tsx`, `student.module.css`, `me/classes/page.tsx`; new `AccountMenu.tsx`, `BottomNav.tsx`, `phone.module.css`; `Help/12-student-login.md` (section 3.1), this guide.

**How to check it works:** guide 12, section 3.1.

### 2026-11-20 — Messages (guide 29)
**What changed:**
- New **Messages** between the office and students. Design: [Messages design](https://claude.ai/artifact/39sGnJGCX3EsyR7onTrFWd) (answers given 20 Nov: not for teachers now; family logins read and reply; no email alerts; replies to group messages are private; files and photos later).
- Staff: side menu **Messages** (with a red number for unread replies, shared by the office), the inbox with **Needs reply**, **All** and **Sent to groups**, **New message** to chosen students, a batch, a year group or all current students ("Send to N students"), a conversation page with Remove for your own messages, Seen, family login tags and Older messages, and a **Messages** card on each student page.
- Students and families: **Messages** in the student menu (Inbox on a phone) with a red number, a **New messages** tile on the home page, the conversation with a New line, and a reply box. Each student has one private conversation with the office, so replies to group messages are seen only by the office.
- Open Messages pages check for new messages every 30 seconds while on screen. No Realtime, no emails, no scheduled jobs.
- Database: new script `20261122000001_messages.sql` (Staging first; Production after `20261121000001_dashboard_summary.sql` at go-live). Tables `message_threads`, `messages`, `message_broadcasts`; nobody writes to them directly, only through the functions, which check who is asking; teachers have no access. Unread is worked out from times, so it can't drift. Students can send 20 messages an hour.
- Review fixes (same day, before Staging): read marks only up to the newest message on screen and never from Older messages; Older → paging on the inbox and group sends; the student reply limit checked one send at a time; the inbox line never goes back in time; a closed batch refused and group labels made by the database (`send_messages` no longer takes a label). Kept as they are: `search_path = public` (like the rest of the app), shared "Opened by", no send key or recipient list beyond each student's copy.
- Checked: 1,081 database checks pass without the AI folder (new file `78-messages`, 71 checks), the script runs twice and over its first version, 109 unit tests pass (`npm test`, 4 new), type check, lint and `next build` pass. Not yet: Staging, and the GitHub test run.

**Files changed:** `supabase/migrations/20261122000001_messages.sql` (new), `Automation Testing/database/78-messages.test.sql` (new), `web/src/lib/messages.ts` and `messages.test.ts` (new), `web/src/components/` (new: `MessageList.tsx`, `MessageList.module.css`, `ReplyBox.tsx`, `AutoRefresh.tsx`, `ScrollToEnd.tsx`; changed: `AppShell.tsx`, `AppShell.module.css`, `icons.tsx`), `web/src/app/(portal)/layout.tsx`, `(portal)/messages/` (new: `page.tsx`, `[id]/page.tsx`, `new/page.tsx`, `new/NewMessageForm.tsx`, `actions.ts`, `messages.module.css`), `(portal)/students/MessagesCard.tsx` (new), `(portal)/students/[id]/page.tsx`, `web/src/app/(student)/layout.tsx`, `(student)/StudentNav.tsx`, `(student)/nav.module.css`, `(student)/me/page.tsx`, `(student)/me/myMessages.ts` (new), `(student)/me/messages/` (new: `page.tsx`, `actions.ts`, `messages.module.css`), `Help/29-messages.md` (new), `Help/03-core-admin-screens.md`, `Help/13-staging-and-production.md`, `Help/20-automation-testing.md`, `Help/README.md`, this guide.

**How to check it works:** guide 29, section 8.

### 2026-11-20 — Closed batches in their own section
**What changed:**
- The Batches page now lists only open batches in the main table. Closed batches move to a separate **Closed batches (n)** section underneath, newest closed first. It appears only when there are closed batches.
- The closed table has no Class (Join class) column, and shows **Closed on** with the date instead of a Status badge. Clicking a code still opens the batch page, where it can be reopened.
- Teachers are unchanged: they only ever see their own open batches. No database change.

**Files changed:** `web/src/app/(portal)/batches/page.tsx`, `Help/03-core-admin-screens.md`, this guide.

**How to check it works:** on Staging, close a batch with no students and open Batches: it leaves the main table and shows under Closed batches with today's date. Reopen it and it moves back.

### 2026-11-20 — New Dashboard (guide 28)
**What changed:**
- The Dashboard is rebuilt to answer three questions in order: what is happening today, what needs me now, and how is the school doing this week. Every number links to the page that sorts it out. Plan: [Dashboard redesign](https://claude.ai/artifact/6ssLPn95MfTzw2LafKJgwe) (approved 20 Nov).
- **Today band:** classes today with a timeline, Attendance not taken, **Live now** (3 cards with problems first, one row of tiles, See all) from the saved Meet check-in, and **Next up** (the next start time only, View more). A teacher's Next class and Join class are in the band.
- **This week tiles:** Students, Attendance this week (with expected and recorded classes), Homework on time, Open enquiries (staff), each with a 6-week trend line of complete weeks.
- **Needs you:** up to 12 groups (Attendance not taken, Falling behind on homework with the WhatsApp nudge, Absent 3 classes in a row, Meet check to review, Teacher late or not in the call, To mark, Lesson Tracker behind, Extra classes, Student setup, Corrected, not sent, Enquiry waiting, Batch full), the 5 most urgent shown, chips All · Classes · Homework · Students, See more.
- **At a glance:** enquiry stages, batch places, this week so far. The subject and year group charts moved to the Students page.
- Defaults taken (change any time): absence streak = 3 in a row; a teacher shows as late after 2 in 7 days.
- Database: new script `20261121000001_dashboard_summary.sql` (Staging first; Production after `20261120000001_homework_tracker.sql` at go-live). Two read-only functions, `dashboard_today()` and `dashboard_summary()`, each checking who is asking; no new tables or indexes. Until it has run, the Dashboard shows its header and a "Not set up yet" note.
- Speed on 5 school years of made-up data: `dashboard_today` 4–6 ms, `dashboard_summary` 125–180 ms for office staff and about 40 ms for a teacher, each answer about 8 KB; the page is 10 KB compressed. The old Dashboard read about 1.7 MB of rows, and three of its reads were over the 1,000-row limit. Nothing asks Google while the page is made.
- Checked: 1,010 database checks pass without the AI folder (new file `77-dashboard-summary`, 45 checks), 105 unit tests pass (`npm test`, 18 new), type check, lint and `next build` pass, and the page was looked at in a production build on a laptop and a phone with a busy day. Not yet: Staging, and the GitHub test run.

**Files changed:** `supabase/migrations/20261121000001_dashboard_summary.sql` (new), `Automation Testing/database/77-dashboard-summary.test.sql` (new), `web/src/app/(portal)/page.tsx`, `(portal)/dashboard.module.css`, `(portal)/_dashboard/` (new: `load.ts`, `model.ts`, `model.test.ts`, `Today.tsx`, `Summary.tsx`, `teacher.module.css`; changed: `NudgeButton.tsx`, `homework.ts`, `NextClass.tsx`, `TeacherExtras.tsx`; removed: `data.ts`, `HomeworkPanel.tsx`, `Sparkline.tsx`, `BarChart.tsx`, `charts.module.css`), `(portal)/students/` (`page.tsx`; new: `StudentCharts.tsx`, moved: `BarChart.tsx`, `charts.module.css`), `Help/28-dashboard.md` (new), `Help/03-core-admin-screens.md`, `Help/13-staging-and-production.md`, `Help/20-automation-testing.md`, `Help/README.md`, this guide.

### 2026-11-19 — Homework Tracker speed audit and fixes (guide 27)
**What changed:**
- Audit of the Homework Tracker on 5 school years of test data (837,000 results, 1.2 million files), timing every database call, the page in a Next.js production build, and the browser as a laptop and a slow phone. Findings H1–H8 in the new guide 27 (Process Improvement / Optimization).
- Found: a student's **All their classes** and a batch kept open across school years grew without limit (5.4 MB and 8.3 MB pages, 3.5–3.7 s on a phone after 5 years); the grid and table were sent twice (about 1 MB for a normal term tab); two steps read every homework in the database.
- Fixed: both views show **one school year** (1 September to 31 August) with a **School year** chooser when there are other years (red number = still needing action); tiles, tabs, rates and Upcoming follow the year. The grid (`BatchGrid.tsx`) and student table (`StudentTable.tsx`) are client components sent as data; cells lose the duplicate `aria-label` and prefetch; the full reads are gone.
- Result: every staff call 19–53 ms, the biggest page 0.7 MB (85 KB compressed), a normal tab 0.45 MB (52 KB compressed), ready in 0.2 s on a laptop and under 0.85 s on a slow phone. The rest of the app is unaffected (only the two `enrolments` indexes; about 6 microseconds more per enrolment).
- Database: same script `20261120000001_homework_tracker.sql` (not run anywhere yet): adds `homework_school_year(date)` and a `year` argument to `homework_tracker_student` and `homework_tracker_batch` (0 = every year, for an export and the tests), and drops the two-argument versions if they were run. Still safe to run twice.
- Checked: 1028 database checks pass (`76-homework-tracker` now 46, date-proof), 9 unit tests pass, type check and lint of these files pass, both views run in a production build with no console errors. Not yet: the full `npm test`, `npm run build` and `PROD_SQL=yes` run on your computer or GitHub.

**Files changed:** `supabase/migrations/20261120000001_homework_tracker.sql`, `Automation Testing/database/76-homework-tracker.test.sql`, `web/src/app/(portal)/homework-tracker/` (`BatchGrid.tsx` and `StudentTable.tsx` new; `BatchView.tsx`, `StudentView.tsx`, `parts.tsx`, `query.ts`, `page.tsx`, `tracker.module.css`), `web/src/lib/homework/tracker.ts` and `tracker.test.ts`, `Help/27-homework-tracker-speed-audit.md` (new), `Help/26-homework-tracker.md`, `Help/README.md`, `Help/20-automation-testing.md`, this guide.

### 2026-11-19 — Homework Tracker (guide 26)
**What changed:**
- New page **Homework Tracker** (`/homework-tracker`, menu after Attendance) for admins and office staff: pick Year › Batch › Student.
- **Batch view:** tiles (Assigned, Overdue, Submitted with the oldest wait, Corrected, Not given, Upcoming), a tab per term plus Other homework, and a grid of students × homework with a letter and colour per status, each student's Done / On time / Mark for the year.
- **Student view:** tiles, Completed / On time / Average mark / Corrected after, tabs (Needs action first), every homework with dates, on time or late, mark, files, 🖊️ Mark and Batch page; This batch / All their classes.
- **Not given:** homework set while the student was in the batch but never given to them. **Upcoming:** Lesson library homework not sent yet, expected on its Lesson Tracker date, with Lesson behind plan, **Not sent** (lesson completed, Hw not ticked) and Worksheet missing.
- Ways in: batch page header button, student page header button, dashboard Students falling behind › Homework.
- Decisions (19 Nov): no due date = never overdue; "Corrected by" not needed now; both views in the first build; staff only.
- Database: `20261120000001_homework_tracker.sql` (Staging first; Production after `20261119000002_meet_check_in.sql` at go-live). Read-only `security invoker` functions `homework_tracker_student`, `homework_tracker_batch`, `homework_tracker_upcoming`, `homework_state`, `homework_in_on`, with `jit = off`; indexes `enrolments_student_idx` (guide 19 P9) and `enrolments_batch_all_idx`. No new tables.
- Speed (local copy, 180,000 results): Student view 21 ms, Batch view 55 ms (2.7 s before `jit = off`).
- Checked: 1017 database checks pass (new file `76-homework-tracker`, 35 checks), new unit tests `lib/homework/tracker.test.ts` (8) pass, type check and lint of the new files pass. Not yet: the full `npm test`, `npm run build` and `PROD_SQL=yes` run on your computer or GitHub.

**Files changed:** `supabase/migrations/20261120000001_homework_tracker.sql` (new), `Automation Testing/database/76-homework-tracker.test.sql` (new), `web/src/app/(portal)/homework-tracker/` (new: `page.tsx`, `query.ts`, `BatchView.tsx`, `StudentView.tsx`, `parts.tsx`, `AutoSubmit.tsx`, `tracker.module.css`), `web/src/lib/homework/tracker.ts` and `tracker.test.ts` (new), `components/AppShell.tsx`, `components/icons.tsx`, `app/(portal)/batches/[id]/page.tsx`, `app/(portal)/students/[id]/page.tsx`, `app/(portal)/_dashboard/HomeworkPanel.tsx`, `app/(portal)/dashboard.module.css`, `Help/26-homework-tracker.md` (new), `Help/README.md`, `Help/20-automation-testing.md`, this guide.

### 2026-11-19 — Meet check-in: shared family accounts, nightly check, faster Class Schedule (guide 21, section 15)
**What changed** (fixes 2, 3 and 4 from the outside review):
- **Brothers and sisters on one Google account.** The app no longer links a parent's email by itself when the family has more than one child still with us. An account linked to one child that turns up in their brother's or sister's class counts as unidentified there, so no Join class press is taken back and the class is listed in Needs attention.
- **Nightly check.** Vercel Cron calls `/api/cron/meet-check` every night (`web/vercel.json`, about 11:30 PM UK in winter): every unfinished class of the last 7 days, with truncated exponential backoff when Google can't be asked. Works on Vercel's free plan. Needs **`CRON_SECRET`** in Vercel's environment variables; Vercel runs it on Production only (on Staging, call it with curl, guide 21 section 15).
- **Faster Class Schedule.** One class's questions to Google Meet give up together after 10 seconds (a Classroom list after 8), and the page shows today and the week at once while the Live now cards wait for Meet.
- No SQL change. `middleware.ts` lets `/api/cron/` through (the route checks the secret itself).
- Checked: `npm test` 78 pass (new `withinTime.test.ts`, family account tests in `liveClass.test.ts`), database checks unchanged (982), type check, lint and build pass.

**Files changed:** `web/vercel.json` (new), `web/src/app/api/cron/meet-check/route.ts` (new), `web/src/lib/withinTime.ts` (new), `lib/withinTime.test.ts` (new), `lib/meetCheck.ts`, `lib/meetCalls.ts`, `lib/classSchedule.ts`, `lib/liveClass.ts`, `lib/liveClass.test.ts`, `middleware.ts`, `app/(portal)/class-schedule/page.tsx`, `class-schedule/TeacherSchedule.tsx`, `Help/21-class-link-attendance.md`, `Help/13-staging-and-production.md`, `Help/20-automation-testing.md`, `Help/25-meet-attendance-audit.md`, this guide.

### 2026-11-19 — Teacher's Meet record back in full, for record keeping (guide 21, section 15)
**What changed:**
- The "joined only" change below is reversed at your request: the teacher's record again has first join, last leave, minutes in the call, drop-outs, On time / Late (late after 5 minutes) and the Teachers tab totals, as first built.
- It is described everywhere as **record keeping** (a log of each class), not an assessment of teachers; the Teachers tab says so.
- Same SQL script, `20261119000002_meet_check_in.sql`. Safe to run over either earlier version: over "joined only" it adds the time columns back and turns Joined into On time or Late from the first join (Didn't join into Absent). Press Refresh from Meet on a class to fill in its minutes and drop-outs again.
- Checked: 982 database checks pass (919 with `PROD_SQL=yes`), `npm test` 69 pass, type check, lint and build pass; running the script over the "joined only" version was tested.

**Files changed:** the same files as the entry below.

### 2026-11-19 — Teachers: only whether they joined the Meet call (guide 21, section 15)
**What changed:**
- An outside review pointed out that Google's Meet API guide says the API "isn't intended for performance tracking or user evaluation" and that Meet data shouldn't be collected for that. Decision: the teacher's record now keeps **only whether and when the teacher joined**, so staff can see the class ran.
- Removed: On time / Late for teachers (the 5-minute rule), minutes in the call, drop-outs, the last leave time, and the totals on the Attendance page's Teachers tab. The app no longer asks Google for each teacher's stretches in the call.
- The Teacher line reads "Joined the call at 4:03 PM" or "Meet didn't see them in the call". Staff correct it to **Joined** or **Didn't join**, with a reason.
- Same SQL script, `20261119000002_meet_check_in.sql`, changed. It is safe to run over the first version: it drops the timing columns and turns On time and Late into Joined (Absent into Didn't join). Students are unchanged.
- The Class Schedule's live red **teacher not detected** (section 12) stays; it isn't saved.
- Checked: 986 database checks pass (923 with `PROD_SQL=yes`), `75-meet-check-in` now 76 checks; `npm test` 65 pass; type check, lint and build pass. Running the new script over the first version was tested too.

**Files changed:** `supabase/migrations/20261119000002_meet_check_in.sql`, `Automation Testing/database/75-meet-check-in.test.sql`, `web/src/lib/liveClass.ts`, `lib/liveClass.test.ts`, `lib/meetCheck.ts`, `lib/google/meet.ts`, `lib/attendanceReport.ts`, `app/(portal)/batches/MeetCheckBox.tsx`, `batches/AttendanceSection.tsx`, `batches/meetActions.ts`, `extra-classes/[id]/page.tsx`, `attendance/page.tsx`, `Help/21-class-link-attendance.md`, `Help/24-extra-classes.md`, `Help/25-meet-attendance-audit.md`, `Help/15-teacher-login.md`, `Help/20-automation-testing.md`, this guide.

### 2026-11-19 — Checked in from Google Meet, and the teacher's join (guide 21, section 15)
**What changed:**
- A student is now checked in by **joining the class's Google Meet call**: their first join decides Present, or Late after 10 minutes. It shows as **Checked in (Meet)**. Join class still checks them in straight away as **Checked in (button)**.
- When Meet saw the class's call, a press with no join in it goes back to **Has not checked in** once the class is over (the press time stays on the attendance). The press counts when Meet can't see the class: no Meet room made by the app, nobody started the room, or Google couldn't be reached. It is also kept while someone in the call couldn't be identified. A mark saved by staff or the teacher is never changed.
- **The teacher's join is recorded** for every class with a Meet room: first join, last leave, minutes in the call and drop-outs. On time up to 5 minutes after the start, Late after that, or Not seen in Meet. Staff can correct it (On time, Late or Absent) with a reason; what Meet said is kept. *(Cut back later the same day to only whether and when the teacher joined: see the entry above.)*
- **No timer.** A class is checked when its attendance or extra class page is opened, while the Class Schedule shows it live, and when a student opens their login; a catch-up after dashboards, the Attendance page and the student login checks up to 3 unfinished classes from the last 7 days. A class is checked for the last time once it is over and its calls have ended, and then never asked about again (except with **Refresh from Meet**).
- Every call in the class's time counts (a restarted call is still the same class), which also fixes the Class Schedule reading only the latest call. Google Meet and Classroom requests give up after 8 seconds.
- Batch page › Attendance and the extra class page have a **Google Meet** box (what Meet found, the Teacher line, **Refresh from Meet**, **Correct the teacher's attendance**). The Attendance page has a new **Teachers** tab, and **Needs attention** lists classes Google Meet didn't confirm. **This is…** and **Not them?** work the class out again straight away.
- New SQL script `20261119000002_meet_check_in.sql` (Staging first; Production at go-live, after `20261119000001_lesson_tracker.sql`). Nothing new in Google or Vercel. Until it has run, the pages work as before.
- Audit findings done: A1, A3, A5, A16; A10 and A11 in part (guide 25).
- Checked: 982 database checks pass (919 with `PROD_SQL=yes`), new test `75-meet-check-in` (72 checks), new unit tests `web/src/lib/liveClass.test.ts` (`npm test`, 69 pass), type check, lint and build pass.

**Files changed:** `supabase/migrations/20261119000002_meet_check_in.sql` (new), `Automation Testing/database/75-meet-check-in.test.sql` (new), `web/src/lib/meetCheck.ts` (new), `lib/meetCalls.ts` (new), `lib/liveClass.test.ts` (new), `lib/liveClass.ts`, `lib/format.ts`, `lib/google/auth.ts`, `lib/google/meet.ts`, `lib/google/classroom.ts`, `lib/classSchedule.ts`, `lib/extraMeet.ts`, `lib/classLink.ts`, `lib/extraClasses.ts`, `lib/attendanceReport.ts`, `app/(portal)/batches/MeetCheckBox.tsx` (new), `batches/meetActions.ts`, `batches/AttendanceSection.tsx`, `batches/attendance.module.css`, `extra-classes/[id]/page.tsx`, `extra-classes/actions.ts`, `extra-classes/bits.tsx`, `attendance/page.tsx`, `(portal)/page.tsx`, `class-schedule/page.tsx`, `class-schedule/TeacherSchedule.tsx`, `class-schedule/actions.ts`, `(student)/me/page.tsx`, `Help/21-class-link-attendance.md`, `Help/24-extra-classes.md`, `Help/25-meet-attendance-audit.md`, `Help/15-teacher-login.md`, `Help/20-automation-testing.md`, `Help/13-staging-and-production.md`, `Help/README.md`, this guide.

**How to check it works:** guide 21, section 15, "Testing on Staging".

### 2026-11-19 — Audit of Google Meet join and attendance, and the Meet check-in plan (guide 25)
**What changed:**
- New guide `Help/25-meet-attendance-audit.md` (Process Improvement section): a read-only audit of Join class, Meet rooms, the Class Schedule's In Meet checks, matching people in the call and saving attendance, with findings A1–A16 ranked by priority and timings on a test database with 4 years of classes.
- Priority 1: Checked in comes from the button press, not from being in the call (A1); the Classroom and Meet account numbers are still to be confirmed on Staging (A2); Google calls need a time limit (A3); check the Google sign-in screen is Internal or In production so the connection doesn't stop every 7 days (A4).
- Part B: the latest plan for taking Checked in from Google Meet (first join decides Present or Late, reconnects and restarts handled, no timer to start with), and recording teachers' joins. Not built yet; three choices are open.
- No code or SQL changed.

**Files changed:** `Help/25-meet-attendance-audit.md` (new), `Help/README.md`, this guide.

### 2026-11-18 — Lesson Tracker: a planned date for every class (guide 14, section 12)
**What changed:**
- The lesson plan spreadsheet has a **Class No.** column. Lessons with the same Class No. share one class; lessons without one get no date. Import reads it, warns about gaps, and a lesson taken out of the spreadsheet is now marked *removed from the plan* instead of staying in it (its progress and homework are kept).
- Admins press **Set Lesson Tracker** on a batch: choose the start date and teaching days (and, if lessons are already completed, the whole year or only the classes not yet done), check the preview, and save. Classes skip Christmas (21 Dec–1 Jan) and Easter (Thursday to Sunday), and nothing is planned from 21 July. **Reset** and **Remove tracker** are in the same pop-up.
- New page **Lesson plan with dates** (header button on the batch page, for admins, office staff and the batch's teacher): the whole plan, every term, with each lesson's planned date, status, completed date and **Early by N days / On time / Late by N days / Overdue / Due today**. The batch page's Lesson plan section shows the same per lesson.
- **New batch** › **Create batch and set Lesson Tracker** (admins) creates the batch and opens the pop-up. A tracker needs the batch's weekly class times; only their days can be teaching days.
- The batch page now opens with **every section closed** (Students and Upload Homework used to start open); press a section, a name in the section bar, or **Expand all**. A section still stays open after a save in the same tab.
- Students (and family logins) get a **Lesson Plan** tab: their class's plan with Module, Lesson, Planned date, Status (Completed green on or before its date, red after it) and Completed on.
- **Download Excel** (admins): Summary sheet plus one sheet per term in the template's layout, with real Excel dates.
- The database checks every date again before saving (`set_lesson_tracker`), in one go: a refused save leaves the old tracker.
- New unit tests for the planner and the Excel file (`cd web && npm test`, also in the GitHub check); 55 new database checks (`74-lesson-tracker`).
- New library `write-excel-file` (MIT, writes .xlsx); `fflate` for the tests.
- New SQL script `20261119000001_lesson_tracker.sql` (Staging first; Production at go-live, after `20261118000001_meet_linking.sql`). Until it has run, the pages hide the tracker and say the database isn't ready.

### 2026-11-18 — Teachers can link people in their Meet call, and phone and signed-out callers can be linked (guide 21, section 14)
**What changed:**
- The batch's teacher now sees who is in their own class's Meet call on their Class Schedule (**Who is in the call** on the Live now card, or a class in *Today*), with the same details table as staff, and can use **This is…** and **Not them?** for their own class.
- A teacher can only link people to themselves or a student enrolled in that batch now, only in their own open batch, and can't take over a Google account already linked to someone outside their batch (the office can). Teachers don't see parents' emails or phones, WhatsApp parent, or the name of someone outside the batch that an account is linked to.
- Someone who joined **by phone** or **without signing in to Google** can now be linked too, with **Save for this class**: for that one call only, because Google gives them no id that lasts. If they drop out and rejoin the same call with the same name, they are still recognised.
- **This is…** and **Not them?** (for staff too) now go through database functions that check who may link whom, and the app first checks with Google Meet that the account or caller really is in that batch's call today. Every link and unlink is kept in a history (`google_link_events`), readable by staff.
- New SQL script `20261118000001_meet_linking.sql` (Staging first; Production at go-live, after `20261117000001_class_notes_for_students.sql`). Until it has run on Staging, This is… and Not them? can't save.
- Not done yet (possible follow-up): the same for extra classes' Meet calls.
- Checked: 855 database checks pass (792 with `PROD_SQL=yes`), new test `73-meet-linking` (49 checks), type check, lint and build pass.

**Files changed:** `supabase/migrations/20261118000001_meet_linking.sql` (new), `Automation Testing/database/73-meet-linking.test.sql` (new), `66-meet-rooms.test.sql`, `72-teacher-class-schedule.test.sql`, `web/src/lib/classSchedule.ts`, `lib/liveClass.ts`, `lib/google/meet.ts`, `app/(portal)/class-schedule/actions.ts`, `class-schedule/LiveDetails.tsx` (new, the details panel shared by the staff and teacher pages), `class-schedule/page.tsx`, `class-schedule/TeacherSchedule.tsx`, `Help/21-class-link-attendance.md`, `Help/15-teacher-login.md`, `Help/20-automation-testing.md`, `Help/13-staging-and-production.md`, this guide.

**How to check it works:** guide 21, section 14, "Testing on Staging".

### 2026-11-18 — 12-hour clock everywhere
**What changed:**
- Every time on screen now uses the 12-hour clock, for example **4:30 PM**: Class Schedule (staff and teacher), Next class box, batch pages and class times, attendance, the Attendance page and its CSV, extra classes (pages, lists, history, CSV), the student and family login, enquiry history, and "Updated …" stamps.
- Messages from the database that contain a time (for example a teacher time clash) are shown with 12-hour times too, as are the batch schedules on the Batches list and the student form.
- One shared formatter in `web/src/lib/format.ts` (`clock12`, `times12`, `formatClock`, `formatTime`). The database and the app's own logic still use 24-hour times; only what is shown changed. No SQL change.
- Time boxes on forms (batch class times, extra class start time) are the browser's own time picker, which shows 12 or 24 hours from the computer's language settings; the app can't change that.
- Checked: type check, lint and build pass.

**Files changed:** `web/src/lib/format.ts`, `lib/extraClasses.ts`, `lib/liveClass.ts`, `lib/classLink.ts`, `components/Alerts.tsx`, `app/(portal)/class-schedule/page.tsx`, `class-schedule/TeacherSchedule.tsx`, `class-schedule/LiveRefresh.tsx`, `_dashboard/NextClass.tsx`, `batches/page.tsx`, `batches/[id]/page.tsx`, `batches/BatchForm.tsx`, `batches/AttendanceSection.tsx`, `attendance/page.tsx`, `attendance/export/route.ts`, `enquiries/[id]/page.tsx`, `extra-classes/ExtraClassForm.tsx`, `settings/import/ImportForm.tsx`, `students/StudentForm.tsx`, `(student)/me/dashboard.ts`, `(student)/me/classes/page.tsx`.

### 2026-11-18 — Class Schedule for teachers (guide 21, section 13)
**What changed:**
- Teachers now have **Class Schedule** in their menu: their own classes only, read-only. Live now (their weekly and extra classes on now, with **Join class** and **Open attendance**), Today (weekly and extra classes in one timeline, with the attendance line), their extra classes this week, their weekly timetable, and a list of their batches with no class time yet.
- Not for teachers (they stay on the staff page): who is in the Meet call, teacher not detected, the class details table, unidentified guests and **This is…**, **WhatsApp parent**. A typed-in `?class=` link does nothing on the teacher page.
- Kept to their own classes by the database rules that already exist (teacher login, Meet rooms, extra classes), and in the app as a second lock (the page asks for this teacher's batches and extra classes only). A red box warns a teacher if two of their classes are at the same time (only possible for times saved before the clash checks).
- The staff Class Schedule is unchanged.
- **No new SQL script**, so nothing to run on Staging or Production for this.
- Checked: 806 database checks pass (33 new in `72-teacher-class-schedule`), 743 without the AI folder (`PROD_SQL=yes`); type check, lint and build pass.

**Files added / changed:** `web/src/app/(portal)/class-schedule/TeacherSchedule.tsx` (new), `class-schedule/page.tsx` (teachers get TeacherSchedule; staff page unchanged), `class-schedule/ExtraSchedule.tsx` (teacher filter, teacher view without Teacher column or Create link), `web/src/lib/classSchedule.ts` (optional teacher filter, batches without class times), `web/src/components/AppShell.tsx` (teacher menu link), `Automation Testing/database/72-teacher-class-schedule.test.sql` (new), `Help/21-class-link-attendance.md` (section 13), `Help/15-teacher-login.md`, `Help/20-automation-testing.md`, `Help/README.md`.

**How to check it works:** guide 21, section 13, "Testing on Staging".

### 2026-11-17 — Assigned date on the student's homework page (guide 12, section 3)
**What changed:**
- **My homework** (`/me/homework`) now shows **Assigned <date>** on every card in all three tabs, so students and parents can see when each homework was set. On the Assigned tab the due date follows it (**Assigned 12 Nov 2026 · Due 19 Nov 2026**, or **Overdue: was due …**). Before, the set date only showed when there was no due date.
- No SQL change: `my_homework()` already returns `set_on`.

**Files changed:** `web/src/app/(student)/me/homework/page.tsx`, `Help/12-student-login.md`.

### 2026-11-17 — Class notes for one student or chosen students (guide 22, section 9)
**What changed:**
- The batch page's **Add a note** form asks **Who can see it?**: **Whole batch** (as before) or **Chosen students** (a tick list with Select all). Each note shows **Whole batch** or **For: <names>**.
- New card on the student page, **Notes and documents for <name>**: everything that student can see, and a form to add a note for that student only, in one of their classes or (staff only) as a personal note not for any class.
- Students and families see these in the same Class Notes/Documents tab, marked **Just for you**; personal notes sit under a **Personal** tab. Other students never see them.
- A document for one student goes to their own Drive folder (**Students › <code name> › Class notes**); for several students or the whole batch, to **Class notes › <batch code>** as before.
- Decisions (17 Nov): personal notes allowed (staff only); teachers can't see personal notes (office only); who a note is for can't be changed after saving; personal notes stay while the login works; a WhatsApp message to the family is for later.
- Checked: 710 database checks pass without the AI folder (45 new); type check, lint and build pass.

**Files changed:** `supabase/migrations/20261117000001_class_notes_for_students.sql` (new; Staging first, Production at go-live after `20261115000001_extra_classes.sql`), `Automation Testing/database/67-class-notes-students.test.sql` (new), `web/src/lib/classNotes.ts`, `web/src/app/(portal)/batches/notesActions.ts`, `batches/ClassNoteForm.tsx`, `batches/ClassNotesSection.tsx`, `batches/classNotes.module.css`, `batches/[id]/page.tsx`, `students/StudentNotesCard.tsx` (new), `students/[id]/page.tsx`, `(student)/me/notes/page.tsx`, `(student)/me/notes/notes.module.css`, `Help/22-class-notes.md`, `Help/README.md`.

### 2026-11-15 — Extra classes: changes after a code review (guide 24)
**What changed:**
- The version check now covers who is on the class: adding or taking off a student, or changing their missed class, raises the version, so a form opened earlier can't silently take a newly added student off again. Check-ins and register marks don't change it.
- The register checks each student's saved mark one save at a time (row lock), so two saves at the same moment can't skip the "reason needed" rule. The check-in does the same.
- Batch class times are now checked against extra classes too: a weekly time is refused when it starts during one of the teacher's upcoming extra classes on that weekday (batch form, Bulk import, SQL; also when a batch changes teacher or is reopened). `check_teacher_times` is replaced inside `20261115000001_extra_classes.sql`, with the same lock as before.
- **Recreate room** (batch and extra class rooms) now closes the old room after switching Join class to the new one: it is set to Restricted (only invited people get in without knocking; the app invites nobody) and any call still going on in it ends. If Google refuses, the message says the old link may still work. Rooms stay open, as decided on 14 Nov.
- A teacher's Join class link (`/batches/<id>/meet`, `/extra-classes/<id>/meet`) opens the room only at class time, checked on the server as well as on the page. Staff can still open rooms at any time.
- Wording: the 20-second Meet cache is described as per server copy (best-effort on Vercel), and the extra class history as append-only in normal use (the clear-data script and the database owner can still remove it).
- Not adopted from the review: a "creating" lock for Meet rooms (the extra room is never shown to anyone), making the Meet link page read-only (it only makes the class's own missing room), and a cap on students per class (no limit, as decided).
- Checked: 728 database checks pass (7 new), 665 without the AI folder; type check, lint and build pass.

**Files changed:** `supabase/migrations/20261115000001_extra_classes.sql`, `Automation Testing/database/71-extra-classes.test.sql`, `web/src/lib/google/meet.ts`, `web/src/lib/meetRoom.ts`, `web/src/lib/extraMeet.ts`, `web/src/lib/classSchedule.ts` (comments), `web/src/app/(portal)/batches/meetActions.ts`, `batches/MeetRoomBlock.tsx`, `batches/[id]/meet/route.ts`, `extra-classes/actions.ts`, `extra-classes/[id]/page.tsx`, `extra-classes/[id]/meet/route.ts`, `Help/24-extra-classes.md`, `Help/21-class-link-attendance.md` (section 12), `Help/20-automation-testing.md`.

### 2026-11-15 — Extra classes: one-off classes such as catch-ups (guide 24)
**What changed:**
- Staff book a one-off **extra class** for one or more students (no limit): a catch-up for a missed class (chosen from the student's absences in the last 8 weeks), extra practice, exam prep or other. Subject, teacher, date, UK start time, length (30 to 120 minutes), a note (optionally shown to the family). From the student's page (**Book extra class**, **Record a past one**) or menu › **Extra classes**. Only staff book, change, cancel and restore; teachers see, join and take the register for their own.
- A **Clash check** while filling in the form, with clear messages: the teacher's other extra classes, the teacher's weekly class at the same start time, a student's other extra classes and anyone who has left are refused; an overlapping weekly class or a teacher on leave is a warning that **Book anyway** overrides (kept in the history). The database checks again when saving, under the same lock as batch class times, and a version number stops two people overwriting each other.
- Each class has its own page (code X-001 and up): details, **Join class**, its own **Meet room** made by the app's Google account, the register (opens 15 minutes before the start; late after 10 minutes; staff marks are final and corrections need a reason), who is in the Meet call while it is on (staff), **WhatsApp parent**, **Reschedule or change** (a reason is needed to move it or change the teacher), **Cancel** (who asked and why), **Restore**, **Book again** and a full **History** that nobody can change.
- Statuses worked out from the times and the register: Upcoming, Live, To mark, Done, No-show, Cancelled.
- New **Extra classes** page (menu, staff and teachers): filters (dates, status, student, teacher, subject, type, booked by, cancelled by, catch-ups only, code), status tiles and hours taught, **List**, **Needs attention** (staff: registers not taken, teachers who have left or are on leave, missing Meet rooms, students who have left, no-shows not rebooked) and **History**, each with a CSV export.
- Shown elsewhere: an **Extra classes** card on the student page (next 3, last 5 with the result, this term's counts); the teacher dashboard (extra classes in **Next class**, registers to take, and what the office changed in the last 48 hours: New, Moved, Cancelled, Back on, Now yours, Student added or taken off); the **Class Schedule** page (live cards with check-ins, and this week's table); the student and family dashboard and **My classes** (**I'm here, open class** checks in and opens Meet; "Extra classes: attended X of Y"). They are kept out of the weekly attendance % (decision of 14 Nov); the Attendance page links to them.
- When a student leaves, their upcoming extra classes are cancelled; on a class with other students they are just taken off.
- New tables `extra_classes`, `extra_class_students`, `extra_class_attendance` and `extra_class_events` (the history) in `20261115000001_extra_classes.sql` (Staging now, Production at go-live, after `20261114000001_meet_rooms.sql`). No new teacher rules: teachers and students read through checked functions. Nothing new in Google, `.env.local` or Vercel.
- Checked: 721 database checks pass (104 new in `71-extra-classes`), 658 without the AI folder (728 and 111 after the review changes above); type check, lint and build pass. Not yet tried against the real Staging database and Google.

**Files added / changed / removed:**
- `supabase/migrations/20261115000001_extra_classes.sql`, `Automation Testing/database/71-extra-classes.test.sql` — new; `supabase/clear_all_people_data.sql` — changed (clears the extra class tables too).
- `web/src/lib/extraClasses.ts`, `web/src/lib/extraMeet.ts` — new.
- `web/src/app/(portal)/extra-classes/` — new: `page.tsx`, `actions.ts`, `ExtraClassForm.tsx`, `formOptions.ts`, `bits.tsx`, `extra.module.css`, `new/page.tsx`, `[id]/page.tsx`, `[id]/edit/page.tsx`, `[id]/meet/route.ts`, `export/route.ts`.
- `web/src/app/(portal)/students/ExtraClassesCard.tsx`, `_dashboard/TeacherExtras.tsx`, `class-schedule/ExtraSchedule.tsx` — new; `students/[id]/page.tsx`, `_dashboard/NextClass.tsx`, `page.tsx`, `class-schedule/page.tsx`, `attendance/page.tsx`, `components/AppShell.tsx`, `components/icons.tsx` — changed.
- `web/src/app/(student)/me/myExtras.ts`, `me/classes/ExtraClasses.tsx`, `JoinExtraButton.tsx`, `extraActions.ts`, `extraClasses.module.css` — new; `me/page.tsx`, `me/classes/page.tsx` — changed.
- `Help/24-extra-classes.md` — new; `Help/README.md`, `Help/20-automation-testing.md`, `Help/13-staging-and-production.md` — updated.

### 2026-11-14 — "Submit" instead of "Hand in"; statuses Assigned, Submitted, Corrected (guide 09, section 2)
**What changed:**
- Every homework screen now says **Submit** instead of "Hand in": the button (**Submit**, **Submit (3 pages)**), the WhatsApp link page (title "Submit homework", "Submit your homework here"), the student's My homework page, the WhatsApp message and the nudge message, and staff hints and messages.
- Homework statuses are shown as **Assigned** (was Not handed in / To hand in), **Submitted** (was To mark / Handed in / Received) and **Corrected** (was Marked). **Excused** is unchanged. Student tabs and dashboard blocks: Assigned, Submitted, Corrected, Recently corrected. Staff dashboard: Submitted this week, Corrected this week, Corrected, not sent.
- Teacher actions keep their names: **🖊️ Mark**, **Needs marking**, the "N to mark" badge and the **To mark** tile.
- Words only: the database values (`pending`, `received`, `marked`, `excused`), code names (`handin_*`, `HandInForm`), the `/h/<code>` address and the `?tab=handed` / `?tab=marked` links are unchanged, so no SQL, nothing extra for Production and no test changes.
- Guides 03, 08, 09, 10 and 12 updated to the new words.

### 2026-11-14 — Class Schedule page with live Google Meet attendance (guide 21, section 12)
**What changed:**
- New staff page, menu › **Class Schedule**: **Live now** cards for classes on now (who is in the Google Meet call, the teacher in red as "teacher not detected" from 5 minutes after the start), class details with each student's Meet state, Join class press and register mark, **Today** and **This week**. It refreshes every 30 seconds while a class is on and the tab is on screen, and shows when it last updated.
- Each batch gets a **Meet room** made by the app's Google account (made by Create Google Classroom, or **Create Meet room** / **Recreate room** on the batch page). The app saves the room's name, not its link, and asks Google for the current link when someone presses Join class. Rooms are open (anyone with the link joins), as decided on 14 Nov.
- At class time, **Join class** opens the Meet room for students (after their check-in, as before), the teacher's batch page, the teacher's dashboard Next class box and the Batches list. Outside class time it opens Google Classroom as before.
- Honest labels: "No join detected", never "absent"; a Join class press is shown on its own, as a click, not as attendance. The page never changes the register. No teacher check-in table: the teacher's presence comes from Meet.
- People are recognised by their Google account: matched once from the Classroom class list by the teacher's or parent's email (only sure matches), or by staff with **This is…**; **Not them?** removes a wrong link.
- Light on Google and the database: Google is asked at most every 20 seconds per class (shared by every open page), the Classroom class list only while someone is unidentified (kept 2 minutes), the room link at most every 6 hours. No background jobs, nothing saved on each refresh.
- New tables `batch_meet_rooms` and `google_people` in `20261114000001_meet_rooms.sql` (Staging now, Production at go-live). Only the server writes them. The refresh token needs a fifth permission, `meetings.space.created`.
- Checked: 617 database checks pass (30 new), and 554 with `PROD_SQL=yes`; type check, lint and build pass. Against a pretend Google: rooms, links, recreate, matching (including a parent account shared by two children), paging, caching, no call / no room / Google errors and the teacher warning: 42 new checks pass, and the 43 Classroom checks still pass.
- Still to check against the real Google: that Classroom's account numbers match the ones Meet reports. If not, **This is…** still works.
- Same day, after the first test (a teacher shown as an unidentified guest): the class list is now looked at again whenever someone new is unidentified (before, at most once every 10 minutes per class, so a teacher joining after someone else waited up to 10 minutes); Gmail addresses match whatever their dots, + or capitals; each unidentified guest says why the app couldn't tell who it is.

**Files added / changed / removed:**
- `supabase/migrations/20261114000001_meet_rooms.sql`, `Automation Testing/database/66-meet-rooms.test.sql` — new.
- `web/src/lib/google/meet.ts`, `web/src/lib/meetRoom.ts`, `web/src/lib/liveClass.ts`, `web/src/lib/classSchedule.ts` — new; `web/src/lib/google/classroom.ts` (class members), `web/src/lib/classLink.ts` (shared class window), `web/src/lib/classroomSetup.ts` (makes the Meet room) — changed.
- `web/src/app/(portal)/class-schedule/page.tsx`, `actions.ts`, `LiveRefresh.tsx`, `schedule.module.css` — new.
- `web/src/app/(portal)/batches/meetActions.ts`, `MeetRoomBlock.tsx`, `[id]/meet/route.ts` — new; `ClassLinkSection.tsx`, `attendance.module.css`, `page.tsx`, `[id]/page.tsx`, `_dashboard/NextClass.tsx`, `_dashboard/homework.ts`, `(student)/me/classes/actions.ts`, `components/AppShell.tsx` — changed.
- `Help/21-class-link-attendance.md` (section 12), `Help/20-automation-testing.md`, `Help/13-staging-and-production.md`, `Help/15-teacher-login.md` — updated.

### 2026-11-13 — Next class box on the teacher dashboard (guide 15)
**What changed:**
- Teachers see a **Next class** box at the top of their dashboard: the next class (or "Class now" / "Starting soon" during its check-in time) with **Join class**, plus their next two classes in other batches. Join class uses the same link as their batch page.
- Kept fast: two small queries, only for teachers, loaded on their own (in Suspense), so the rest of the dashboard never waits for them. Staff dashboards are unchanged. No database change.

**Files added / changed:** `web/src/app/(portal)/_dashboard/NextClass.tsx` (new), `web/src/app/(portal)/page.tsx`, `dashboard.module.css`, `Help/15-teacher-login.md`.

### 2026-11-13 — Create Google Classroom button (guide 21, section 11)
**What changed:**
- On a batch with no class link, staff press **Create Google Classroom**. The app makes the class with its own Google account (the Drive account), makes it active if Google allows it (a personal Gmail class needs one **Accept** press in Classroom), gives students **Join class** as soon as it is active, and invites the batch's teacher. The teacher's Join class appears once they accept Google's email.
- Students' Join class is the class's **invite link** (the address plus the class code): the first press asks them to join, and after that it opens the class. The app doesn't invite or add students.
- The batch page shows the steps with **Finish setup** (carries on from the last step that worked, never makes a second class or invitation), **Check now**, **Resend invite** and **Disconnect**. Opening the page checks with Google every couple of minutes while something is waiting, otherwise once a day. No background jobs.
- A change of batch teacher is noticed: Finish setup takes back the old invitation and invites the new teacher.
- The Drive and Classroom code share one Google sign-in (`lib/google/auth.ts`). The refresh token needs new Classroom permissions (guide 21 section 11, steps 1 to 4).
- New table `batch_classrooms` in `20261113000002_classroom_setup.sql` (Staging now, Production at go-live). Only the server writes it.
- Checked: 587 database checks pass (24 new), and 524 with `PROD_SQL=yes`; type check, lint and build pass. Every setup path (a timeout while creating or inviting, two presses at once, a declined or removed teacher, a teacher change, Disconnect and Create again) was tried against a pretend Google: 43 checks pass.

**Files added / changed / removed:**
- `supabase/migrations/20261113000002_classroom_setup.sql`, `Automation Testing/database/69-classroom-setup.test.sql` — new.
- `web/src/lib/google/auth.ts`, `web/src/lib/google/classroom.ts`, `web/src/lib/classroomSetup.ts` — new; `web/src/lib/google/drive.ts` — uses `auth.ts`.
- `web/src/app/(portal)/batches/ClassroomStatus.tsx`, `ClassroomButton.tsx`, `classroomActions.ts` — new; `ClassLinkSection.tsx`, `classActions.ts`, `attendance.module.css`, `page.tsx`, `[id]/page.tsx`, `teachers/TeacherForm.tsx` — changed.
- `Help/21-class-link-attendance.md`, `Help/20-automation-testing.md`, `Help/13-staging-and-production.md`, `Help/05-gdrive-setup.md`, `Help/README.md` (guide 21 added to the index) — updated.

### 2026-11-13 — Attendance page and a new student attendance card (guide 21, section 10)
**What changed:**
- New **Attendance** page in the menu (staff and teachers): filters for dates, batch, student and teacher kept in the address; five tiles; tabs **Attendance List** (one batch as a grid of P / L / A / C boxes, corrected marks ringed, dates link to the register), **All Attendance** (one row per mark, 50 per page, with a Show filter), **Corrections** and **Needs attention** (registers to confirm, classes with no register, absent in a row); **Export CSV**.
- The student page Attendance card is redesigned so it stays the same size: period buttons (4 weeks, 12 weeks, This term, All), attended % and counts, warnings, one line of squares per class, and a link to the Attendance page.
- The batch page has **Attendance List** buttons to the new page.
- New read-only database functions in `20261113000001_attendance_report.sql` (Staging now, Production at go-live after the Prod Sql scripts). Teachers see only their own batches and students; the database checks it.
- `PROD_SQL=yes` test runs now also run the migrations dated after the Prod Sql scripts, as Production will.
- Checked: 563 database checks pass (45 new), and 500 with `PROD_SQL=yes`; type check, lint and build pass.

**Files added / changed / removed:**
- `supabase/migrations/20261113000001_attendance_report.sql`, `Automation Testing/database/68-attendance-report.test.sql` — new.
- `web/src/lib/attendanceReport.ts`, `web/src/app/(portal)/attendance/page.tsx`, `attendance.module.css`, `export/route.ts` — new.
- `web/src/app/(portal)/students/AttendanceCard.tsx` (rewritten), `attendanceCard.module.css` (new), `students/[id]/page.tsx`, `batches/[id]/page.tsx`, `batches/AttendanceSection.tsx`, `components/AppShell.tsx` — changed.
- `Automation Testing/run-database-tests.sh`, `Help/21-class-link-attendance.md`, `Help/20-automation-testing.md`, `Help/13-staging-and-production.md` — updated.

### 2026-11-12 — Prod Sql: a new Production database in 4 files
**What changed:**
- New folder `Prod Sql` builds a new, empty Production database in one go, instead of running the 29 migration files one by one: `01_schema.sql` (every table, function, view and rule written once in its final form; all-or-nothing), `02_seed.sql` (4 subjects, 54 topics; safe to run twice), `03_first_admin.sql` and `04_check.sql` (read-only; every row must say yes).
- Checked: a database built from these files is identical to one built from the 29 migrations up to `20261111000003`, and all 455 database checks pass on it. Also tried as a non-superuser owner (like Supabase) and with no default table rights: same permissions.
- Not included: the AI question bank (`supabase/migrations/AI`).
- Found on the way: `supabase/seed.sql` says it is safe to re-run, but running it twice doubles the curriculum topics (there is no unique rule on them). `Prod Sql/02_seed.sql` skips a subject that already has topics.

**Files added / changed / removed:**
- `Prod Sql/README.md`, `01_schema.sql`, `02_seed.sql`, `03_first_admin.sql`, `04_check.sql` — new.
- `Automation Testing/run-database-tests.sh` — `PROD_SQL=yes` builds from `Prod Sql` instead of the migrations (AI tests skipped).
- `Help/13-staging-and-production.md` (section 4), `Help/20-automation-testing.md` (section 2) — updated.

### 2026-11-11 — Test runner safety check
**What changed:**
- The database test runner deletes and rebuilds the database it is pointed at. Before, it only refused a server address containing "supabase". Now it runs only on this computer's own Postgres (or GitHub's), refuses `PGSERVICE`, and only deletes a database whose name contains "test". A test server in Docker needs `ALLOW_TEST_HOST=yes`.
- Checked: refused for a Supabase address, a pooler address, another server's address, `TEST_DATABASE=postgres` and `PGSERVICE`; all 518 checks still pass locally.

**Files added / changed / removed:**
- `Automation Testing/run-database-tests.sh` — changed. `Help/20-automation-testing.md` — updated.

### 2026-11-11 — Hand-ins recorded by the server only (guide 23, E2)
**What changed:**
- Recording a handed-in file is now done only by the app's server, straight after it has uploaded the file to Drive. Before, anyone with a WhatsApp link (or a student login) could call the database directly and add a link to any website as a "handed-in file".
- The saved address is always worked out from the Drive file id, so it can only open the Drive file.
- Two uploads at the same moment can no longer go past the 20-file limit.
- If saving to the database fails after the upload, the file is moved to the Drive bin, so no stray copies are left in the student's folder.
- Families and students see no difference.

**Files added / changed / removed:**
- `supabase/migrations/20261111000003_handin_server_only.sql` — new (run on Staging; Prod at go-live after `20261111000002`). Safe to run twice. It removes `my_handin_record`, so run it together with the app change.
- `web/src/lib/homework/handin.ts` (`uploadHandIn` is now `saveHandIn`: upload, record, bin on failure), `web/src/app/h/[code]/actions.ts`, `web/src/app/(student)/me/homework/actions.ts` — changed. Needs `SUPABASE_SECRET_KEY`, which is already set for invites.
- `Automation Testing/database/40-handin-link.test.sql`, `30-student-and-family.test.sql`, `90-database-checks.test.sql` — updated (518 checks, all passing).
- `Help/23-engineering-audit.md` (E2 status) — updated.

**How to check it works:**
- Run the SQL on Staging, then hand in a photo through a WhatsApp link and through a student login. Both should show on the batch page as before.

### 2026-11-11 — Security updates: Next.js and the PDF viewer (guide 23, E1)
**What changed:**
- **Next.js 15.5.27 → 15.5.29** (patch release, fixes a critical image-optimiser problem and a Server Actions denial of service), with `eslint-config-next` to match.
- **`pdfjs-dist` 5.7 → 6.5.438**, the PDF viewer on the marking page. The old one could run JavaScript hidden in a crafted PDF, and staff open families' PDFs there. No code change was needed: the marking page works the same.
- `package.json` has a new `overrides` entry that lifts the copy of PostCSS inside Next.js to 8.5.32 (it had published problems too; it is only used when building).
- `npm audit --omit=dev`: 0 problems (was 1 critical, 2 high).
- GitHub run: a new step runs `npm audit` and fails on a high or critical problem; Node.js 22 (the new PDF viewer asks for 22.13 or later).
- Checked on a copy: type check, lint and build pass; marking page tested in a browser with a 2-page PDF and a photo (pages show, pen marks draw).

**Files added / changed / removed:**
- `web/package.json`, `web/package-lock.json` — changed. Run `npm install` in `web` afterwards.
- `Automation Testing/setup/automation-tests.yml` — audit step, Node.js 22. Copy it to `.github/workflows/` again if you already copied it.
- To delete by hand: `web/public/file.svg`, `globe.svg`, `next.svg`, `vercel.svg`, `window.svg` (left over from the Next.js starter; nothing uses them).
- `Help/23-engineering-audit.md` (E1 status), `Help/20-automation-testing.md` — updated.

**How to check it works:**
- `cd web`, `npm install`, `npm run dev`; open a batch's homework, press 🖊️ Mark on a handed-in PDF and on a photo, draw, and Save & close.

### 2026-11-11 — Full engineering audit (guide 23)
**What changed:**
- A read-only audit of the whole codebase, written up as `Help/23-engineering-audit.md` in **Process Improvement / Optimization**. No app code, migration or setting was changed.
- It checks every finding from guides 17, 18 and 19 against today's code, and adds new findings E1–E14. The top ones: update Next.js to 15.5.29 and the PDF viewer `pdfjs-dist` to 6.x (published security problems); make the hand-in link's "record a file" step server-only (it accepts any web address today); fix the batch page's 1,000-row limit for files (D6), which will bite after about one term; switch on the GitHub test run; decide on backups.
- Checked on a copy: all 511 database checks, type check, lint and build pass.

**Files added / changed / removed:**
- `Help/23-engineering-audit.md` — new. `Help/README.md` — row 23.

### 2026-11-11 — Students list: create missing Drive folders
**What changed:**
- A student without a Google Drive folder can't hand in homework ("Your homework folder is not ready yet"). The **Students** list now shows an amber box when any current student has no folder, naming them, with a **Create missing folders** button that makes them all (5 at a time, with progress). Those students also get a **No Drive folder** badge in the list.
- Staff only (teachers don't see it). The **Create Drive folder** button on a single student's page is unchanged.
- No database change.

**Files added / changed / removed:**
- `web/src/app/(portal)/students/MissingFolders.tsx` — new.
- `web/src/app/(portal)/students/page.tsx`, `students/actions.ts` (`createMissingDriveFolders`) — changed.

### 2026-11-11 — Add student: possible duplicate warning
**What changed:**
- On **Students › Add student**, once First name, Last name and Year group are filled in, the form checks for a student with the same first name, last name and year group (ignoring capitals and spaces at the ends, any status). If one exists, an amber box lists them with links, and a tick box **"This is a different student. Add them anyway."** must be ticked before **Save** works.
- The server checks again when saving, so the warning can't be skipped. Editing an existing student is not checked.
- Not covered yet: **Convert to student** from an enquiry, and bulk import (which already matches by full name).
- No database change.

**Files added / changed / removed:**
- `web/src/app/(portal)/students/duplicates.ts`, `DuplicateWarning.tsx` — new.
- `web/src/app/(portal)/students/StudentForm.tsx`, `students/actions.ts`, `web/src/components/ui.module.css` (`.alertWarn`) — changed.

### 2026-11-11 — Batch page: sections that open and close
**What changed:**
- Every part of the batch page is now a **section that opens and closes** (press its header). **Students** and **Upload Homework** start open; **Lesson plan**, **Attendance**, **Class notes and documents**, **Google Classroom** and **Batch settings** start closed. A closed section still shows one line of what is in it, for example "Term 1: 4 of 20 lessons completed · now on Y5-T1L5", "Last class 10 Nov: 3 of 3 attended" or "2 notes · latest 11 Nov".
- A **section bar** under the title (Students, Lesson plan, 📘 Homework, Attendance, Class notes, Google Classroom, Batch settings) stays at the top while scrolling. Pressing a name opens that section and moves to it; 📘 Homework goes straight to the latest homework. **Expand all** and **Collapse all** are at the end of the bar (wider screens).
- A section you open or close stays that way for the rest of the visit (this browser tab), so a save that reloads the page doesn't fold it away. Choosing a term or module opens Lesson plan, and choosing a class date opens Attendance, by themselves.
- The title line now shows places, the teacher and the class times. **Join class** is the one button next to the title.
- The batch details form moved into **Batch settings** at the end of the page, and **Close batch** moved there too, in a red box, and now asks "Are you sure?" first.
- In Class notes, the form folds away behind **＋ Add a note** once the batch has notes, so the notes list comes first.
- No database change. Built with the same colours and card style as the rest of the app; works with the keyboard and screen readers (native `<details>`).

**Files added / changed / removed:**
- `web/src/components/Section.tsx`, `Section.module.css`, `SectionNav.tsx`, `SectionNav.module.css` — new, reusable on other pages.
- `web/src/app/(portal)/batches/[id]/page.tsx`, `HomeworkSection.tsx`, `LessonPlanner.tsx`, `AttendanceSection.tsx`, `ClassLinkSection.tsx`, `ClassNotesSection.tsx`, `classNotes.module.css`, `BatchForm.tsx` (new `embedded` option) — changed. `web/src/components/ui.module.css` — `.group` and `.dangerZone` added.

### 2026-11-11 — Class notes and documents
**What changed:**
- Batch page: a new **Class notes and documents** card (and a **Class notes** button at the top). Staff and the batch's teacher add a note with a title, an optional lesson plan topic (Lesson library lesson or curriculum topic), text, and a document (PDF, Word, PowerPoint, Excel or photo, up to 50 MB) or a link. **Remove** takes a note away; the file stays in Google Drive.
- Student login: a new **Class Notes/Documents** tab (**Notes** on phones) listing the notes of the student's current classes, newest first, with subject tabs when there is more than one class. Documents open through the app.
- Files go to Google Drive under **PencilMaths › Class notes › &lt;batch code&gt;**, sent straight from the browser like marked sheets (4 MB fallback through the server).
- Teachers see and add notes only on their own open batches. Students only see notes of batches they are in now.
- 45 new automation checks (511 in all, all passing). Guide 22.

**Files added / changed / removed:**
- `supabase/migrations/20261111000002_class_notes.sql` — new (run on Staging; Prod at go-live after `20261106000001`). Safe to run twice.
- `web/src/lib/classNotes.ts`, `web/src/app/(portal)/batches/notesActions.ts`, `ClassNoteForm.tsx`, `ClassNotesSection.tsx`, `classNotes.module.css`, `web/src/app/(portal)/class-notes/[id]/route.ts`, `web/src/app/(student)/me/notes/page.tsx`, `notes.module.css`, `web/src/app/(student)/me/notes/[id]/route.ts`, `web/src/app/(student)/nav.module.css` — new.
- `web/src/app/(portal)/batches/[id]/page.tsx`, `web/src/app/(student)/StudentNav.tsx` — changed.
- `Automation Testing/database/67-class-notes.test.sql` — new. `Help/22-class-notes.md` — new; `Help/README.md` — row 22.

### 2026-11-10 — AI stage 1: question bank database
**What changed:**
- First step of the AI plan (`Help/AI/01-ai-plan.md`, Part 1). Each Lesson library worksheet can now hold its questions and answers in **versions**: draft → approved → retired. Approved versions are frozen, and any change makes a new version.
- An admin or a teacher of that subject and year group approves each version, for one exact PDF. If the PDF is replaced later, the worksheet shows "PDF changed". Students and families see none of it.
- Keyword search over approved questions (`search_questions_keyword`): the baseline that embeddings must beat later.
- No screens yet. The Worksheet review page is the next step.
- 63 new automation checks (358 in all, all passing). The script was run twice to check it is safe to repeat.

**Files added / changed / removed:**
- `supabase/migrations/AI/20261110000001_question_bank.sql` — new, in the new `AI` folder (run on Staging; Prod at go-live after `20261108000001`). Safe to run twice.
- `Automation Testing/database/95-question-bank.test.sql` — new; `90-database-checks.test.sql` — 34 teacher rules (was 29); `run-database-tests.sh` — also runs `supabase/migrations/AI/`.
- `Help/AI/02-question-bank.md` — new; `Help/README.md` — AI section updated.

### 2026-11-09 — Dashboard: full batches no longer in Needs attention
**What changed:**
- **Needs attention** no longer lists "TB-2 is full". It now shows students without a batch or teacher, homework to mark, and enquiries waiting 7 or more days. Batch places are still shown in the Open batches tile and the batch places chart.
- No database change.

**Files added / changed / removed:**
- `web/src/app/(portal)/_dashboard/data.ts`, `Help/03-core-admin-screens.md`, `Help/10-testing-guide.md` — updated.

### 2026-11-08 — GCSE - H and GCSE - F instead of Year 11, 12 and 13
**What changed:**
- Every year picker and label now goes Year 1 … Year 10, **GCSE - H**, **GCSE - F**. Lists and charts show `GCSE-H` / `GCSE-F`. Year 13 can't be chosen any more. Behind the scenes the numbers stay: 11 = GCSE - H, 12 = GCSE - F.
- Screens: student, batch, enquiry and teacher forms and pages, the Students, Batches, Enquiries and Teachers lists, the Curriculum page, the Lesson library, the dashboard (chart, places, Needs attention) and the student pages.
- **Bulk import** accepts `GCSE-H` and `GCSE-F` (also `GCSE - H`, `GCSE Higher`, `Foundation` …) in the Year column. A file that still says Year 11, 12 or 13 is refused with a message.
- **Lesson library:** GCSE lesson codes start with `GH-` / `GF-`; worksheets go to `Homework library/Maths GCSE - H` (or `- F`).
- ⚠️ As asked, the database script **deletes all Year 11, 12 and 13 data**: students, their families when no other child, batches, enquiries, Lesson library lessons and curriculum topics. Google Drive files are kept. Guide 02 has a query that shows what will be deleted.
- 23 new automation checks (295 in all, all passing). The script was also tested on test data with Year 11–13 students, batches, lessons and enquiries, and run twice.

**Files added / changed / removed:**
- `supabase/migrations/20261108000001_gcse_year_groups.sql` — new (run on Staging; Prod at go-live after `20261106000001`, see the warning in guide 13). Safe to run twice.
- `web/src/lib/options.ts` (`YEARS` 1–12, `yearLabel`, `yearShort`, `lessonCodePrefix`), `web/src/lib/format.ts` (`yearRange`).
- `web/src/app/(portal)/`: `students/StudentForm.tsx`, `students/page.tsx`, `students/[id]/page.tsx`, `batches/BatchForm.tsx`, `batches/page.tsx`, `batches/[id]/page.tsx`, `enquiries/EnquiryForm.tsx`, `enquiries/page.tsx`, `enquiries/[id]/page.tsx`, `teachers/TeacherForm.tsx`, `subjects/actions.ts`, `subjects/[id]/page.tsx`, `lesson-library/actions.ts`, `lesson-library/page.tsx`, `_dashboard/data.ts`, `settings/import/ImportForm.tsx`.
- `web/src/app/(student)/me/page.tsx`, `web/src/app/(student)/me/classes/page.tsx`.
- `Automation Testing/database/85-gcse-year-groups.test.sql` — new; `70-students.test.sql` — Year 13 refused.
- `Help/02` (GCSE section), `Help/10`, `Help/13`, `Help/14`, `Help/16`, `Help/20` — updated.

### 2026-11-06 — Automation testing: 272 database checks, run by GitHub before go-live
**What changed:**
- New folder **`Automation Testing`** at the top of the project. It builds a fresh test database from every migration and checks 272 rules: staff, teacher, student and family access, the WhatsApp hand-in link, batches (places, class-time clashes, closing), homework (Set homework, Mark completed, separate maximum marks), saving students, Bulk import, and whole-database safety rules.
- GitHub runs them by itself on every push to `staging` (**Actions › Automation tests**), together with the app's type check, lint and build. There is also a **Run workflow** button.
- Going live now starts with a check that the latest run is green (guide 13, step 0).
- The tests never touch Staging or Production. No app code or migration changed.
- Checked that the tests notice mistakes: with three rules broken on purpose (a teacher rule, the batch places check and one table's security), 15 checks failed with clear messages.

**Files added / changed / removed:**
- `Automation Testing/` — new: `README.md`, `run-database-tests.sh`, `database/supabase-stub.sql`, `database/helpers.sql`, `database/fixtures.sql` and nine `database/NN-area.test.sql` files.
- `.github/workflows/automation-tests.yml` — new (the GitHub run). Copy it there from `Automation Testing/setup/` once (guide 20, section 5).
- `Help/20-automation-testing.md` — new.
- `Help/README.md`, `Help/10-testing-guide.md`, `Help/13-staging-and-production.md`, `Help/17-architecture-review.md` (F9 partly done) — updated.

### 2026-11-06 — Faster database: same access rules, much faster staff screens
**What changed:**
- The database's access rules now check each table against short lists worked out once per query: the signed-in teacher's batches, students and homework. Before, they ran several lookups on every row. For staff, the teacher lists are empty, so the check costs almost nothing.
- Staff and admin checks are worked out once per query: `(select is_staff())`.
- New indexes for the dashboard's homework lists and counts, and for five foreign keys. The Batches list view works its counts out once for all batches instead of 8 sub-queries per batch.
- **Nobody sees or can change anything different.** Tested on a local copy of all migrations with a few years of test data: the same rows in every table for an admin, a teacher and a student, and the same teacher add/change/delete checks. Staff lists went from 20–30 s to 0.02–0.05 s at that size. Today's Staging data is small, so the difference shows as the data grows.
- No app change. Not fixed by this script: the batch page's 1,000-row limit for files (guide 18, D6).

**Files added / changed / removed:**
- `supabase/migrations/20261106000001_faster_database.sql` — new (run on Staging; Prod at go-live after `20261105000002`). Safe to run twice.
- `Help/18-database-performance-review.md` — status lines: D1–D4 built.
- `Help/18-database-performance-draft.sql` — now only points to the migration; it can be deleted.
- `Help/02-database-supabase.md`, `Help/13-staging-and-production.md`, `Help/15-teacher-login.md`, `Help/19-page-speed-review.md`, `Help/README.md` — updated.

### 2026-11-06 — New Help section: Process Improvement / Optimization
**What changed:**
- The Help index (`Help/README.md`) has a new section, **Process Improvement / Optimization**, for reviews of speed, safety and simplicity and the fixes they suggest.
- The database performance review of 5 Nov 2026 is now guide 18 in that section. Its draft fix script sits next to it. The draft has **not** been run on Staging or Production, and no app code or migration changed.
- The architecture review (guide 17) moved from the main table into this section. The page speed review of 3 Nov 2026 is now guide 19 there, with a progress table: P2–P5 done, P6 and P8 partly done, P1 still to check, P7 replaced by guide 18 D1, P9 not started.

**Files added / changed / removed:**
- `Help/18-database-performance-review.md` — new (findings D1–D8, timings, good practice for new scripts, suggested order).
- `Help/18-database-performance-draft.sql` — new. A draft only, not a migration; it becomes `supabase/migrations/20261106000001_faster_database.sql` if adopted.
- `Help/19-page-speed-review.md` — new (the 3 Nov review, findings P1–P9, with what has been done since).
- `Help/17-architecture-review.md` — links to guide 19.
- `Help/README.md` — new section with rows 17, 18 and 19 (17 moved from the main table); the "New guide" convention mentions the new section.

### 2026-11-05 — A separate maximum mark for each homework sent together
**What changed:**
- In the **Mark completed** pop-up (Lesson library lessons), each ticked homework now has its own **out of** box next to it, instead of one Maximum mark for all of them. So Hw-1 can be out of 10 and Hw-2 out of 20. An empty box means no maximum mark. Set on and Due on are still shared.
- Set homework, and Mark completed for curriculum topics, send one homework at a time, so they keep their single Maximum mark box.

**Files added / changed / removed:**
- `supabase/migrations/20261105000002_lesson_homework_marks.sql` — new (run on Staging; Prod at go-live after `20261105000001`). Updates `complete_lesson` to read a maximum mark for each homework. Safe to run twice. Until it is run, homework sent from the pop-up gets no maximum mark.
- `web/src/app/(portal)/batches/CompleteLesson.tsx`, `web/src/app/(portal)/batches/actions.ts` (`completeLesson`) — changed.
- `Help/14-lesson-planner.md` — updated.

**How to check it works (on Staging):**
- Run the script in the Staging SQL editor.
- Batch page › a library lesson › Mark completed: tick Hw-1 and Hw-2, set 10 and 20, Send. The Homework section shows "out of 10" and "out of 20".
- Tick one with an empty box: that homework has no maximum. Enter 0: refused with "Each maximum mark must be more than 0."

### 2026-11-05 — A teacher can't be given the same class time twice
**What changed:**
- Creating or saving a batch is now refused, with a message, if one of its class times (day and start time) is already assigned to the same teacher in another open batch. For example *"Agnes Smith already teaches B-004 on Monday at 16:00. Choose another time or another teacher."* Closed batches don't count.
- The same check runs when a batch is given a different teacher, when a closed batch is reopened, and in Bulk import (the clash is listed as a problem and nothing is imported).
- The check is in the database, so two people saving at the same moment can't both get through.

**Files added / changed / removed:**
- `supabase/migrations/20261105000001_teacher_time_clash.sql` — new (run on Staging; Prod at go-live after `20261103000003`). Adds the check (`check_teacher_times` and two triggers) and updates `save_batch` so the old times are cleared before the teacher changes. Safe to run twice.
- `web/src/app/(portal)/batches/actions.ts` — reopening a batch now shows the database's message.
- `Help/03-core-admin-screens.md` — Batches: the rule, and a query that lists any clashes made before the check.

**How to check it works (on Staging):**
- Run the script in the Staging SQL editor. Optionally run the query in guide 03 §6 to see any clashes already there.
- New batch with the same teacher, day and time as an existing open batch: refused with the message. A different time: saved.
- The same day and time with a different teacher: saved.
- Change a batch's teacher to one who already teaches at that time: refused.
- Close a batch, create another at the same time for the same teacher, then reopen the first: refused.

### 2026-11-03 — Architecture review added to Help
**What changed:**
- The architecture review (findings F1–F24 and the roadmap) is now guide 17, with a progress table at the top and a status line under each finding. Done: F3, F4, F5, F7, F10, F15, F18, F19. Partly done: F2, F16. Waiting for a decision: F14.

**Files added / changed / removed:**
- `Help/17-architecture-review.md` — new. `Help/README.md` — new row. No code or database change.

### 2026-11-03 — Simpler code: fewer tools, shared login code, saved Drive folders
**What changed:**
- **Tailwind removed.** It was installed by `create-next-app` but never used (decision 7: plain CSS). The two packages are gone from `package.json`, and `postcss.config.mjs` no longer loads anything. Nothing looks different.
- **`/auth/callback` removed.** Invite and password-reset emails both land on `/auth/accept`, so the old page was not used. It now only redirects to `/login` until you delete its folder. `/auth/confirm` is kept for custom email (SMTP) later and says so at the top.
- **One copy of the login code.** Students (family login) and Teachers used to have their own copies of "invite / resend invite / remove login". Both now use `web/src/lib/logins.ts`. Same buttons and messages; removing a login now also reports it if the database refused to unlink it.
- **Drive folders are remembered.** The first time the app finds or makes a Drive folder (PencilMaths, Students, a student's folder, Homework, Lesson library…), it saves the folder's id in a new table `drive_folders`. After that it uses the id straight away instead of searching Drive by name on every upload. Uploads and hand-ins need fewer Drive calls, and two uploads at the same moment can no longer make two folders with the same name (the spare one goes to the Drive bin).
- **One retry on Drive hiccups.** If Google says it is busy (429), or has a brief error (500–504) on a read or change, the app waits under a second and tries once more. It does not repeat an upload or folder creation after a 5xx, in case Google made it anyway.
- If a saved folder has gone (an upload into it gets "not found"), the app forgets it and the next try finds or makes the folder again.

**Files added / changed / removed:**
- `web/package.json`, `web/package-lock.json`, `web/postcss.config.mjs` — changed (Tailwind removed). Please delete `web/postcss.config.mjs` and run `npm install` in `web`.
- `web/src/app/auth/callback/route.ts` — now a stub; please delete the `web/src/app/auth/callback` folder. `web/src/app/auth/confirm/route.ts`, `web/src/app/reset-password/page.tsx` — comments only.
- `web/src/lib/logins.ts` — new. `web/src/app/(portal)/students/actions.ts`, `web/src/app/(portal)/teachers/actions.ts` — changed.
- `web/src/lib/google/folderIds.ts` — new. `web/src/lib/google/drive.ts` — changed.
- `supabase/migrations/20261103000003_drive_folder_ids.sql` — new (run on Staging; Prod at go-live after `20261103000002`). Adds the `drive_folders` table; only the server can read or write it. Safe to run twice. Before it is run, the app just searches Drive by name as before.

**Good to know:**
- **Don't put the app's folders in the Drive bin.** The app now trusts its saved ids, so a binned folder would keep receiving files. If it happens, restore the folder from the bin. If you ever want the app to look everything up again, empty the table: `delete from drive_folders;` (safe; it refills itself).

**How to check it works (on Staging):**
- Run `20261103000003_drive_folder_ids.sql` in the Staging SQL editor.
- Pages look the same as before (no Tailwind).
- Forgot password on the login page: the email link opens the "Choose a new password" screen.
- Students: give a family login, resend the invite, remove the login. Teachers: invite, resend, remove login.
- Make a new student's Drive folder, upload a homework sheet, and send a hand-in link upload. Then in Supabase, Table editor › `drive_folders` shows rows for the folders used. A second upload is a little quicker.

### 2026-11-03 — Clearer access checks, and saves that report every failure
**What changed:**
- **Homework, marking and lesson-plan actions now check who is asking first.** A new `requireStaffOrTeacher()` lets staff and teachers through and stops anyone else (a student or family login, or a signed-out caller) before any work starts. Where an action already reads the homework or batch first, the check runs alongside that read, so saves are no slower. The database rules still limit a teacher to their own batches, as before.
- **Staff settings** (change role, deactivate) now use the admin check (`requireAdmin`) as well as the database rule.
- **Save & send on the marking page** now says so if your pen marks couldn't be kept for changing later (the sheet and mark are still sent).
- **Remove homework file** now reports a failure if the database refused, instead of saying "removed".
- **Delete homework** deletes the homework first and only then its file rows (before, a refused delete left the homework without its files). Its corrected-sheet rows are removed too; all files stay in Google Drive.
- Two tidy-up steps after sending a marked sheet (removing the earlier corrected sheet, clearing the unsent copy) are logged clearly if they fail. An unsent copy is only put in the Drive bin once it has been cleared, so the batch page never offers Send for a file that is gone.

**Files added / changed / removed:**
- `web/src/lib/auth.ts` (`requireStaffOrTeacher`), `web/src/app/(portal)/batches/actions.ts`, `web/src/app/(portal)/batches/[id]/mark/actions.ts`, `web/src/lib/homework/corrections.ts`, `web/src/app/(portal)/settings/staff/actions.ts` — changed.
- No database script.

**How to check it works (on Staging):**
- As admin and as a teacher: set homework, add and remove a homework file, mark a hand-in (Save & send, and Save & close then Send), give past homework, start and complete a topic or lesson. All work as before.
- As admin: delete a homework; change a staff member's role. As operations staff: Settings › Staff is still refused.
- As a student: the portal pages still send you to /me.

### 2026-11-03 — Faster pages: loading placeholders, fewer login checks, lighter dashboard
**What changed:**
- **Loading placeholders.** Clicking a link in the portal or the student area now shows grey placeholder bars straight away, with the menu still in place, until the page is ready. Before, the old page stayed on screen with no sign anything was happening. Quick pages don't flash them: they only appear after 0.15 s.
- **The login is checked once per page instead of 2–3 times.** The check now uses `getClaims()`: it checks the login token itself, and once the Supabase project uses the newer signing keys it needs no call to Supabase at all (see below). Admin pages (Subjects, Settings, Lesson library, Google Drive) no longer check the login and staff record a second time. A student's dashboard is fetched once instead of twice (layout and page shared it). Security is unchanged: forged or expired logins are still refused, and the database rules still check every query.
- **Lists and the batch page load their data at the same time** as the "who is this?" check, not after it. The batch page now runs its queries side by side (about 7 waits in a row before, 3 now), and its homework files, drafts and worksheets are fetched together.
- **Lighter dashboard.** Taken off: the date range filter, Attendance tile and chart, Classes logged (and "classes not logged" in Needs attention), the Homework handed in % tile, and the Hand-in rate by batch chart. Added: an **Open batches** tile (places used). The students part no longer works out every student's attendance figures. The Homework section loads on its own, so the rest of the dashboard shows first. "+N new" students now means the last 4 weeks.

**To get the full speed-up (optional; Staging first, then Production when you go live):** in Supabase open **Project Settings › JWT Keys**. If it says the project uses the **legacy JWT secret**, migrate to the new **JWT signing keys** and follow the steps (create the standby key, then rotate). Don't revoke the legacy secret afterwards. Until this is done, the login check still asks Supabase once per page, as before, so nothing breaks.

**Files added / changed / removed:**
- `web/src/components/Skeleton.tsx`, `Skeleton.module.css`, `web/src/app/(portal)/loading.tsx`, `web/src/app/(student)/loading.tsx`, `web/src/app/(student)/me/myDashboard.ts` — new.
- `web/src/lib/auth.ts` (`getUserId`, `getViewer` looks up staff and teacher at once, `requireAdmin` reuses it), `web/src/middleware.ts` (`getClaims`), `web/src/app/(portal)/layout.tsx`, `web/src/app/(student)/layout.tsx`, `web/src/app/(student)/me/page.tsx`, `web/src/app/(student)/me/classes/page.tsx`, `web/src/app/(portal)/settings/staff/page.tsx` — changed (login checked once).
- `web/src/app/(portal)/students/page.tsx`, `batches/page.tsx`, `batches/[id]/page.tsx`, `batches/HomeworkSection.tsx` — changed (queries side by side).
- `web/src/app/(portal)/page.tsx`, `dashboard.module.css`, `_dashboard/data.ts`, `_dashboard/homework.ts`, `_dashboard/HomeworkPanel.tsx` — changed (lighter dashboard). `_dashboard/Sparkline.tsx` is no longer used and can be deleted.
- `Help/03-core-admin-screens.md` — updated (section 8).
- No database script.

**How to check it works (on Staging):**
- Sign in as admin, as a teacher and as a student: each lands where it did before, and signing out still goes to the login page.
- Click between Students, Batches and a batch: grey placeholders show at once, then the page.
- The dashboard shows the three tiles, Needs attention, Homework (it may fill in a moment after the rest), the student charts, batch places and the enquiry pipeline, with no attendance.
- On a batch page, everything works as before: lesson plan, Give past homework, homework files, marking.
- Subjects and Settings still open for an admin, and still send operations staff and teachers back to the dashboard.

### 2026-11-03 — Created / modified dates on the lists
**What changed:**
- The **Students**, **Batches**, **Teachers** and **Subjects** lists have a new **Created / modified** column: the date the record was added and, under it in grey, "Modified …" with the date it was last changed (only once it has been changed). Dates are UK dates.
- "Modified" now only moves when something in the record really changes. Pressing Save without changing anything, reordering subjects, or running the same bulk import again doesn't count.
- Subjects didn't record these dates before. Existing subjects show "—" as their created date; they get a modified date the next time they are changed. New subjects get both.
- Changes to a student's subjects or batch, a batch's students or topics, and a subject's curriculum topics are saved in other tables, so they don't change these dates unless the record itself is saved too.

**Files added / changed / removed:**
- `supabase/migrations/20261103000002_created_modified_dates.sql` — new (run on Staging; Prod at go-live after `20261103000001`). Adds the dates to `subjects`, changes the four "modified" triggers to fire only on a real change, and adds `created_at` / `updated_at` to the `student_list`, `batch_list` and `teacher_list` views.
- `web/src/components/CreatedModified.tsx` — new (the table cell).
- `web/src/lib/format.ts` (`formatDay`, a date in UK time), `web/src/components/ui.module.css` (`.stamp`), `web/src/app/(portal)/students/page.tsx`, `batches/page.tsx`, `teachers/page.tsx`, `subjects/page.tsx` — changed.
- `Help/03-core-admin-screens.md`, `Help/13-staging-and-production.md` — updated.

**How to check it works (on Staging, after running the script):**
- Open each of the four lists: the new column shows a created date for students, batches and teachers, and "—" for existing subjects.
- Edit a student's school and save: the list shows "Modified" with today's date. Open another student and press Save without changing anything: its dates stay the same.
- Rename a subject: it shows "Modified" with today's date. Add a subject: it shows today's created date.
- Before the script is run, these four lists show the "Something went wrong" page.

### 2026-11-03 — Saves all at once, and friendly error pages
**What changed:**
- **Saving a batch, setting homework, completing a topic and completing a lesson now happen all at once.** Each is one database function, so if any part fails (a lost connection, a rule that says no), nothing is saved and the page says so. Before, a problem halfway could leave a batch with no class times, or a homework that no student was given.
- A homework file is uploaded to Google Drive first; the homework, its students and its file are then saved together. If the save fails, the file just uploaded goes to the Drive bin.
- Teachers keep exactly the same rights: the functions run with the signed-in person's own rights, so the existing rules still decide.
- **Friendly error pages.** A page that fails to load shows "Something went wrong" with **Try again** (inside the portal and the student area the menu stays), instead of Next.js's blank error screen. A wrong address or an old hand-in link shows "Page not found".

**Files added / changed / removed:**
- `supabase/migrations/20261103000001_atomic_saves.sql` — new (run on Staging; Prod at go-live after `20261102000001`). Adds `save_batch`, `set_homework`, `complete_topic`, `complete_lesson`.
- `web/src/app/(portal)/batches/actions.ts`, `web/src/lib/homework/sheets.ts` — changed (use the new functions).
- `web/src/components/ProblemPage.tsx`, `web/src/app/error.tsx`, `web/src/app/global-error.tsx`, `web/src/app/not-found.tsx`, `web/src/app/(portal)/error.tsx`, `web/src/app/(portal)/not-found.tsx`, `web/src/app/(student)/error.tsx` — new.
- `Help/13-staging-and-production.md` — updated (script added to the go-live list).

**How to check it works (on Staging, after running the script):**
- Create a batch with two class times, then edit it: change the teacher and the times. Both saves show "Batch saved"; the students' teacher follows the batch.
- Set a homework with a file: it reaches every student in the batch and the file opens.
- Complete a topic, and a Lesson library lesson with Hw-1 and Hw-2 ticked: the homework is sent once; completing again sends nothing new. Tick a sheet with no worksheet: nothing is sent and the message names the sheet.
- Open a made-up address such as `/h/abc`: the "Page not found" card shows.
- Before the script is run, these saves say "run 20261103000001_atomic_saves.sql in Supabase first".

### 2026-11-02 — Settings menu and Bulk import
**What changed:**
- New **Settings** link in the sidebar (admins only). It opens to **Staff** (moved from the main menu; old `/staff` links still work) and **Bulk import**.
- **Bulk import** reads a spreadsheet (Year, Batch, Student Name, Teacher Name, Batch Time, optional Subject) and adds or matches teachers, batches with their class times, and students, then puts each student in their batch and makes Drive folders for new students. **Check file** shows what will happen without saving; importing the same file twice adds nothing (guide 16).
- Batches can have a **name** ("Batch 1"), shown next to the code and editable on the batch page.
- The **last name is optional** for students and teachers (many are known by one name).
- Standalone script `supabase/scripts/bulk-import-to-sql.mjs` makes a SQL file from the spreadsheet for the Supabase SQL Editor.

**Files added / changed / removed:**
- `supabase/migrations/20261102000001_bulk_import.sql` — new (run on Staging; Prod at go-live after `20261027000004`).
- `supabase/scripts/bulk-import-to-sql.mjs`, `Help/16-bulk-import.md` — new.
- `web/src/app/(portal)/settings/` (`page.tsx`, `settings.module.css`, `import/page.tsx`, `import/ImportForm.tsx`, `import/actions.ts`, `import/import.module.css`), `web/src/lib/import/rows.ts` — new.
- `web/src/app/(portal)/staff/` (`page.tsx`, `actions.ts`, `staff.module.css`) — moved to `web/src/app/(portal)/settings/staff/`; `web/src/app/(portal)/staff/page.tsx` is now a redirect.
- `web/src/components/AppShell.tsx`, `AppShell.module.css`, `icons.tsx`; `web/src/app/(portal)/batches/` (`BatchForm.tsx`, `actions.ts`, `page.tsx`, `[id]/page.tsx`); `web/src/app/(portal)/students/StudentForm.tsx`; `web/src/app/(portal)/teachers/` (`TeacherForm.tsx`, `actions.ts`); `web/src/lib/google/drive.ts` (no trailing space in a folder name when there is no last name) — changed.
- `Help/README.md`, `Help/02-database-supabase.md`, `Help/03-core-admin-screens.md`, `Help/13-staging-and-production.md` — updated.

**How to check it works:** guide 16, section 8.

### 2026-10-27 — Teacher login
**What changed:**
- Admins can give a teacher a login from the teacher's page (**Teacher login** › **Send login invite**), like student logins. A teacher sees the portal with a short menu (Dashboard, My batches, My students) and only their own open batches and the students in them: lesson plan, homework, hand-ins and marking. They can't edit students or batches, delete homework, or see parents' details, enquiries, other teachers, logins, hand-in links or Drive folders (guide 15).
- The database enforces it: new teacher rules next to the staff rules, and date of birth and the hand-in code can no longer be read directly by anyone signed in (staff read them through `student_private`).
- One login can't be both a teacher and a student/family login.

**Files added / changed / removed:**
- `supabase/migrations/20261027000004_teacher_login.sql` — new (run on Staging; Prod at go-live).
- `web/src/app/(portal)/teachers/TeacherLogin.tsx`, `Help/15-teacher-login.md` — new.
- `web/src/lib/auth.ts`, `web/src/lib/supabase/admin.ts`, `web/src/lib/homework/corrections.ts`, `web/src/lib/students/driveFolder.ts`, `web/src/components/AppShell.tsx`, `web/src/app/(portal)/layout.tsx`, `page.tsx`, `_dashboard/` (`data.ts`, `homework.ts`, `HomeworkPanel.tsx`), `batches/` (`page.tsx`, `[id]/page.tsx`, `new/page.tsx`, `actions.ts`, `HomeworkSection.tsx`), `students/` (`page.tsx`, `[id]/page.tsx`, `new/page.tsx`, `actions.ts`), `teachers/` (`page.tsx`, `[id]/page.tsx`, `new/page.tsx`, `actions.ts`), `enquiries/` (`page.tsx`, `[id]/page.tsx`, `new/page.tsx`, `actions.ts`) — changed.
- `Help/README.md` — guide 15 added.

**How to check it works:** guide 15, section 5.

### 2026-10-27 — Dashboard Homework section
**What changed:**
- The dashboard has a new **Homework** section: five numbers (to mark, overdue, handed in this week, marked this week, marked but not sent), a **Needs marking** list (oldest first, with **🖊️ Mark** links), **Students falling behind** (2+ overdue, with a **WhatsApp nudge** button) and a **Hand-in rate by batch** chart (on time, last 4 weeks). The **Homework handed in** tile jumps to it.
- No database change.

**Files added / changed / removed:**
- `web/src/app/(portal)/_dashboard/homework.ts`, `HomeworkPanel.tsx`, `NudgeButton.tsx` — new.
- `web/src/app/(portal)/page.tsx`, `web/src/app/(portal)/dashboard.module.css` — changed.
- `Help/03-core-admin-screens.md` — section 8.1 added; `Help/09-homework-marking.md` — section 2.3 added.

**How to check it works:**
- On Staging, open the dashboard and scroll to **Homework**. Hand in a file as a test student: **To mark** and **Handed in this week** go up by one and the hand-in appears in **Needs marking**. **🖊️ Mark** opens it; **Save & close** moves it to **Marked, not sent**.
- Give a test student two homeworks with a due date in the past and don't hand them in: they appear under **Students falling behind**; **WhatsApp nudge** opens WhatsApp with the reminder.

### 2026-10-27 — Family login, batch places and fixes
**What changed:**
- **Marking in the browser:** a **🖊️ Mark** link next to each hand-in opens it in a new tab to draw, type and tick on, then **Save & send** makes it the student's corrected sheet (guide 09, section 2.2). New script `20261027000003_homework_marking.sql`; new packages `pdfjs-dist` (run `npm install` in `web`).
- **Family login:** one email and password opens several children; the parent switches child from the top bar. Give access with the same email to link brothers and sisters (guide 12, section 7.1).
- **Batch places:** a student can't be added to a full batch, and a batch's places can't go below its current students. Full batches show "full" in the student form.
- **Student form:** the Teacher dropdown is removed; the teacher comes from the batch.
- **Corrected sheet:** Save and Excuse are disabled while saving (a double click saved it twice); a new upload replaces the earlier one.
- **Invite and reset links** use the address of the site in use, so Staging no longer sends localhost links.

**Files added / changed / removed:**
- `supabase/migrations/20261027000001_batch_capacity.sql`, `20261027000002_family_login.sql` — new (run on Staging; Prod at go-live).
- `web/src/lib/siteUrl.ts`, `web/src/app/(portal)/batches/MarkButtons.tsx`, `web/src/app/(student)/StudentSwitcher.tsx`, `web/src/app/(student)/actions.ts` — new.
- `web/src/app/(portal)/students/` `actions.ts`, `StudentForm.tsx`, `PortalAccess.tsx`; `web/src/app/(portal)/batches/` `actions.ts`, `HomeworkSection.tsx`; `web/src/app/login/actions.ts`; `web/src/app/(student)/layout.tsx`, `student.module.css`; `web/src/components/ui.module.css` — changed.
- `Help/12-student-login.md` — section 7.1 added.
- Marking: `web/src/app/(portal)/batches/[id]/mark/` (`page.tsx`, `Marker.tsx`, `marks.ts`, `actions.ts`, `marker.module.css`), `web/src/app/(portal)/files/[id]/route.ts`, `web/src/lib/homework/corrections.ts`, `supabase/migrations/20261027000003_homework_marking.sql` — new; `web/package.json`, `web/src/lib/google/drive.ts`, `batches/actions.ts`, `batches/HomeworkSection.tsx` — changed; `Help/09-homework-marking.md` — section 2.2 added.

### 2026-10-25 — Batch page updates and past homework
**What changed:**
- In progress lessons shown in green; mark and corrected sheet saved together; **Upload Homework** section with the latest active homework open; green **📘 Homework** button; section header bars; class times **Save** inside its box.
- **Give past homework (N)** next to a student who joined after homework was set.

**Files added / changed / removed:**
- `web/src/app/(portal)/batches/GivePastHomework.tsx` — new.
- `web/src/app/(portal)/batches/` `actions.ts`, `HomeworkSection.tsx`, `BatchForm.tsx`, `LessonPlanner.tsx`, `[id]/page.tsx`; `web/src/components/ui.module.css`, `StatusBadge.tsx` — changed.
- `Help/14-lesson-planner.md` — sections 3.1, 9 and 10 added.

### 2026-10-24 — Lesson planner
**What changed:**
- New **Lesson library** (admin): import a "Term Lesson Plan - Year N" spreadsheet and upload the worksheets (Year 5 Maths: 95 lessons, 285 homework codes).
- Batch page **Lesson plan** for library classes: Term and Module dropdowns, Start / Mark completed / Undo; Mark completed sends the ticked Hw-1/2/3 worksheets.
- Staff can upload a **corrected sheet** per student; students see it on My homework.

**Files added / changed / removed:**
- `supabase/migrations/20261024000001_lesson_planner.sql` — new (Staging first).
- `web/src/lib/lessons/` — new `xlsx.ts`, `plan.ts`.
- `web/src/app/(portal)/lesson-library/` — new page, actions, upload box.
- `web/src/app/(portal)/batches/` — new `LessonPlanner.tsx`, `PlannerPicker.tsx`, `CompleteLesson.tsx`; changed `actions.ts`, `HomeworkSection.tsx`, `[id]/page.tsx`.
- `web/src/app/(student)/me/homework/page.tsx`, `web/src/components/AppShell.tsx`, `web/src/lib/form.ts` — changed.
- `Help/14-lesson-planner.md` — new guide.

### 2026-10-23 — New students only get future homework
**What changed:**
- A student who joins a batch no longer sees homework set before they joined. Staff can give an older homework with **Give homework** on the batch page.

**Files added / changed / removed:**
- `supabase/migrations/20261023000001_homework_for_new_students.sql` — new (run on Staging first).
- `web/src/app/(portal)/batches/actions.ts` — `giveHomework`.
- `web/src/app/(portal)/batches/HomeworkSection.tsx` — table lists students given the homework; **Not given to** list.
- `Help/09-homework-marking.md` — section 2.1.

### 2026-10-23 — Staging and Production
**What changed:**
- Two environments: Staging (branch `staging`, original Supabase project, test data) and Production (branch `main`, new empty Supabase project).
- All development now goes to `staging`; Production changes only when `staging` is merged into `main`.

**Files added / changed / removed:**
- `Help/13-staging-and-production.md` — new guide.
- `Help/README.md` — rows for guides 10, 12 and 13.
- `Help/01-project-guide.md` — section 10.3 points to guide 13.

### 2026-10-11 — Help folder organised
**What changed:**
- `docs/` renamed to `Help/`; every guide renamed `NN-topic.md` in reading order; links between guides updated.
- Added `README.md` (index), `08-homework-handin-link.md` and `09-homework-marking.md`.
- `02-database-supabase.md` now covers the two later database scripts.
- Current stage and roadmap brought up to date.

**Files added / changed / removed:**
- `Help/HELP.md` → `Help/01-project-guide.md`; `SUPABASE.md` → `02-database-supabase.md`; `help_1.md` → `03-core-admin-screens.md`; `help_enquiry.md` → `04-enquiries.md`; G-Drive guides → `05`–`07`.

### 2026-10-05 — Password reset section
**What changed:**
- Added section 8.6: how password reset works, its Supabase settings, files, code and testing.

**Files added / changed / removed:**
- `docs/HELP.md` — added section 8.6.

### 2026-10-04 — Steps to connect the app to Supabase (Piece 5)
**What changed:**
- Section 5.5 now has the full steps to connect the app to Supabase: install libraries, copy the URL and key, create `web/.env.local`, add `src/lib/supabase/server.ts`, restart, check with a temporary `/check` page, commit.
- Added a troubleshooting row for Supabase connection errors.

**Notes / follow-ups:**
- An empty subjects list at `/check` is expected until real sign-in (Piece 6), because of row-level security.

### 2026-10-04 — Help guide added to the project folder
**What changed:**
- Put this guide in the repository at `docs/HELP.md` (the folder was empty; the guide was only in the Claude project's files).
- Added section 15.1: how to add help information by asking Claude.
- Added a troubleshooting row for the `supabase/` folder not being tracked by Git.

**Files added / changed / removed:**
- `docs/HELP.md` — added: this guide.

**Notes / follow-ups:**
- `supabase/` (migrations and `seed.sql`) is not committed yet. Commit it together with `docs/HELP.md`.
- Decision 7 says "No Tailwind", but `web/package.json` still lists `tailwindcss` and `@tailwindcss/postcss` (left from `create-next-app`). Decide whether to remove them or update decision 7.

### 2026-10-04 — Login page design
**What changed:**
- Designed a modern, mobile-friendly login page, inspired by the existing PencilMaths admin sidebar style (indigo, slate, rounded corners).
- The home page now redirects to `/login`.
- Added design tokens (colours) for the whole app.
- Fixed: email no longer clears after a failed sign-in attempt.

**Files added / changed / removed:**
- `web/src/app/globals.css` — replaced: design tokens and base styles.
- `web/src/app/layout.tsx` — replaced: Geist font, titles (`… · Pencil Maths Admin`), `en-GB`, mobile viewport, no search indexing.
- `web/src/app/page.tsx` — replaced: redirects to `/login`.
- `web/src/app/page.module.css` — removed (welcome page styles no longer used).
- `web/src/components/icons.tsx` — added: shared inline icons.
- `web/src/app/login/page.tsx` — added: layout and brand panel.
- `web/src/app/login/LoginForm.tsx` — added: sign-in / reset form.
- `web/src/app/login/actions.ts` — added: server-side validation (Supabase connection in Piece 5).
- `web/src/app/login/login.module.css` — added: login styles.

**How to check it works:** see [section 8.5](#85-how-to-test-it).

**Notes / follow-ups:** sign-in is not connected yet (Piece 5).

### 2026-10-03 — Project set up
**What changed:**
- Installed Node.js, Git and VS Code.
- Created Supabase project `PencilMaths-Admin`; ran the 4 schema migrations and `seed.sql` (20 tables, 4 views, 4 subjects, 54 curriculum topics; no test data).
- Created `PencilMaths-Admin` folder with `git init`, `docs/`, `supabase/migrations/`.
- Copied the database scripts from the reference project into `supabase/`.
- Created the Next.js 15 app in `web/` with `npx create-next-app@15 web`.
- Ran the app at http://localhost:3000; made the first edit and first commit.

**Notes / follow-ups:** curriculum topics to be reviewed by the teaching lead.

### 2026-09-29 — Architecture review of the phase 1 reference project
**What changed:**
- Reviewed `pencil-maths-portal-phase1/pencil-portal` and documented its architecture (Next.js 15 + Supabase, row-level security, data model, module status).
- Identified the admin module's needs: staff management UI, role enforcement, reference data screens, audit log.

**Notes / follow-ups:** full architecture notes are in the project's `architecture-phase1.md`.
