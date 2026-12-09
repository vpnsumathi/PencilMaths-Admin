'use client';

import { useState } from 'react';
import { useFormStatus } from 'react-dom';
import ui from '@/components/ui.module.css';
import {
  ANSWER_TYPE_LABELS, ANSWER_TYPES, checkDraft, DIFFICULTY_LABELS, MAX_EXTRA_SKILLS, MAX_QUESTION_MARKS, type AnswerType, type DraftQuestion,
} from '@/lib/ai/worksheetQuestions';
import { approveDraft, discardDraft, saveDraft } from './actions';
import styles from './question-bank.module.css';

function Submit({ className, children, busy, disabled }: { className: string; children: React.ReactNode; busy: string; disabled?: boolean }) {
  const { pending } = useFormStatus();
  return <button className={className} disabled={pending || disabled}>{pending ? busy : children}</button>;
}

const blank = (n: number): DraftQuestion => ({
  label: String(n), text: '', answer_type: 'number', answer: { value: '' }, accepted_forms: [], marks: 1,
  marking_notes: null, skill: null, extra_skills: [], difficulty: null,
});

// The main skill and up to 3 extra skills. With a skill list, only its skills can be chosen (the database refuses
// others); a skill already on the question but since retired is still shown, so saving doesn't lose it silently.
function SkillPicker({ q, skills, onChange }: {
  q: DraftQuestion; skills: string[]; onChange: (patch: Partial<DraftQuestion>) => void;
}) {
  const extra = q.extra_skills ?? [];
  if (!skills.length) {
    return (
      <label className={ui.field}>
        <span className={ui.label}>Skill</span>
        <input className={ui.input} value={q.skill ?? ''} placeholder="No skill list yet: type one"
          onChange={(e) => onChange({ skill: e.target.value || null, extra_skills: e.target.value ? extra : [] })} />
      </label>
    );
  }
  const options = (current: string | null) => (current && !skills.includes(current) ? [current, ...skills] : skills);
  const addable = skills.filter((s) => s !== q.skill && !extra.includes(s));
  return (
    <>
      <label className={ui.field}>
        <span className={ui.label}>Main skill</span>
        <select className={ui.select} value={q.skill ?? ''}
          onChange={(e) => {
            const skill = e.target.value || null;
            onChange({ skill, extra_skills: skill ? extra.filter((x) => x !== skill) : [] });
          }}>
          <option value="">Not set</option>
          {options(q.skill).map((s) => <option key={s} value={s}>{s}</option>)}
        </select>
      </label>
      <div className={ui.field}>
        <span className={ui.label}>Also tests (up to {MAX_EXTRA_SKILLS})</span>
        <div className={styles.chips}>
          {extra.map((s) => (
            <span key={s} className={`${ui.badge} ${ui.badgeBrand}`}>
              {s}{' '}
              <button type="button" className={styles.chipX} aria-label={`Remove ${s}`}
                onClick={() => onChange({ extra_skills: extra.filter((x) => x !== s) })}>×</button>
            </span>
          ))}
          {extra.length < MAX_EXTRA_SKILLS && (
            <select className={ui.select} value="" disabled={!q.skill || !addable.length} aria-label="Add an extra skill"
              onChange={(e) => e.target.value && onChange({ extra_skills: [...extra, e.target.value] })}>
              <option value="">{q.skill ? '+ Add a skill' : 'Choose the main skill first'}</option>
              {addable.map((s) => <option key={s} value={s}>{s}</option>)}
            </select>
          )}
        </div>
      </div>
    </>
  );
}

// The draft's question list, edited in the browser and saved in one go (save_worksheet_draft takes the whole list).
// Approve is only offered when everything is saved, so what is approved is what the reviewer sees.
export function QuestionEditor({ homeworkId, versionId, driveFileId, initial, skills }: {
  homeworkId: string; versionId: string; driveFileId: string | null; initial: DraftQuestion[]; skills: string[];
}) {
  const [questions, setQuestions] = useState<DraftQuestion[]>(initial);
  const [dirty, setDirty] = useState(false);
  const problem = checkDraft(questions);
  const total = questions.reduce((t, q) => t + (Number(q.marks) || 0), 0);

  const change = (i: number, patch: Partial<DraftQuestion>) => {
    setQuestions((qs) => qs.map((q, j) => (j === i ? { ...q, ...patch } : q)));
    setDirty(true);
  };
  const move = (i: number, by: number) => {
    setQuestions((qs) => {
      const j = i + by;
      if (j < 0 || j >= qs.length) return qs;
      const next = [...qs];
      [next[i], next[j]] = [next[j], next[i]];
      return next;
    });
    setDirty(true);
  };
  const remove = (i: number) => {
    if (!confirm(`Remove question ${questions[i].label}?`)) return;
    setQuestions((qs) => qs.filter((_, j) => j !== i));
    setDirty(true);
  };
  const add = () => { setQuestions((qs) => [...qs, blank(qs.length + 1)]); setDirty(true); };

  return (
    <div>
      {questions.length === 0 && <p className={ui.empty}>No questions yet. Use &quot;Read with AI&quot;, or add them by hand.</p>}
      {questions.map((q, i) => (
        <fieldset key={q.question_id ?? `new-${i}`} className={styles.question}>
          <div className={styles.questionHead}>
            <label className={ui.field}>
              <span className={ui.label}>Question</span>
              <input className={`${ui.input} ${styles.small}`} value={q.label} onChange={(e) => change(i, { label: e.target.value })} />
            </label>
            <div className={styles.tools}>
              <button type="button" className={ui.button} onClick={() => move(i, -1)} disabled={i === 0} aria-label="Move up">↑</button>
              <button type="button" className={ui.button} onClick={() => move(i, 1)} disabled={i === questions.length - 1} aria-label="Move down">↓</button>
              <button type="button" className={ui.dangerButton} onClick={() => remove(i)}>Remove</button>
            </div>
          </div>
          <label className={ui.field}>
            <span className={ui.label}>Question text</span>
            <textarea className={ui.textarea} value={q.text} onChange={(e) => change(i, { text: e.target.value })} />
          </label>
          <div className={styles.row}>
            <label className={ui.field}>
              <span className={ui.label}>Answer type</span>
              <select className={ui.select} value={q.answer_type}
                onChange={(e) => change(i, { answer_type: e.target.value as AnswerType })}>
                {ANSWER_TYPES.map((t) => <option key={t} value={t}>{ANSWER_TYPE_LABELS[t]}</option>)}
              </select>
            </label>
            {q.answer_type !== 'working' && (
              <label className={ui.field}>
                <span className={ui.label}>Answer</span>
                <input className={ui.input} value={q.answer.value ?? ''} onChange={(e) => change(i, { answer: { ...q.answer, value: e.target.value } })} />
              </label>
            )}
            {q.answer_type === 'number' && (
              <label className={ui.field}>
                <span className={ui.label}>Units</span>
                <input className={ui.input} value={q.answer.units ?? ''} placeholder="cm, kg…"
                  onChange={(e) => change(i, { answer: { ...q.answer, units: e.target.value || undefined } })} />
              </label>
            )}
            <label className={ui.field}>
              <span className={ui.label}>Marks</span>
              <input className={ui.input} type="number" min={1} max={MAX_QUESTION_MARKS} value={q.marks}
                onChange={(e) => change(i, { marks: Number(e.target.value) })} />
            </label>
          </div>
          {q.answer_type === 'multiple_choice' && (
            <label className={ui.field}>
              <span className={ui.label}>Choices (one per line)</span>
              <textarea className={ui.textarea} value={(q.answer.choices ?? []).join('\n')}
                onChange={(e) => change(i, { answer: { ...q.answer, choices: e.target.value.split('\n') } })} />
            </label>
          )}
          {q.answer_type !== 'working' && (
            <label className={ui.field}>
              <span className={ui.label}>Also accept (one per line)</span>
              <textarea className={ui.textarea} rows={2} value={q.accepted_forms.join('\n')}
                onChange={(e) => change(i, { accepted_forms: e.target.value.split('\n') })} />
            </label>
          )}
          <label className={ui.field}>
            <span className={ui.label}>{q.answer_type === 'working' ? 'Mark scheme (needed)' : 'Marking notes (optional)'}</span>
            <textarea className={ui.textarea} rows={2} value={q.marking_notes ?? ''}
              onChange={(e) => change(i, { marking_notes: e.target.value || null })} />
          </label>
          <div className={styles.row}>
            <SkillPicker q={q} skills={skills} onChange={(patch) => change(i, patch)} />
            <label className={ui.field}>
              <span className={ui.label}>Difficulty</span>
              <select className={ui.select} value={q.difficulty ?? ''}
                onChange={(e) => change(i, { difficulty: e.target.value ? Number(e.target.value) : null })}>
                <option value="">Not set</option>
                {[1, 2, 3].map((d) => <option key={d} value={d}>{DIFFICULTY_LABELS[d]}</option>)}
              </select>
            </label>
          </div>
        </fieldset>
      ))}
      <p><button type="button" className={ui.button} onClick={add}>+ Add a question</button></p>

      <div className={styles.bar}>
        <span className={ui.muted}>
          {questions.length} questions · {total} marks{dirty ? ' · not saved yet' : ''}
          {problem && <><br />{problem}</>}
        </span>
        <div className={ui.formActions}>
          <form action={saveDraft}>
            <input type="hidden" name="homework_id" value={homeworkId} />
            <input type="hidden" name="version_id" value={versionId} />
            <input type="hidden" name="questions" value={JSON.stringify(questions.map((q) => ({
              ...q, accepted_forms: q.accepted_forms.map((f) => f.trim()).filter(Boolean),
              answer: { ...q.answer, choices: q.answer.choices?.map((c) => c.trim()).filter(Boolean) },
            })))} />
            <Submit className={ui.primaryButton} busy="Saving…" disabled={!!problem}>Save draft</Submit>
          </form>
          <form action={approveDraft} onSubmit={(e) => {
            if (!confirm('Approve these questions? They go into the question bank for this exact PDF.')) e.preventDefault();
          }}>
            <input type="hidden" name="homework_id" value={homeworkId} />
            <input type="hidden" name="version_id" value={versionId} />
            <input type="hidden" name="drive_file_id" value={driveFileId ?? ''} />
            <Submit className={ui.highlightButton} busy="Approving…" disabled={dirty || !driveFileId || questions.length === 0}>
              {dirty ? 'Save before approving' : 'Approve'}
            </Submit>
          </form>
          <form action={discardDraft} onSubmit={(e) => {
            if (!confirm('Throw this draft away? Questions only in this draft are deleted.')) e.preventDefault();
          }}>
            <input type="hidden" name="homework_id" value={homeworkId} />
            <input type="hidden" name="version_id" value={versionId} />
            <Submit className={ui.dangerButton} busy="Discarding…">Discard draft</Submit>
          </form>
        </div>
      </div>
    </div>
  );
}
