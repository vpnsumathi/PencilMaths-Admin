import { FocusMessage } from '@/components/FocusMessage';
import { formatDay } from '@/lib/format';
import {
  MAX_REPORT_NOTE, myReportsForPack, REPORT_REASONS, STUDENT_REASON_LABELS, STUDENT_STATUS_TEXT, type MyReport,
} from '@/lib/questionReports';
import { createClient } from '@/lib/supabase/server';
import styles from '../../student.module.css';
import { reportMyPackQuestion, setMyPackDone } from './actions';
import packStyles from './packs.module.css';

export const metadata = { title: 'Revision packs' };

export type MyPackRow = {
  id: string; title: string; subject: string; created_at: string; questions: number; marks: number;
  answers_shown: boolean; done_at: string | null;
};

// The revision packs staff have made for the student (Help/AI/08-revision-packs.md, section 9), newest first.
// Each one: download the questions; the answers once the teacher shows them; tick it as done; and tell the teacher
// if a question looks wrong (Help/AI/11-report-a-problem.md).
export default async function MyRevisionPacks({ searchParams }: { searchParams: Promise<{ error?: string; reported?: string }> }) {
  const { error, reported } = await searchParams;
  const supabase = await createClient();
  const [{ data, error: loadError }, { data: reportData, error: reportError }] = await Promise.all([
    supabase.rpc('my_revision_packs'),
    supabase.rpc('my_question_reports'), // fails before AI/20261213000001 has run: then no report form is shown
  ]);
  if (loadError) console.error('my_revision_packs failed:', loadError.message);
  if (reportError && reportError.code !== 'PGRST202') console.error('my_question_reports failed:', reportError.message);
  const packs = (data ?? []) as MyPackRow[];
  const canReport = !reportError;
  const myReports = (reportData ?? []) as MyReport[];

  return (
    <>
      <h1>Revision packs</h1>
      <p className={styles.muted}>Extra questions on the areas to practise. Do the questions first, then check your answers when your teacher makes them available.</p>
      {error && <FocusMessage key={`error${Date.now()}`} className={styles.errorMsg} role="alert">{error}</FocusMessage>}
      {reported && (
        <FocusMessage key={`ok${Date.now()}`} className={styles.okMsg} role="status">
          Thank you for telling us. Your teacher will check the question.
        </FocusMessage>
      )}
      {packs.length === 0 && <p className={styles.muted} style={{ marginTop: 16 }}>No revision packs yet. Your teacher will add them here.</p>}
      <div style={{ display: 'grid', gap: 12, marginTop: 16 }}>
        {packs.map((p) => {
          const mine = myReportsForPack(myReports, p.id);
          return (
            <article key={p.id} className={`${styles.card} ${p.done_at ? styles.done : ''}`}>
              <p className={styles.subject}>{p.subject}</p>
              <h3>{p.title}</h3>
              <p className={styles.muted}>
                Added {formatDay(p.created_at)} · {p.questions} question{p.questions === 1 ? '' : 's'} · {p.marks} mark{p.marks === 1 ? '' : 's'}
                {p.done_at && <> · <span className={styles.marked}>Done {formatDay(p.done_at)}</span></>}
              </p>
              <p className={styles.sheets}>
                <a href={`/me/revision-packs/${p.id}/pdf`} className={styles.sheet}>📄 Download questions</a>
                {p.answers_shown
                  ? <a href={`/me/revision-packs/${p.id}/pdf?part=answers`} className={styles.sheet}>✅ Download answers</a>
                  : <span className={styles.muted} style={{ alignSelf: 'center' }}>Answers: your teacher will make them available</span>}
              </p>
              <form action={setMyPackDone}>
                <input type="hidden" name="pack" value={p.id} />
                <input type="hidden" name="done" value={p.done_at ? '0' : '1'} />
                <button type="submit" className={styles.sheet} style={{ background: 'none', font: 'inherit', cursor: 'pointer' }}>{p.done_at ? 'Mark as not done' : 'Mark as done'}</button>
              </form>
              {mine.length > 0 && (
                <ul className={packStyles.mine}>
                  {mine.map((r) => (
                    <li key={r.position}>
                      You reported question {r.position} ({STUDENT_REASON_LABELS[r.reason].toLowerCase()}): {STUDENT_STATUS_TEXT[r.status]}.
                    </li>
                  ))}
                </ul>
              )}
              {canReport && p.questions > 0 && (
                <details className={packStyles.report}>
                  <summary>Problem with a question?</summary>
                  <form action={reportMyPackQuestion} className={packStyles.reportForm}>
                    <input type="hidden" name="pack" value={p.id} />
                    <label>
                      Question number
                      <select name="position" required defaultValue="">
                        <option value="" disabled>Choose</option>
                        {Array.from({ length: p.questions }, (_, i) => <option key={i + 1} value={i + 1}>{i + 1}</option>)}
                      </select>
                    </label>
                    <label>
                      What is wrong?
                      <select name="reason" required defaultValue="">
                        <option value="" disabled>Choose</option>
                        {REPORT_REASONS.filter((r) => p.answers_shown || r !== 'wrong_answer')
                          .map((r) => <option key={r} value={r}>{STUDENT_REASON_LABELS[r]}</option>)}
                      </select>
                    </label>
                    <label>
                      Tell us more (needed for Something else)
                      <input name="note" maxLength={MAX_REPORT_NOTE} autoComplete="off" />
                    </label>
                    <button type="submit" className={packStyles.send}>Send to my teacher</button>
                  </form>
                </details>
              )}
            </article>
          );
        })}
      </div>
    </>
  );
}
