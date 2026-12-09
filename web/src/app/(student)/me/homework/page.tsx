import Link from 'next/link';
import { HandInForm } from '@/app/h/[code]/HandInForm';
import { formatDate } from '@/lib/format';
import { createClient } from '@/lib/supabase/server';
import styles from '../../student.module.css';
import { handInMyFile } from './actions';
import { makeFilter, homeworkHref, type HomeworkLesson } from './filters';
import { HomeworkFilters } from './HomeworkFilters';
import { ukDate } from '@/lib/ukTime';

export const metadata = { title: 'My homework' };
// Submitting can start an AI check that finishes after the page has answered (Help/AI/12-ai-marking.md).
export const maxDuration = 120;

type Homework = {
  sheet_id: string; title: string; subject: string; set_on: string; due_on: string | null;
  max_mark: number | null; status: string; mark: number | null; files: number;
  sheets?: { id: string; label: string | null }[];
  handed?: { id: string; label: string | null }[];
  corrected?: { id: string; label: string | null }[];
};
// The question results the teacher checked and sent (AI marking, Help/AI/12-ai-marking.md).
type Feedback = {
  sheet_id: string;
  lines: { label: string; verdict: string; marks: number | null; max_marks: number | null; comment: string }[];
  practise: string[];
};
const VERDICT: Record<string, string> = { correct: '✓', incorrect: '✗', partly: '½', not_answered: '–' };

// Links to the homework sheet(s) staff attached.
function Sheets({ h }: { h: Homework }) {
  if (!h.sheets?.length) return null;
  return (
    <p className={styles.sheets}>
      {h.sheets.map((f) => (
        <a key={f.id} href={`/me/homework/file/${f.id}`} target="_blank" rel="noreferrer" className={styles.sheet}>
          📄 {f.label ?? 'Homework sheet'}
        </a>
      ))}
    </p>
  );
}

// "Assigned 12 Nov 2026": the day the homework was set (homework_sheets.set_on), so families know when it was given.
function Assigned({ h }: { h: Homework }) {
  return <>Assigned {formatDate(h.set_on)}</>;
}

const TABS = [
  { key: 'todo', label: 'Assigned' },
  { key: 'handed', label: 'Submitted' },
  { key: 'marked', label: 'Corrected' },
] as const;

// The files the student handed in, newest last. The date and time at the start of the Drive name is
// left out here ("2026-10-20 23.30 Fractions.pdf" shows as "Fractions.pdf").
function HandedFiles({ h }: { h: Homework }) {
  if (!h.handed?.length) return null;
  return (
    <div className={styles.handed}>
      <p className={styles.handedTitle}>Your submitted file{h.handed.length === 1 ? '' : 's'}:</p>
      <p className={styles.sheets}>
        {h.handed.map((f) => (
          <a key={f.id} href={`/me/homework/file/${f.id}`} target="_blank" rel="noreferrer" className={styles.sheet}>
            📎 {(f.label ?? 'Submitted file').replace(/^\d{4}-\d{2}-\d{2} \d{2}\.\d{2} /, '')}
          </a>
        ))}
      </p>
    </div>
  );
}

// The corrected sheet(s) the teacher uploaded after marking.
function CorrectedFiles({ h }: { h: Homework }) {
  if (!h.corrected?.length) return null;
  return (
    <div className={styles.handed}>
      <p className={styles.handedTitle}>Corrected by your teacher:</p>
      <p className={styles.sheets}>
        {h.corrected.map((f) => (
          <a key={f.id} href={`/me/homework/file/${f.id}`} target="_blank" rel="noreferrer" className={styles.sheet}>
            ✏️ {(f.label ?? 'Corrected sheet').replace(/^\d{4}-\d{2}-\d{2} \d{2}\.\d{2} /, '')}
          </a>
        ))}
      </p>
    </div>
  );
}

// Question by question, under the corrected sheet: ✓ or ✗, the marks, the teacher's comment, and what to practise.
// Closed until the student presses "View corrected answers" (a plain <details>, so no script is needed).
function QuestionResults({ f }: { f?: Feedback }) {
  if (!f?.lines.length) return null;
  return (
    <details className={`${styles.handed} ${styles.resultsBox}`}>
      <summary className={styles.sheet}>
        <span className={styles.showLabel}>📝 View corrected answers</span>
        <span className={styles.hideLabel}>Hide corrected answers</span>
      </summary>
      <p className={styles.handedTitle}>Question by question:</p>
      <ul className={styles.results}>
        {f.lines.map((l) => (
          <li key={l.label}>
            <strong className={l.verdict === 'correct' ? styles.marked : undefined}>{VERDICT[l.verdict] ?? '·'} Q{l.label}</strong>
            {l.marks !== null && l.max_marks !== null && <span className={styles.muted}> {Number(l.marks)} / {l.max_marks}</span>}
            {l.comment && <> · {l.comment}</>}
          </li>
        ))}
      </ul>
      {f.practise.length > 0 && <p className={styles.muted}>What to practise next: {f.practise.slice(0, 3).join(', ')}</p>}
    </details>
  );
}

// The student's homework from the last 90 days, in three tabs: Assigned (the default), Submitted and Corrected.
// ?tab=handed or ?tab=marked opens the other tabs (the dashboard links use these). ?module= and ?lesson= filter
// all three tabs by Lesson library module or lesson (guide 12 §3.3).
export default async function MyHomework({ searchParams }: {
  searchParams: Promise<{ tab?: string; module?: string; lesson?: string }>;
}) {
  const { tab: asked, module: askedModule, lesson: askedLesson } = await searchParams;
  const tab = TABS.find((t) => t.key === asked)?.key ?? 'todo';
  const supabase = await createClient();
  const [{ data }, { data: feedbackData }, { data: lessonData }] = await Promise.all([
    supabase.rpc('my_homework'),
    // Not there yet on a database without the AI marking script: then simply no question results.
    supabase.rpc('my_homework_feedback'),
    // Not there yet on a database without script 20261209000002: then simply no filters.
    supabase.rpc('my_homework_lessons'),
  ]);
  const homework = (data ?? []) as Homework[];
  const feedback = new Map(((feedbackData ?? []) as Feedback[]).map((f) => [f.sheet_id, f]));
  const filter = makeFilter(homework.map((h) => h.sheet_id), (lessonData ?? []) as HomeworkLesson[], { module: askedModule, lesson: askedLesson });
  const filtering = !!(filter.picked.module || filter.picked.lesson);
  const shown = homework.filter((h) => filter.keep(h.sheet_id));
  const today = ukDate();

  const toDo = shown.filter((h) => h.status === 'pending');
  const handedIn = shown.filter((h) => h.status === 'received' || h.status === 'excused');
  const marked = shown.filter((h) => h.status === 'marked');
  const none = filtering ? <p className={styles.muted}>Nothing here for the module or lesson you chose.</p> : null;

  return (
    <>
      <h1>My homework</h1>
      <p className={styles.muted}>Take a photo of each page, or choose a PDF or Word file, then press Submit.</p>

      <nav className={styles.tabs} aria-label="Homework">
        {TABS.map((t) => {
          const count = { todo: toDo.length, handed: handedIn.length, marked: marked.length }[t.key];
          return (
            <Link key={t.key} href={homeworkHref(t.key, filter.picked)}
              className={`${styles.tab} ${tab === t.key ? styles.tabActive : ''}`} aria-current={tab === t.key ? 'page' : undefined}>
              {t.label} <span className={styles.count}>{count}</span>
            </Link>
          );
        })}
      </nav>

      {filter.options.modules.length > 0 && <HomeworkFilters options={filter.options} picked={filter.picked} tab={tab} />}

      {tab === 'todo' && <>
      {toDo.length === 0 && (none ?? <p className={styles.muted}>Nothing to submit right now. 🎉</p>)}
      {/* id: the home page's Submit buttons open the page at this homework (#hw-…). */}
      {toDo.map((h) => (
        <article key={h.sheet_id} id={`hw-${h.sheet_id}`} className={`${styles.card} ${styles.anchor}`} style={{ marginBottom: 12 }}>
          <p className={styles.subject}>{h.subject}</p>
          <h3>{h.title}</h3>
          <Sheets h={h} />
          <p className={styles.muted}>
            <Assigned h={h} />
            {h.due_on && <> · <span className={h.due_on < today ? styles.overdue : undefined}>
                {h.due_on < today ? 'Overdue: was due' : 'Due'} {formatDate(h.due_on)}
              </span></>}
          </p>
          <HandInForm action={handInMyFile} sheetId={h.sheet_id} title={h.title} />
        </article>
      ))}

      </>}

      {tab === 'handed' && <>
      {handedIn.length === 0 && (none ?? <p className={styles.muted}>Nothing waiting to be corrected.</p>)}
      {handedIn.map((h) => (
        <article key={h.sheet_id} className={`${styles.card} ${h.status === 'received' ? styles.done : ''}`} style={{ marginBottom: 12 }}>
          <p className={styles.subject}>{h.subject}</p>
          <h3>{h.title}</h3>
          <Sheets h={h} />
          <p className={styles.muted}>
            <Assigned h={h} /> · {h.status === 'excused'
              ? 'Excused'
              : <><strong className={styles.marked}>✓ Submitted</strong> · waiting to be corrected · {h.files} file{h.files === 1 ? '' : 's'}</>}
          </p>
          <HandedFiles h={h} />
          <CorrectedFiles h={h} />
          {h.status === 'received' && <HandInForm action={handInMyFile} sheetId={h.sheet_id} title={h.title} label="Add more pages" />}
        </article>
      ))}

      </>}

      {tab === 'marked' && <>
      {marked.length === 0 && (none ?? <p className={styles.muted}>Nothing corrected yet.</p>)}
      {marked.map((h) => (
        <article key={h.sheet_id} className={`${styles.card} ${styles.done}`} style={{ marginBottom: 12 }}>
          <p className={styles.subject}>{h.subject}</p>
          <h3>{h.title}</h3>
          <Sheets h={h} />
          <p className={styles.muted}><Assigned h={h} /></p>
          <p className={styles.marked}>
            ✅ {h.mark !== null ? `${h.mark}${h.max_mark ? ` / ${h.max_mark}` : ''}` : 'Corrected'}
          </p>
          <HandedFiles h={h} />
          <CorrectedFiles h={h} />
          <QuestionResults f={feedback.get(h.sheet_id)} />
        </article>
      ))}
      </>}
    </>
  );
}
