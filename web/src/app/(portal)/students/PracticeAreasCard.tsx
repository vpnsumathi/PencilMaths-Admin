import Link from 'next/link';
import { Section } from '@/components/Section';
import ui from '@/components/ui.module.css';
import { formatDay } from '@/lib/format';
import { canMakePacks } from '@/lib/revisionPack/access';
import { createClient } from '@/lib/supabase/server';

type Evidence = { code: string; title: string; set_on: string; status: string; mark: number | null; max_mark: number | null; counted: boolean };
type Area = {
  lesson_id: string; lesson_code: string; lesson_name: string; module: string; marked: number; got: number; out_of: number;
  percent: number | null; not_counted: number; suggestion: 'practise' | 'ok' | 'not_enough_evidence';
  evidence: Evidence[]; skills: string[]; bank_questions: number;
};
type PackRow = { id: string; title: string; created_at: string; drive_url: string | null; answers_shown_at?: string | null; done_at?: string | null };

const WEEKS = 6;
const BELOW = 70;
const PER_AREA = [3, 5, 8, 10];
const LABEL: Record<Area['suggestion'], { text: string; tone: string }> = {
  practise: { text: 'Possible area to practise', tone: ui.badgeBrand },
  ok: { text: 'Going well', tone: ui.badgeOk },
  not_enough_evidence: { text: 'Not enough evidence yet', tone: ui.badgeMuted },
};
const STATUS: Record<string, string> = { pending: 'Not submitted', received: 'Submitted, not corrected yet', excused: 'Excused', marked: 'Corrected' };
const num = (n: number | null) => (n == null ? '–' : String(Number(n)));

// "Possible areas to practise" on the student page (AI plan Part 3, Help/AI/07-practice-areas.md and 08-revision-packs.md).
// Plain rules on corrected homework from the Lesson library over the last 6 weeks: at least 2 corrected homeworks on
// a lesson, below 70% in total. Homework not submitted, excused or not corrected yet never counts as a weakness.
// Every row shows its evidence. A suggestion for the teacher to check, not a judgement of the student.
// Step 2: tick areas and press Make revision pack (a plain form: it opens the pack preview page).
export async function PracticeAreasCard({ studentId, firstName }: { studentId: string; firstName: string }) {
  const supabase = await createClient();
  const [{ data, error }, { data: packs, error: packError }, allowed] = await Promise.all([
    supabase.rpc('practice_areas', { p_student: studentId, p_weeks: WEEKS, p_below: BELOW }),
    // '*' so the list also works before AI/20261211000001 has added answers_shown_at and done_at.
    supabase.from('revision_packs').select('*').eq('student_id', studentId)
      .order('created_at', { ascending: false }).limit(5),
    canMakePacks(),
  ]);
  if (error) {
    // Before AI/20261208000001_practice_areas.sql has run (or on a branch without the AI scripts): no card.
    if (error.code !== 'PGRST202') console.error('practice_areas failed:', error.message);
    return null;
  }
  // Before AI/20261209000001_revision_packs.sql has run, the card works without the pack button.
  // Teachers don't get the pack button or the packs list for now (lib/revisionPack/access.ts).
  const canPack = !packError && allowed;
  const areas = (data ?? []) as Area[];
  const practise = areas.filter((a) => a.suggestion === 'practise');
  const usable = areas.filter((a) => a.bank_questions > 0);

  return (
    // A section that opens and closes, closed at first like the others on the student page (9 Dec 2026).
    <Section id="practice" title="Possible areas to practise"
      summary={areas.length === 0 ? 'No Lesson library homework yet' : practise.length ? `${practise.length} to practise` : 'Nothing to suggest'}>
      <p className={ui.hint}>
        From {firstName}&apos;s corrected Lesson library homework in the last {WEEKS} weeks: a lesson is suggested when at least
        2 homeworks were corrected and they add up to below {BELOW}%. Missing, excused or not-yet-corrected homework is never
        counted as a weakness. Check the evidence before acting on it.
      </p>
      {areas.length === 0 ? (
        <p className={ui.empty}>No Lesson library homework in the last {WEEKS} weeks.</p>
      ) : (
        <form method="get" action={`/students/${studentId}/revision-pack`}>
          {practise.length === 0 && <p className={ui.muted}>Nothing to suggest at the moment.</p>}
          <ul className={ui.list} style={{ margin: 0 }}>
            {areas.map((a) => (
              <li key={a.lesson_id} style={{ justifyContent: 'flex-start', alignItems: 'flex-start' }}>
                {canPack && (
                  <input type="checkbox" name="lesson" value={a.lesson_id} aria-label={`Use ${a.lesson_name} in a revision pack`}
                    defaultChecked={a.suggestion === 'practise' && a.bank_questions > 0} disabled={a.bank_questions === 0}
                    style={{ width: 17, height: 17, marginTop: 2, accentColor: 'var(--brand)', flex: 'none' }} />
                )}
                <details style={{ flex: 1 }}>
                  <summary style={{ cursor: 'pointer' }}>
                    <span className={`${ui.badge} ${LABEL[a.suggestion].tone}`}>{LABEL[a.suggestion].text}</span>{' '}
                    <strong>{a.lesson_code} · {a.lesson_name}</strong>
                    <span className={ui.muted}>
                      {' '}· {a.marked} corrected{a.marked ? `, ${num(a.got)}/${num(a.out_of)} (${a.percent ?? 0}%)` : ''}
                      {a.not_counted > 0 && ` · ${a.not_counted} not counted`}
                    </span>
                  </summary>
                  <div style={{ margin: '8px 0 4px 12px' }}>
                    <ul style={{ margin: '0 0 8px', paddingLeft: 18 }}>
                      {a.evidence.map((e, i) => (
                        <li key={`${e.code}-${i}`} style={{ display: 'list-item', borderTop: 0, padding: '1px 0' }}>
                          {e.code} · set {formatDay(e.set_on)} ·{' '}
                          {e.counted ? `${num(e.mark)}/${num(e.max_mark)}` : <span className={ui.muted}>{STATUS[e.status] ?? e.status} (not counted)</span>}
                        </li>
                      ))}
                    </ul>
                    <div className={ui.muted}>
                      {a.skills.length
                        ? <>Skills in this lesson&apos;s approved worksheets: {a.skills.join(', ')} · {a.bank_questions} questions in the bank practise them.</>
                        : <>No approved worksheet questions for this lesson yet, so a revision pack can&apos;t use it. Approve its worksheets in the Question bank.</>}
                    </div>
                  </div>
                </details>
              </li>
            ))}
          </ul>
          {canPack && usable.length > 0 && (
            <div className={ui.formActions} style={{ marginTop: 12, paddingTop: 12, borderTop: '1px solid var(--border)' }}>
              <button type="submit" className={ui.primaryButton}>Make revision pack</button>
              <label>
                Questions per area{' '}
                <select name="n" defaultValue="5" className={ui.input} style={{ width: 'auto', display: 'inline-block' }}>
                  {PER_AREA.map((n) => <option key={n} value={n}>{n}</option>)}
                </select>
              </label>
              <span className={ui.muted}>Questions {firstName} hasn&apos;t seen, easiest first. You check them before the PDF is made.</span>
            </div>
          )}
        </form>
      )}
      {canPack && (packs ?? []).length > 0 && (
        <div style={{ marginTop: 14 }}>
          <strong>Revision packs made</strong>
          <ul className={ui.list} style={{ margin: '4px 0 0' }}>
            {((packs ?? []) as PackRow[]).map((p) => (
              <li key={p.id}>
                <Link href={`/students/${studentId}/revision-pack/${p.id}`} className={ui.link}>{p.title}</Link>
                <span className={ui.muted}>{formatDay(p.created_at)}{p.drive_url ? ' · in Drive' : ''}{p.answers_shown_at ? ' · answers shown' : ''}{p.done_at ? ' · done by student' : ''}</span>
              </li>
            ))}
          </ul>
        </div>
      )}
    </Section>
  );
}
