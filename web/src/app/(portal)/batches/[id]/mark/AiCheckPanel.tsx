'use client';

import { useRouter } from 'next/navigation';
import { useEffect, useState, useTransition } from 'react';
import ui from '@/components/ui.module.css';
import { marksFor, suggestedMark, totals, VERDICTS, type Verdict } from '@/lib/ai/marking';
import { runAiCheck } from './actions';
import type { AiPanelData, PanelLine } from './aiPanel';
import styles from './marker.module.css';

// The AI check panel on the marking page (Help/AI/12-ai-marking.md). The AI's lines are only a suggestion: the teacher
// changes or hides any of them, and only when "I have checked these lines" is ticked are they saved with Save & send
// (or Save & close, then Send on the batch page). The student sees them once the marked sheet is sent.
// A ? (the AI was unsure) must be decided or hidden first, and never counts as 0 by itself.

// What Save & send saves: null = leave any saved lines as they are; an empty list = take the saved lines back.
export type Review = {
  checkId: string | null;
  lines: { position: number; verdict: Verdict; marks: number | null; comment: string; shown: boolean }[];
};

const VERDICT_LABEL: Record<Verdict, string> = {
  correct: '✓ Correct', incorrect: '✗ Wrong', partly: '½ Part marks', not_answered: '– Not answered', unsure: '? Decide',
};
const clock = (iso: string) => new Date(iso).toLocaleTimeString('en-GB', { timeZone: 'Europe/London', hour: 'numeric', minute: '2-digit', hour12: true });

type Props = {
  data: AiPanelData;
  ids: { batchId: string; sheetId: string; studentId: string };
  onReview: (review: Review | null) => void;
  onTotal: (mark: number | null) => void; // the total, each time it changes (fills the Mark box)
  onUseMark: (mark: number) => void;
};

export function AiCheckPanel({ data, ids, onReview, onTotal, onUseMark }: Props) {
  const router = useRouter();
  const { check, saved } = data;
  const done = check?.state === 'done' ? check : null;
  // The teacher's saved lines come first; the AI's newest lines otherwise.
  const [fromSaved, setFromSaved] = useState(!!saved);
  const [lines, setLines] = useState<PanelLine[]>(saved?.lines ?? done?.lines ?? []);
  const [send, setSend] = useState(!!saved);
  const [note, setNote] = useState<{ ok: boolean; text: string } | null>(null);
  const [pending, startTransition] = useTransition();

  const checkId = fromSaved ? saved?.checkId ?? null : done?.id ?? null;
  const undecided = lines.filter((l) => l.shown && l.verdict === 'unsure').length;
  const canSend = lines.length > 0 && undecided === 0 && checkId !== null;
  const t = totals(lines);
  const mark = suggestedMark(lines, data.maxMark);

  // The Mark box follows the total (null while a ? is still undecided: a ? never counts as 0 by itself).
  const hasLines = lines.length > 0;
  useEffect(() => {
    if (hasLines) onTotal(mark);
  }, [hasLines, mark, onTotal]);

  useEffect(() => {
    if (send && canSend) {
      onReview({ checkId, lines: lines.map(({ position, verdict, marks, comment, shown }) => ({ position, verdict, marks, comment, shown })) });
    } else if (!send && saved) {
      onReview({ checkId: null, lines: [] });
    } else {
      onReview(null);
    }
  }, [send, canSend, checkId, lines, saved, onReview]);

  function change(i: number, patch: Partial<PanelLine>) {
    setLines(lines.map((l, j) => (j === i ? { ...l, ...patch } : l)));
  }

  function takeNewer() {
    if (!done) return;
    setFromSaved(false);
    setLines(done.lines);
    setSend(false);
  }

  function run() {
    setNote(null);
    startTransition(async () => {
      const r = await runAiCheck(ids);
      setNote(r.ok ? { ok: true, text: r.message } : { ok: false, text: r.error });
      router.refresh();
    });
  }

  const status = !check ? 'not run yet'
    : check.state === 'running' ? 'running…'
    : check.state === 'stopped' ? 'did not finish'
    : check.state === 'failed' ? 'failed'
    : `run ${check.runNo}${check.auto ? ' (after the hand-in)' : ''}`;

  return (
    <details className={styles.aiPanel} open>
      <summary><strong>AI check</strong> <span className={ui.muted}>· {status}{saved ? ` · your lines ${saved.released ? 'sent' : 'saved, not sent yet'}` : ''}</span></summary>

      {!check && !saved && (
        <p className={ui.muted}>{data.canRun ? 'No AI check yet. Press Run AI check to get a suggestion for each question.' : data.offReason}</p>
      )}
      {check?.state === 'running' && (
        <p>The AI started checking this homework at {clock(check.startedAt)}. It takes up to 2 minutes.{' '}
          <button type="button" className={styles.linkButton} onClick={() => router.refresh()}>Refresh</button></p>
      )}
      {check?.state === 'stopped' && <p className={`${ui.alert} ${ui.alertError}`}>The AI check started at {clock(check.startedAt)} did not finish. Run it again.</p>}
      {check?.state === 'failed' && <p className={`${ui.alert} ${ui.alertError}`}>{check.error ?? 'The AI check failed.'}</p>}
      {fromSaved && done && saved?.checkId !== done.id && (
        <p className={`${ui.alert} ${ui.alertOk}`}>A newer AI suggestion is available.{' '}
          <button type="button" className={styles.linkButton} onClick={takeNewer}>Use it instead of your saved lines</button></p>
      )}
      {check?.newFiles && check.state !== 'running' && <p className={ui.muted}>More files were submitted after this check: run it again to include them.</p>}
      {!fromSaved && done && (done.problem || done.notes.length > 0) && (
        <ul className={styles.aiNotes}>
          {done.problem && <li>The AI says: {done.problem}</li>}
          {done.notes.map((n) => <li key={n}>{n}</li>)}
        </ul>
      )}

      {lines.length > 0 && <>
        <div className={styles.aiScroll}>
          <table className={styles.aiTable}>
            <thead>
              <tr><th>Q</th><th>They wrote</th><th>Verdict</th><th>Marks</th><th>Comment for the student</th><th>Show</th></tr>
            </thead>
            <tbody>
              {lines.map((l, i) => (
                <tr key={l.position} className={l.shown ? undefined : styles.aiHidden}>
                  <td><strong>{l.label}</strong></td>
                  <td>{l.wrote || <span className={ui.muted}>–</span>}</td>
                  <td>
                    <select className={`${ui.select} ${l.verdict === 'unsure' ? styles.aiUnsure : ''}`} value={l.verdict} aria-label={`Question ${l.label} verdict`}
                      onChange={(e) => { const v = e.target.value as Verdict; change(i, { verdict: v, marks: marksFor(v, l.max_marks, l.marks) }); }}>
                      {VERDICTS.map((v) => <option key={v} value={v}>{VERDICT_LABEL[v]}</option>)}
                    </select>
                  </td>
                  <td className={styles.aiMarks}>
                    {l.verdict === 'partly'
                      ? <input type="number" className={ui.input} min={0.5} max={l.max_marks - 0.5} step={0.5} value={l.marks ?? ''}
                          aria-label={`Question ${l.label} marks`} onChange={(e) => change(i, { marks: e.target.value === '' ? null : Number(e.target.value) })} />
                      : l.marks ?? '–'} / {l.max_marks}
                  </td>
                  <td>
                    <input type="text" className={ui.input} maxLength={200} value={l.comment} aria-label={`Question ${l.label} comment`}
                      onChange={(e) => change(i, { comment: e.target.value })} />
                  </td>
                  <td><input type="checkbox" checked={l.shown} aria-label={`Show question ${l.label} to the student`} onChange={(e) => change(i, { shown: e.target.checked })} /></td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>

        <p className={ui.formActions}>
          <span>Questions: <strong>{t.total} / {t.out_of}</strong>
            {t.unsure > 0 && <> · {t.unsure} to decide (?)</>}
            {mark !== null && data.maxMark !== null && data.maxMark !== t.out_of && <> · {mark} / {data.maxMark} for this homework</>}
          </span>
          <button type="button" className={ui.button} disabled={mark === null} onClick={() => mark !== null && onUseMark(mark)}
            title={mark === null ? 'Decide every ? first' : 'Put this total back in the Mark box'}>
            Use this mark{mark !== null ? ` (${mark})` : ''}
          </button>
        </p>
        <p className={ui.muted}>
          {mark === null
            ? 'The Mark box fills in from these lines once every ? is decided.'
            : 'The Mark box fills in from these lines and follows your changes, until you type your own mark. A mark given before is kept.'}
        </p>
        <label className={styles.aiSend}>
          <input type="checkbox" checked={send && canSend} disabled={!canSend} onChange={(e) => setSend(e.target.checked)} />
          I have checked these lines. Send the shown ones to the student with the marked sheet.
        </label>
        {undecided > 0 && <p className={ui.muted}>Decide or hide the {undecided} question{undecided === 1 ? '' : 's'} marked ? first.</p>}
        {saved && !send && <p className={ui.muted}>Unticked: Save &amp; send will take back the lines saved before.</p>}
      </>}

      {data.canRun && check?.state !== 'running' && (
        <p className={ui.formActions}>
          <button type="button" className={ui.button} onClick={run} disabled={pending}>
            {pending ? 'Checking… (up to 2 minutes)' : check ? 'Run AI check again' : 'Run AI check'}
          </button>
          {note && <span role="status" className={note.ok ? undefined : styles.aiError}>{note.text}</span>}
        </p>
      )}
    </details>
  );
}
