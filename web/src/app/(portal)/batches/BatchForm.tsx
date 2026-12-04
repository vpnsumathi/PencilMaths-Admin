import Link from 'next/link';
import { Field } from '@/components/Field';
import ui from '@/components/ui.module.css';
import { inputTime } from '@/lib/format';
import { WEEKDAYS, yearLabel, YEARS } from '@/lib/options';
import { createBatch, updateBatch } from './actions';
import { ukDate } from '@/lib/ukTime';

export type Batch = {
  id: string;
  subject_id: string;
  year_group: number;
  teacher_id: string;
  capacity: number;
  started_on: string;
  name: string | null;
  slots: { weekday: number; start_time: string }[];
};
type Subject = { id: string; name: string };
type Teacher = { id: string; first_name: string; last_name: string; subject_id: string | null };

// Used by "New batch" (no batch) and the batch page. Subject and year group are fixed once created,
// because the lesson plan and enrolments depend on them.
// embedded: inside the batch page's Batch settings section, so the two parts are plain groups, not cards.
// trackerButton: on New batch for admins, a second button that creates the batch and opens Set Lesson Tracker.
export function BatchForm({ batch, subjects, teachers, embedded = false, trackerButton = false }: {
  batch?: Batch; subjects: Subject[]; teachers: Teacher[]; embedded?: boolean; trackerButton?: boolean;
}) {
  const Heading = embedded ? 'h3' : 'h2';
  const box = embedded ? ui.group : ui.card;
  // Show the existing times plus blank rows, so there are always at least 3 rows and 1 spare.
  const rows = [...(batch?.slots ?? [])];
  while (rows.length < 3 || rows.length === batch?.slots.length) rows.push({ weekday: 0, start_time: '' });

  return (
    <form action={batch ? updateBatch : createBatch} className={ui.form}>
      {batch && <input type="hidden" name="id" value={batch.id} />}
      <input type="hidden" name="slot_count" value={rows.length} />

      <section className={box}>
        <Heading>{embedded ? 'Details' : 'Batch'}</Heading>
        <div className={ui.fieldGrid}>
          {!batch && (
            <>
              <Field label="Subject">
                <select name="subject_id" required defaultValue="" className={ui.select}>
                  <option value="" disabled>Choose…</option>
                  {subjects.map((s) => <option key={s.id} value={s.id}>{s.name}</option>)}
                </select>
              </Field>
              <Field label="Year group">
                <select name="year_group" required defaultValue="" className={ui.select}>
                  <option value="" disabled>Choose…</option>
                  {YEARS.map((y) => <option key={y} value={y}>{yearLabel(y)}</option>)}
                </select>
              </Field>
            </>
          )}
          <Field label="Name (optional)">
            <input name="name" defaultValue={batch?.name ?? ''} placeholder="e.g. Batch 1" maxLength={40} className={ui.input} />
          </Field>
          <Field label="Teacher">
            <select name="teacher_id" required defaultValue={batch?.teacher_id ?? ''} className={ui.select}>
              <option value="" disabled>Choose…</option>
              {teachers.map((t) => (
                <option key={t.id} value={t.id}>
                  {t.first_name} {t.last_name}{t.subject_id ? ` · ${subjects.find((s) => s.id === t.subject_id)?.name ?? t.subject_id}` : ''}
                </option>
              ))}
            </select>
          </Field>
          <Field label="Places (capacity)">
            <input name="capacity" type="number" min={1} max={12} required defaultValue={batch?.capacity ?? 3} className={ui.input} />
          </Field>
          <Field label="Started on">
            <input name="started_on" type="date" defaultValue={batch?.started_on ?? ukDate()} className={ui.input} />
          </Field>
        </div>
      </section>

      <section className={box}>
        <Heading>Weekly class times (UK time)</Heading>
        <p className={ui.hint}>Leave a row blank to skip it.</p>
        {rows.map((slot, i) => (
          <div key={i} className={ui.slotRow}>
            <select name={`slot_day_${i}`} defaultValue={slot.weekday || ''} className={ui.select} aria-label={`Class ${i + 1} day`}>
              <option value="">Day…</option>
              {Object.entries(WEEKDAYS).map(([value, label]) => <option key={value} value={value}>{label}</option>)}
            </select>
            <input name={`slot_time_${i}`} type="time" defaultValue={inputTime(slot.start_time)} className={ui.input} aria-label={`Class ${i + 1} time`} />
          </div>
        ))}
        {/* Saves the whole form (batch details and class times). */}
        <div className={ui.formActions} style={{ marginTop: 12, paddingTop: 12, borderTop: '1px solid var(--border)' }}>
          <button className={ui.primaryButton}>{batch ? 'Save' : 'Create batch'}</button>
          {!batch && trackerButton && (
            <button name="next" value="tracker" className={ui.button}
              title="Creates the batch, then opens Set Lesson Tracker to give every class a date">
              Create batch and set Lesson Tracker
            </button>
          )}
          {!embedded && <Link href="/batches" className={ui.button}>Cancel</Link>}
        </div>
      </section>
    </form>
  );
}
