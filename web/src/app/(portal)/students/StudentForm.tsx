import Link from 'next/link';
import { Field } from '@/components/Field';
import ui from '@/components/ui.module.css';
import { STUDENT_STATUSES, yearLabel, YEARS } from '@/lib/options';
import { createClient } from '@/lib/supabase/server';
import { saveStudent } from './actions';
import { DuplicateWarning } from './DuplicateWarning';
import { YearBatchFilter } from './YearBatchFilter';
import { times12 } from '@/lib/format';
import { ukDate } from '@/lib/ukTime';

export type Student = {
  id: string;
  first_name: string;
  last_name: string;
  year_group: number;
  school: string | null;
  date_of_birth: string | null;
  status: string;
  start_date: string;
};
export type Guardian = { full_name: string; relationship: string | null; phone: string | null; email: string | null };
export type Enrolment = { id: string; subject_id: string; teacher_id: string | null; batch_id: string | null };

type Options = Awaited<ReturnType<typeof loadStudentFormOptions>>;

// The choices the form needs: subjects and open batches.
export async function loadStudentFormOptions() {
  const supabase = await createClient();
  const [{ data: subjects }, { data: batches }] = await Promise.all([
    supabase.from('subjects').select('id, name, active').order('sort'),
    supabase
      .from('batch_list')
      .select('id, code, name, subject_id, year_group, schedule, member_count, capacity')
      .is('closed_on', null)
      .order('code'),
  ]);
  return { subjects: subjects ?? [], batches: batches ?? [] };
}

type Props = {
  student?: Student;
  guardian?: Guardian | null;
  enrolments?: Enrolment[];
  folder?: { url: string | null; provider: string } | null;
  options: Options;
};

// Used by "Add student" (no student) and the student page.
export function StudentForm({ student, guardian, enrolments = [], folder, options }: Props) {
  const bySubject = new Map(enrolments.map((e) => [e.subject_id, e]));
  // Active subjects, plus any switched-off subject this student still takes.
  const subjects = options.subjects.filter((s) => s.active || bySubject.has(s.id));

  return (
    <form action={saveStudent} className={ui.form}>
      {student && <input type="hidden" name="id" value={student.id} />}

      <section className={ui.card}>
        <h2>Student</h2>
        <div className={ui.fieldGrid}>
          <Field label="First name">
            <input name="first_name" required defaultValue={student?.first_name} className={ui.input} />
          </Field>
          <Field label="Last name (optional)">
            <input name="last_name" defaultValue={student?.last_name} className={ui.input} />
          </Field>
          <Field label="Year group">
            <select name="year_group" required defaultValue={student?.year_group ?? ''} className={ui.select}>
              <option value="" disabled>Choose…</option>
              {YEARS.map((y) => <option key={y} value={y}>{yearLabel(y)}</option>)}
            </select>
          </Field>
          <Field label="School">
            <input name="school" defaultValue={student?.school ?? ''} className={ui.input} />
          </Field>
          <Field label="Date of birth">
            <input name="date_of_birth" type="date" defaultValue={student?.date_of_birth ?? ''} className={ui.input} />
          </Field>
          <Field label="Status">
            <select name="status" defaultValue={student?.status ?? 'active'} className={ui.select}>
              {Object.entries(STUDENT_STATUSES).map(([value, label]) => <option key={value} value={value}>{label}</option>)}
            </select>
          </Field>
          <Field label="Start date">
            <input name="start_date" type="date" defaultValue={student?.start_date ?? ukDate()} className={ui.input} />
          </Field>
          {/* New students only: warns when the name and year group match a student already in the app. */}
          {!student && <DuplicateWarning />}
        </div>
      </section>

      <section className={ui.card}>
        <h2>Main parent or guardian</h2>
        <div className={ui.fieldGrid}>
          <Field label="Full name">
            <input name="guardian_name" defaultValue={guardian?.full_name ?? ''} className={ui.input} />
          </Field>
          <Field label="Relationship">
            <input name="guardian_relationship" placeholder="e.g. Mother" defaultValue={guardian?.relationship ?? ''} className={ui.input} />
          </Field>
          <Field label="Phone">
            <input name="guardian_phone" type="tel" defaultValue={guardian?.phone ?? ''} className={ui.input} />
          </Field>
          <Field label="Email">
            <input name="guardian_email" type="email" defaultValue={guardian?.email ?? ''} className={ui.input} />
          </Field>
        </div>
      </section>

      <section className={ui.card}>
        <h2>Subjects</h2>
        <p className={ui.hint}>
          Tick each subject the student takes. The teacher comes from the batch. Unticking a subject ends it.
          Batches are listed for the year group chosen above.
        </p>
        <YearBatchFilter />
        {subjects.map((s) => {
          const e = bySubject.get(s.id);
          return (
            <div key={s.id} className={ui.subjectRow}>
              <label className={ui.check}>
                <input type="checkbox" name="enrol" value={s.id} defaultChecked={!!e} /> {s.name}
              </label>
              {e && <input type="hidden" name={`enrolment_id_${s.id}`} value={e.id} />}
              <select name={`batch_${s.id}`} defaultValue={e?.batch_id ?? ''} className={ui.select} aria-label={`${s.name} batch`}>
                <option value="">No batch yet</option>
                {options.batches.filter((b) => b.subject_id === s.id).map((b) => (
                  <option key={b.id} value={b.id} data-year={b.year_group}>
                    {b.code}{b.name ? ` ${b.name}` : ''} · {yearLabel(b.year_group)} · {times12(b.schedule) ?? 'no times'} ({b.member_count}/{b.capacity}{b.member_count >= b.capacity && b.id !== e?.batch_id ? ' · full' : ''})
                  </option>
                ))}
              </select>
              {/* The teacher comes from the batch. A teacher set earlier without a batch is kept. */}
              {e?.teacher_id && <input type="hidden" name={`teacher_${s.id}`} value={e.teacher_id} />}
            </div>
          );
        })}
      </section>

      <section className={ui.card}>
        <h2>Student folder</h2>
        {folder?.provider === 'google_drive' ? (
          // Created by the app. No input here, so saving the form never changes it.
          <p>
            <a href={folder.url ?? '#'} target="_blank" rel="noreferrer" className={ui.link}>Open the Google Drive folder →</a>
            <br /><span className={ui.muted}>Created by the app. Homework uploads go in its Homework folder.</span>
          </p>
        ) : (
          <Field label="Link to the student's folder (e.g. Google Drive)">
            <input name="folder_url" type="url" placeholder="https://…" defaultValue={folder?.url ?? ''} className={ui.input} />
          </Field>
        )}
      </section>

      <div className={ui.formActions}>
        <button className={ui.primaryButton}>{student ? 'Save changes' : 'Add student'}</button>
        <Link href="/students" className={ui.button}>Cancel</Link>
      </div>
    </form>
  );
}
