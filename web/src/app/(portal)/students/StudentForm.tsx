import Link from 'next/link';
import { Field } from '@/components/Field';
import { Section } from '@/components/Section';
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

// One part of the form: a section that opens and closes on the student page, a plain card on Add student.
// startOpen: a section that starts open but can still be closed (Student, since 9 Dec 2026).
// On the student page each section has its own Save changes and Cancel (9 Dec 2026), so whichever section is open
// can be saved without opening another. They all send the same form: every part is saved together.
function Part({ open, startOpen = false, id, title, summary, children }: {
  open: boolean; startOpen?: boolean; id: string; title: string; summary: string; children: React.ReactNode;
}) {
  if (open) return <section className={ui.card}><h2>{title}</h2>{children}</section>;
  return (
    <Section id={id} title={title} summary={summary} defaultOpen={startOpen}>
      {children}
      <div className={ui.formActions} style={{ marginTop: 16 }}>
        <button className={ui.primaryButton}>Save changes</button>
        <Link href="/students" className={ui.button}>Cancel</Link>
      </div>
    </Section>
  );
}

// Used by "Add student" (no student) and the student page.
// On the student page each part is a section; Student starts open, the others closed (since 9 Dec 2026), each with
// its own Save changes. Add student keeps every part open, as there is nothing to see until it is filled in.
export function StudentForm({ student, guardian, enrolments = [], folder, options }: Props) {
  const bySubject = new Map(enrolments.map((e) => [e.subject_id, e]));
  // Active subjects, plus any switched-off subject this student still takes.
  const subjects = options.subjects.filter((s) => s.active || bySubject.has(s.id));
  const taking = subjects.filter((s) => bySubject.has(s.id)).map((s) => s.name);
  const folderNote = folder?.provider === 'google_drive' ? 'Google Drive folder' : folder?.url ? 'Link saved' : 'No folder yet';

  return (
    <form action={saveStudent} className={ui.form}>
      {student && <input type="hidden" name="id" value={student.id} />}

      <Part open={!student} startOpen id="details" title="Student"
        summary={student ? [yearLabel(student.year_group), student.school, STUDENT_STATUSES[student.status] ?? student.status].filter(Boolean).join(' · ') : ''}>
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
      </Part>

      <Part open={!student} id="guardian" title="Main parent or guardian"
        summary={guardian?.full_name ? [guardian.full_name, guardian.relationship, guardian.phone].filter(Boolean).join(' · ') : 'Not added yet'}>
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
      </Part>

      <Part open={!student} id="subjects" title="Subjects" summary={taking.length ? taking.join(', ') : 'None yet'}>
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
      </Part>

      <Part open={!student} id="folder" title="Student folder" summary={folderNote}>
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
      </Part>

      {/* Add student: one button under all the parts. The student page has them inside each section instead. */}
      {!student && (
        <div className={ui.formActions}>
          <button className={ui.primaryButton}>Add student</button>
          <Link href="/students" className={ui.button}>Cancel</Link>
        </div>
      )}
    </form>
  );
}
