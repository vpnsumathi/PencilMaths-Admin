# PencilMaths-Admin — Help: Staging and Production

> Two copies of the app: **Staging** for building and testing, **Production** for real families.
> All new work goes to Staging first. Production only changes when you decide to go live.

| | |
|---|---|
| **Last updated** | 23 October 2026 |
| **Set up on** | 23 October 2026 |
| **Rule** | Develop on `staging`. Merge into `main` only when you decide to go live |
| **Plan it came from** | `plans/staging-and-production.md` in the Claude project |

---

## Contents

1. [The two environments](#1-the-two-environments)
2. [Your computer: stay on staging](#2-your-computer-stay-on-staging)
3. [Every change](#3-every-change)
4. [Database scripts](#4-database-scripts)
5. [Going live (Staging to Production)](#5-going-live-staging-to-production)
6. [Settings (Vercel environment variables)](#6-settings-vercel-environment-variables)
7. [Admin logins and passwords](#7-admin-logins-and-passwords)
8. [Troubleshooting](#8-troubleshooting)
9. [Good to know](#9-good-to-know)

---

## 1. The two environments

| | Staging | Production |
|---|---|---|
| Purpose | Build and test. Test data only | Real families, students and staff |
| Git branch | `staging` | `main` |
| Web address | `https://staging-pencilmaths.vercel.app` | `https://pencil-maths-admin.vercel.app` |
| Vercel | Same project, **Preview** deployments of branch `staging` | Same project, **Production** deployments |
| Supabase | The original project (has dummy data) | New project, started empty (schema + subjects only) |
| Google Drive folder | `PencilMaths` for now (see 9) | `PencilMaths` |
| `web/.env.local` on your computer | ✅ points here | ❌ never |

```
your computer ──git push──► staging branch ──► staging-pencilmaths.vercel.app ──► Staging Supabase
                                 │
                       (only when you decide)
                          git merge into main
                                 ▼
                            main branch ──► pencil-maths-admin.vercel.app ──► Production Supabase
```

---

## 2. Your computer: stay on staging

Once, in `PencilMaths-Admin`:

```powershell
git checkout staging
git pull
git branch          # the * must be next to staging
```

Leave it on `staging`. VS Code shows the branch name in the bottom-left corner.

Keep `web/.env.local` pointing at the **Staging** Supabase project, so local testing never touches real data.

---

## 3. Every change

1. Make the change (or Claude writes it into the folder).
2. Test locally (`npm run dev`).
3. Save it to Staging:
   ```powershell
   git status
   git add -A
   git commit -m "What changed"
   git push
   ```
4. Vercel builds the staging site by itself. Check **Vercel › Deployments**: a new **Preview** row for `staging` turns **Ready**.
5. Test on `https://staging-pencilmaths.vercel.app`.

Production does not change.

---

## 4. Database scripts

A new file in `supabase/migrations/` changes the database, so it has to be run on each Supabase project separately.

| When | Run it on |
|---|---|
| While building | **Staging** Supabase only (SQL Editor › paste › Run) |
| When going live | **Production** Supabase, just **before** merging into `main` |

- Keep a note of which scripts Production has had. A new Production database gets the `Prod Sql` scripts first, which hold everything up to `20261111000003_handin_server_only.sql`.
- ⚠️ **Never** run `dummy_data.sql`, `clear_dummy_data.sql` or `clear_all_people_data.sql` on Production.
- Always check the project name at the top left of Supabase before pressing Run.

**Setting up a new Production database:** don't run the migration files one by one. Run the 4 files in the `Prod Sql` folder instead, in order (its `README.md` has the steps): `01_schema.sql` (everything the app needs, all-or-nothing), `02_seed.sql` (subjects and topics), `03_first_admin.sql` (your admin login) and `04_check.sql` (a read-only check; every row must say yes). They give exactly the same database as the 29 migration files up to `20261111000003`, without the Staging-only steps such as the GCSE delete. The AI question bank (`supabase/migrations/AI`) is not included.

**After that:** run only migration files dated **after** `20261111000003` on Production, one at a time, just before merging into `main`. So far that is `20261113000001_attendance_report.sql` (the Attendance page, guide 21 section 10), then `20261113000002_classroom_setup.sql` (the Create Google Classroom button, guide 21 section 11; Production's Google account also needs that section's setup steps 1 to 4), then `20261114000001_meet_rooms.sql` (Class Schedule and Meet rooms, guide 21 section 12; Production's Google account also needs that section's setup steps 1 to 3), then `20261115000001_extra_classes.sql` (extra classes, guide 24; it uses the same Google permissions as the Meet rooms, so nothing more to set up on Google), then `20261117000001_class_notes_for_students.sql` (class notes for chosen students, guide 22 section 9), then `20261118000001_meet_linking.sql` (teachers linking people in their Meet call, and phone and signed-out callers, guide 21 section 14; nothing to set up on Google), then `20261119000001_lesson_tracker.sql` (the Lesson Tracker, guide 14 section 12; then import each year's lesson plan again with its Class No. column), then `20261119000002_meet_check_in.sql` (the check-in from Google Meet for students and teachers, guide 21 section 15; it uses the same Google permissions as the Meet rooms, so nothing more to set up on Google; add **`CRON_SECRET`** to Vercel's Production environment variables for the nightly check), then `20261120000001_homework_tracker.sql` (the Homework Tracker, guide 26), then `20261121000001_dashboard_summary.sql` (the new Dashboard, guide 28; until it has run the Dashboard shows only a "Not set up yet" note, so run it just before the merge), then `20261122000001_messages.sql` (Messages between the office and students, guide 29; until it has run the Messages pages say the database is not ready), then `20261123000001_student_home.sql` (the student home page, guide 12 section 3.2; until it has run the home page shows less).

---

## 5. Going live (Staging to Production)

When everything works on Staging:

0. Check the **Automation tests** on GitHub › **Actions** have a **green tick** for your last push to `staging` (guide 20). Don't go live on a red cross.
1. Run any new database scripts on **Production** (section 4).
2. Merge and push:
   ```powershell
   git checkout main
   git pull
   git merge staging
   git push
   git checkout staging
   ```
3. Vercel builds Production. Check **Deployments**: the new **Production** row turns **Ready**.
4. Sign in on `https://pencil-maths-admin.vercel.app` and check the new feature.
5. Back on `staging` (the last command did that), carry on working.

**Undo a bad release:** Vercel › Deployments › the previous Production deployment › ⋯ › **Promote to Production** (or **Instant Rollback**). This switches the site back at once. A database script is not undone by this.

---

## 6. Settings (Vercel environment variables)

Vercel › project › **Settings › Environment Variables**. Each variable has one value for **Production** and one for **Preview, branch `staging`**.

| Variable | Production | Preview (`staging`) |
|---|---|---|
| `NEXT_PUBLIC_SUPABASE_URL` | Prod project URL | Staging project URL |
| `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` | Prod publishable key | Staging publishable key |
| `SUPABASE_SECRET_KEY` (Sensitive) | Prod secret key | Staging secret key |
| `NEXT_PUBLIC_SITE_URL` | `https://pencil-maths-admin.vercel.app` | `https://staging-pencilmaths.vercel.app` |
| `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET`, `GOOGLE_REFRESH_TOKEN` | same | same |

**Where the Supabase values are:** in each Supabase project:
- **URL:** Project Settings › Data API (or the **Connect** button). It must be exactly `https://<ref>.supabase.co`, with **nothing after `.co`** (no `/rest/v1/`, no `/`).
- **Publishable and secret keys:** Project Settings › API Keys (older style: `anon` and `service_role`).

**Rules:**
- The three Supabase values must all come from the **same** project.
- Never put `NEXT_PUBLIC_` in front of the secret key.
- After changing any variable: **Deployments › ⋯ › Redeploy** (untick build cache). `NEXT_PUBLIC_` values are baked in when the site is built, so saving alone changes nothing.

**Supabase sign-in links** (each project › Authentication › URL Configuration):

| | Site URL | Redirect URLs |
|---|---|---|
| Production | `https://pencil-maths-admin.vercel.app` | `https://pencil-maths-admin.vercel.app/**` |
| Staging | `https://staging-pencilmaths.vercel.app` | `https://staging-pencilmaths.vercel.app/**`, `http://localhost:3000/**` |

---

## 7. Admin logins and passwords

Each Supabase project has its **own** logins. Your Staging login does not work on Production, and the other way round.

**Add an admin to Production**
1. Prod Supabase › Authentication › Users › **Add user › Create new user**, tick **Auto confirm**.
2. SQL Editor:
   ```sql
   insert into staff (id, full_name, email, role, active)
   select id, 'Full Name', email, 'admin', true from auth.users where email = 'name@example.com';
   ```
3. Check: `select s.full_name, s.email, s.role, s.active, u.email_confirmed_at from staff s join auth.users u on u.id = s.id;`

**Reset a password**
- Easiest: **Forgot password** on the sign-in page (needs the project's email set up).
- Or Supabase › Authentication › Users › ⋯ › **Send password recovery**.
- Or set it directly with SQL (no email). It sets the password and checks it in one go; the result must show `password_ok = true`:
  ```sql
  with p as (select 'NewPassword'::text as pw)
  update auth.users
  set encrypted_password = extensions.crypt((select pw from p), extensions.gen_salt('bf')),
      email_confirmed_at = coalesce(email_confirmed_at, now())
  where lower(trim(email)) = lower(trim('name@example.com'))
  returning email, encrypted_password = extensions.crypt((select pw from p), encrypted_password) as password_ok;
  ```
  Avoid a `'` in the password. Delete the query from SQL history afterwards.

---

## 8. Troubleshooting

| Problem | Cause and fix |
|---|---|
| "Email or password is incorrect" but the password is right | The app shows this for **any** sign-in error from Supabase. Check Supabase › **Logs › Auth / Edge** for the real error. Usually the URL or a key is wrong in Vercel |
| Supabase log shows `POST 404 /rest/v1/auth/v1/token` | `NEXT_PUBLIC_SUPABASE_URL` ends in `/rest/v1/`. Set it to `https://<ref>.supabase.co` only, then redeploy (this happened on 23 Oct 2026) |
| Nothing at all in the Prod Supabase logs when signing in | The site is still using the Staging project: Production variables wrong or not redeployed |
| "Invalid API key" | A key from the other project. All three Supabase values must match one project |
| Changed a variable, nothing different | Redeploy (section 6) |
| No new staging build after a push | Check you pushed `staging` (`git branch`, `git push`). Vercel › Deployments, filter by branch `staging` |
| Production shows the change before you merged | Something was pushed to `main`. Check `git branch` before committing |
| Invite or reset email opens the wrong site | `NEXT_PUBLIC_SITE_URL` and Supabase URL Configuration (section 6) |
| Free Supabase project paused | Free projects pause after a week unused. Restore it in Supabase, or upgrade Production to Pro |

---

## 9. Good to know

- **Google Drive is shared for now.** Both sites use the same Drive folder `PencilMaths`, so test students on Staging also get Drive folders there. Planned change: a `DRIVE_ROOT_FOLDER` setting (`PencilMaths` on Production, `PencilMaths Staging` on Staging) in `web/src/lib/google/drive.ts`. Until then, delete test students' Drive folders by hand, or avoid creating students on Staging.
- **Cost:** branch domains and branch-only Preview settings work on Vercel's free Hobby plan. Supabase's free plan allows 2 active projects.
- **Backups:** Supabase Pro has daily backups. On the free plan, export Production now and then.
- **Optional safety net:** GitHub › repo **Settings › Branches** › add a rule for `main` that requires a pull request, so nothing reaches Production by accident.
