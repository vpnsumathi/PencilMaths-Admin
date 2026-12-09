import { ConfirmButton } from '@/components/ConfirmButton';
import { Section } from '@/components/Section';
import { Field } from '@/components/Field';
import { StatusBadge } from '@/components/StatusBadge';
import ui from '@/components/ui.module.css';
import { formatDate } from '@/lib/format';
import { MAX_MARK } from '@/lib/options';
import { fetchAll } from '@/lib/supabase/fetchAll';
import { createClient } from '@/lib/supabase/server';
import { CorrectionPicker } from './CorrectionPicker';
import { MarkButtons } from './MarkButtons';
import {
  addHomeworkFile, createHomework, deleteHomework, giveHomework, markHomework, removeHomeworkFile, sendMarkedDraft,
} from './actions';
import { ukDate } from '@/lib/ukTime';

// Label and badge colour for each homework status (the database values stay pending/received/marked/excused).
const STATUS: Record<string, { tone: string; label: string }> = {
  pending: { tone: 'closed', label: 'Assigned' },
  received: { tone: 'trial', label: 'Submitted' },
  marked: { tone: 'active', label: 'Corrected' },
  excused: { tone: 'paused', label: 'Excused' },
};

const SHEET_ACCEPT = '.pdf,.doc,.docx,image/*';

type Member = { id: string; first_name: string; last_name: string };
type Result = {
  student_id: string; status: string; mark: number | null; received_on: string | null;
  students: { first_name: string; last_name: string };
};

// Homework for one batch: set new homework, see who handed in, open their files, enter marks.
// For a teacher: no Delete homework, and Drive files open through the app (/files/…), because teachers
// don't have access to the Pencil Maths Google Drive.
export async function HomeworkSection({ batchId, members, teacher = false }: { batchId: string; members: Member[]; teacher?: boolean }) {
  const open = (f: { id: string; provider: string; url: string | null }) =>
    teacher && f.provider === 'google_drive' ? `/files/${f.id}` : f.url ?? undefined;
  const supabase = await createClient();
  const { data: sheets } = await supabase
    .from('homework_sheets')
    .select('id, title, set_on, due_on, max_mark, homework_results(student_id, status, mark, received_on, students(first_name, last_name))')
    .eq('batch_id', batchId)
    .order('set_on', { ascending: false })
    .order('created_at', { ascending: false });
  const sheetIds = (sheets ?? []).map((s) => s.id);
  // The three lookups below only need the homework ids, so they run at the same time. Each is read in pages
  // of 1,000 (fetchAll), because a long-running batch soon has more files than Supabase sends at once (audit R3).
  const none = { data: [], error: null, truncated: false };
  const [{ data: allFiles, error: filesError }, { data: drafts }, { data: sheetFiles }] = sheetIds.length
    ? await Promise.all([
        // What students handed in, and the teacher's corrected sheets.
        fetchAll((from, to) => supabase
          .from('file_links')
          .select('id, provider, owner_type, owner_id, student_id, url, label')
          .in('owner_type', ['homework_submission', 'homework_correction'])
          .in('owner_id', sheetIds)
          .order('created_at')
          .order('id')
          .range(from, to)),
        // Sheets marked in the browser with Save & close: saved, waiting for Send.
        fetchAll((from, to) => supabase.from('homework_markups').select('sheet_id, student_id, draft_mark')
          .in('sheet_id', sheetIds).not('draft_file_id', 'is', null)
          .order('sheet_id').order('student_id')
          .range(from, to)),
        // The homework sheets themselves (worksheet files and links).
        fetchAll((from, to) => supabase
          .from('file_links')
          .select('id, provider, owner_id, url, label')
          .eq('owner_type', 'homework_sheet')
          .in('owner_id', sheetIds)
          .order('created_at')
          .order('id')
          .range(from, to)),
      ])
    : [none, none, none];
  if (filesError) console.error('Homework files could not be read:', filesError.message);
  const files = (allFiles ?? []).filter((f) => f.owner_type === 'homework_submission');
  const corrections = (allFiles ?? []).filter((f) => f.owner_type === 'homework_correction');

  // The latest active homework (newest one someone still has to hand in or have marked) is open and
  // highlighted; the rest are folded away. With nothing active, the newest homework is the latest.
  const latestId = (sheets ?? []).find((s) =>
    (s.homework_results as unknown as Result[]).some((r) => r.status === 'pending' || r.status === 'received'),
  )?.id ?? sheets?.[0]?.id;

  // For the section header: how much homework, and how much is waiting to be marked.
  const waiting = (sheets ?? []).reduce((n, s) => n + (s.homework_results as unknown as Result[]).filter((r) => r.status === 'received').length, 0);
  const count = (sheets ?? []).length;
  const summary = count === 0 ? 'None set yet'
    : `${count} homework${waiting ? ` · ${waiting} to mark` : ' · nothing to mark'}`;

  return (
    <Section id="homework" title="Upload Homework" summary={summary}>

      <form action={createHomework} className={ui.fieldGrid} style={{ marginBottom: 16 }}>
        <input type="hidden" name="batch_id" value={batchId} />
        <Field label="Title" full>
          <input name="title" required placeholder="e.g. Fractions worksheet 2" className={ui.input} />
        </Field>
        <Field label="Set on">
          <input name="set_on" type="date" defaultValue={ukDate()} className={ui.input} />
        </Field>
        <Field label="Due on (optional)">
          <input name="due_on" type="date" className={ui.input} />
        </Field>
        <Field label="Maximum mark (optional)">
          <input name="max_mark" type="number" min={1} max={MAX_MARK} step="0.5" className={ui.input} />
        </Field>
        <Field label="Homework file (optional, PDF, Word or photo, 4 MB max)">
          <input name="sheet_file" type="file" accept={SHEET_ACCEPT} className={ui.input} />
        </Field>
        <Field label="Or a link to it (optional)">
          <input name="sheet_url" type="url" placeholder="https://…" className={ui.input} />
        </Field>
        <div className={ui.formActions} style={{ alignSelf: 'end' }}>
          <button className={ui.primaryButton}>Set homework</button>
        </div>
      </form>

      {(sheets ?? []).length === 0 && <p className={ui.empty}>No homework set yet.</p>}

      {(sheets ?? []).map((sheet) => {
        // Supabase can't tell students(...) is a single row here, so the type is set by hand.
        const results = sheet.homework_results as unknown as Result[];
        const byStudent = new Map(results.map((r) => [r.student_id, r]));
        // Students the homework was given to (a result row): everyone in the batch when it was set,
        // plus anyone given it later. Students who joined after it was set are listed under "Not given to".
        const rows = results
          .map((r) => ({ id: r.student_id, name: `${r.students.first_name} ${r.students.last_name}` }))
          .sort((a, b) => a.name.localeCompare(b.name));
        const notGiven = members.filter((m) => !byStudent.has(m.id));
        const toMark = results.filter((r) => r.status === 'received').length;

        return (
          <details key={sheet.id} id={sheet.id === latestId ? 'latest-homework' : undefined}
            className={`${ui.homework} ${sheet.id === latestId ? ui.homeworkLatest : ''}`} open={sheet.id === latestId}>
            <summary>
              <strong>{sheet.title}</strong>
              <span className={ui.muted}>
                {' '}· set {formatDate(sheet.set_on)}
                {sheet.due_on && ` · due ${formatDate(sheet.due_on)}`}
                {sheet.max_mark && ` · out of ${sheet.max_mark}`}
              </span>
              {sheet.id === latestId && <> <StatusBadge status="in_progress" label="Latest" /></>}
              {toMark > 0 && <> <StatusBadge status="trial" label={`${toMark} to mark`} /></>}
            </summary>

            <div style={{ margin: '8px 0 12px' }}>
              <strong>Homework file: </strong>
              {(sheetFiles ?? []).filter((f) => f.owner_id === sheet.id).length === 0 && <span className={ui.muted}>none yet </span>}
              {(sheetFiles ?? []).filter((f) => f.owner_id === sheet.id).map((f) => (
                <form key={f.id} action={removeHomeworkFile} style={{ display: 'inline-flex', gap: 6, alignItems: 'center', marginRight: 12 }}>
                  <input type="hidden" name="batch_id" value={batchId} />
                  <input type="hidden" name="file_id" value={f.id} />
                  <a href={open(f)} target="_blank" rel="noreferrer" className={ui.link}>{f.label}</a>
                  <ConfirmButton className={ui.button} message={`Remove "${f.label}" from this homework? An uploaded file stays in Google Drive.`}>
                    Remove
                  </ConfirmButton>
                </form>
              ))}
              <form action={addHomeworkFile} className={ui.formActions} style={{ marginTop: 6 }}>
                <input type="hidden" name="batch_id" value={batchId} />
                <input type="hidden" name="sheet_id" value={sheet.id} />
                <input name="sheet_file" type="file" accept={SHEET_ACCEPT} className={ui.input} aria-label="Homework file" />
                <input name="sheet_url" type="url" placeholder="or paste a link" className={ui.input} aria-label="Homework link" />
                <button className={ui.button}>Add file</button>
              </form>
            </div>

            <div className={ui.tableWrap}>
              <table className={ui.table}>
                <thead><tr><th>Student</th><th>Status</th><th>Files</th><th>Mark</th></tr></thead>
                <tbody>
                  {rows.map((student) => {
                    const r = byStudent.get(student.id);
                    const status = STATUS[r?.status ?? 'pending'];
                    const theirFiles = files.filter((f) => f.owner_id === sheet.id && f.student_id === student.id);
                    const corrected = corrections.filter((f) => f.owner_id === sheet.id && f.student_id === student.id);
                    const draft = (drafts ?? []).find((d) => d.sheet_id === sheet.id && d.student_id === student.id);
                    return (
                      <tr key={student.id}>
                        <td>{student.name}</td>
                        <td>
                          <StatusBadge status={status.tone} label={status.label} />
                          {r?.received_on && <span className={ui.muted}> {formatDate(r.received_on)}</span>}
                        </td>
                        <td>
                          {theirFiles.length === 0 && corrected.length === 0 ? '—' : (
                            <span className={ui.files}>
                              {theirFiles.map((f, i) => (
                                <a key={f.id} href={open(f)} target="_blank" rel="noreferrer" className={ui.link} title={f.label}>
                                  View File{theirFiles.length > 1 ? ` ${i + 1}` : ''}
                                </a>
                              ))}
                              {theirFiles.length > 0 && (
                                <a href={`/batches/${batchId}/mark?sheet=${sheet.id}&student=${student.id}`} target="_blank"
                                  rel="noreferrer" className={ui.link} title="Mark in the browser, then send it to the student">
                                  🖊️ Mark
                                </a>
                              )}
                              {corrected.map((f, i) => (
                                <a key={f.id} href={open(f)} target="_blank" rel="noreferrer" className={ui.link} title={f.label}>
                                  ✏️ Corrected{corrected.length > 1 ? ` ${i + 1}` : ''}
                                </a>
                              ))}
                            </span>
                          )}
                          {draft && (
                            <form action={sendMarkedDraft} className={ui.formActions} style={{ marginTop: 6 }}>
                              <input type="hidden" name="batch_id" value={batchId} />
                              <input type="hidden" name="sheet_id" value={sheet.id} />
                              <input type="hidden" name="student_id" value={student.id} />
                              <span className={ui.muted}>Corrected, not sent{draft.draft_mark !== null ? ` (mark ${draft.draft_mark})` : ''}</span>
                              <button className={ui.primaryButton} title="Send the marked sheet (and mark) to the student">📤 Send</button>
                            </form>
                          )}
                        </td>
                        <td>
                          {/* One Save: the mark, plus the corrected sheet if one is chosen. */}
                          <form action={markHomework} className={ui.markForm}>
                            <input type="hidden" name="batch_id" value={batchId} />
                            <input type="hidden" name="sheet_id" value={sheet.id} />
                            <input type="hidden" name="student_id" value={student.id} />
                            <input name="mark" type="number" min={0} max={sheet.max_mark ?? MAX_MARK} step="0.5"
                              defaultValue={r?.mark ?? ''} className={ui.input} style={{ width: 80 }} aria-label={`Mark for ${student.name}`} />
                            <CorrectionPicker accept={SHEET_ACCEPT} label={`Corrected sheet for ${student.name} (optional)`} />
                            <MarkButtons />
                          </form>
                        </td>
                      </tr>
                    );
                  })}
                </tbody>
              </table>
            </div>

            {notGiven.length > 0 && (
              <div style={{ marginTop: 10 }}>
                <strong>Not given to: </strong>
                <span className={ui.muted}>joined the class after this homework was set</span>
                {notGiven.map((m) => (
                  <form key={m.id} action={giveHomework} className={ui.formActions} style={{ marginTop: 6 }}>
                    <input type="hidden" name="batch_id" value={batchId} />
                    <input type="hidden" name="sheet_id" value={sheet.id} />
                    <input type="hidden" name="student_id" value={m.id} />
                    <span>{m.first_name} {m.last_name}</span>
                    <button className={ui.button}>Give homework</button>
                  </form>
                ))}
              </div>
            )}

            {!teacher && (
              <form action={deleteHomework} style={{ marginTop: 10 }}>
                <input type="hidden" name="batch_id" value={batchId} />
                <input type="hidden" name="sheet_id" value={sheet.id} />
                <ConfirmButton className={ui.dangerButton} message={`Delete "${sheet.title}" and its marks? Files stay in Google Drive.`}>
                  Delete homework
                </ConfirmButton>
              </form>
            )}
          </details>
        );
      })}
    </Section>
  );
}
