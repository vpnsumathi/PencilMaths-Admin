import Link from 'next/link';
import { Alerts } from '@/components/Alerts';
import ui from '@/components/ui.module.css';
import { requireStaffOrTeacher } from '@/lib/auth';
import { yearLabel, YEARS } from '@/lib/options';
import { activeReports } from '@/lib/questionReports';
import { createClient } from '@/lib/supabase/server';
import { ReportedList } from './Reports';

export const metadata = { title: 'Question bank' };

type Props = { searchParams: Promise<{ subject?: string; year?: string; show?: string; ok?: string; error?: string }> };
type Row = {
  lesson_homework_id: string; homework_code: string; slot: number; drive_file_id: string | null; lesson_code: string;
  lesson_name: string; term: number; position: number; approved_version_id: string | null; approved_questions: number;
  approved_total_marks: number; pdf_changed: boolean; draft_version_id: string | null; draft_questions: number;
  extra_approved_questions?: number; extra_draft_version_id?: string | null; // Extra practice (AI), when its script has run
};
const COLUMNS = 'lesson_homework_id, homework_code, slot, drive_file_id, lesson_code, lesson_name, term, position, approved_version_id, approved_questions, approved_total_marks, pdf_changed, draft_version_id, draft_questions';

// Where a worksheet is up to, in the order a reviewer works through them.
function status(r: Row): { label: string; tone: string; key: string } {
  if (!r.drive_file_id) return { label: 'No PDF', tone: ui.badgeMuted, key: 'nopdf' };
  if (r.draft_version_id) return { label: `Draft · ${r.draft_questions} questions`, tone: ui.badgeBrand, key: 'draft' };
  if (r.pdf_changed) return { label: 'PDF changed', tone: ui.badgeWarn, key: 'changed' };
  if (r.approved_version_id) return { label: `Approved · ${r.approved_questions} questions, ${r.approved_total_marks} marks`, tone: ui.badgeOk, key: 'approved' };
  return { label: 'Not started', tone: ui.badgeMuted, key: 'todo' };
}

const SHOW: Record<string, string> = { all: 'All', todo: 'Not started', draft: 'Drafts', changed: 'PDF changed', approved: 'Approved' };

// Question bank (AI plan stage 1 step 2c, Help/AI/05-worksheet-review.md): every Lesson library worksheet of one
// subject and year group, with where its review is up to. Teachers see the subjects and years they teach.
export default async function QuestionBankPage({ searchParams }: Props) {
  const sp = await searchParams;
  await requireStaffOrTeacher();
  const supabase = await createClient();
  const { data: subjects } = await supabase.from('subjects').select('id, name').order('name');
  // Opens on Maths, Year 5 for now (the only year with a Lesson library so far; user, 8 Dec 2026).
  const subject = sp.subject || (subjects?.some((s) => s.id === 'maths') ? 'maths' : subjects?.[0]?.id) || 'maths';
  const year = YEARS.includes(Number(sp.year)) ? Number(sp.year) : 5;
  const show = sp.show && SHOW[sp.show] ? sp.show : 'all';

  const list = (columns: string) => supabase.from('worksheet_status').select(columns)
    .eq('subject_id', subject).eq('year_group', year).order('term').order('position').order('slot');
  // Reported questions (Help/AI/11) load alongside; nothing shows about them before their script has run.
  const [first, { reports }] = await Promise.all([
    list(`${COLUMNS}, extra_approved_questions, extra_draft_version_id`),
    activeReports(supabase, { subject, year }),
  ]);
  let { data, error } = first;
  if (error?.code === '42703') ({ data, error } = await list(COLUMNS)); // before the extra practice script has run
  if (error && error.code !== '42P01') console.error('worksheet_status failed:', error.message);
  const rows = ((data ?? []) as unknown as Row[]).map((r) => ({ ...r, s: status(r) }));
  const counts = rows.reduce<Record<string, number>>((c, r) => ({ ...c, [r.s.key]: (c[r.s.key] ?? 0) + 1 }), {});
  const shown = show === 'all' ? rows : rows.filter((r) => r.s.key === show);
  // Each lesson has up to three worksheets (Hw-1, Hw-2, Hw-3): one table row per lesson, its worksheets side by side.
  const lessons: { key: string; term: number; lesson: string; sheets: typeof shown }[] = [];
  for (const r of shown) {
    const last = lessons[lessons.length - 1];
    if (last && last.key === r.lesson_code) last.sheets.push(r);
    else lessons.push({ key: r.lesson_code, term: r.term, lesson: `${r.lesson_code} · ${r.lesson_name}`, sheets: [r] });
  }
  const link = (p: Record<string, string>) => `/question-bank?${new URLSearchParams({ subject, year: String(year), show, ...p })}`;

  return (
    <>
      <div className={ui.header}>
        <div>
          <h1 className={ui.title}>Question bank</h1>
          <p className={ui.subtitle}>
            Each worksheet&apos;s questions and answers, checked by a teacher. Open a worksheet, let the AI read the PDF, check
            the questions, then approve.
          </p>
        </div>
        <div className={ui.formActions}>
          <Link href={`/question-bank/search?${new URLSearchParams({ subject, year: String(year) })}`} className={ui.button}>Search</Link>
          <Link href={`/question-bank/accuracy?${new URLSearchParams({ subject, year: String(year) })}`} className={ui.button}>AI accuracy</Link>
          <Link href={`/question-bank/skills?${new URLSearchParams({ subject, year: String(year) })}`} className={ui.button}>Skill list</Link>
        </div>
      </div>
      <Alerts ok={sp.ok} problem={sp.error} />
      {error && (
        <p className={`${ui.alert} ${ui.alertWarn}`}>
          Not set up yet: run <code>supabase/migrations/AI/20261110000001_question_bank.sql</code> in Supabase.
        </p>
      )}

      <form className={ui.filters}>
        <select name="subject" defaultValue={subject} className={ui.select} aria-label="Subject">
          {(subjects ?? []).map((s) => <option key={s.id} value={s.id}>{s.name}</option>)}
        </select>
        <select name="year" defaultValue={year} className={ui.select} aria-label="Year group">
          {YEARS.map((y) => <option key={y} value={y}>{yearLabel(y)}</option>)}
        </select>
        <button className={ui.button}>Show</button>
      </form>
      <ReportedList reports={reports} />
      <p className={ui.filters}>
        {Object.entries(SHOW).map(([k, label]) => (
          <Link key={k} href={link({ show: k })} className={k === show ? ui.primaryButton : ui.button}>
            {label} ({k === 'all' ? rows.length : counts[k] ?? 0})
          </Link>
        ))}
      </p>

      {shown.length === 0 ? <p className={ui.empty}>No worksheets here.</p> : (
        <div className={ui.tableWrap}>
          <table className={ui.table}>
            <thead><tr><th>Term</th><th>Lesson</th><th>Worksheets</th></tr></thead>
            <tbody>
              {lessons.map((l) => (
                <tr key={l.key}>
                  <td>{l.term}</td>
                  <td>{l.lesson}</td>
                  <td>
                    {l.sheets.map((r) => (
                      <div key={r.lesson_homework_id}>
                        <span className={ui.muted}>Hw-{r.slot}</span>{' '}
                        <Link href={`/question-bank/${r.lesson_homework_id}`} className={ui.link}>{r.homework_code}</Link>{' '}
                        <span className={`${ui.badge} ${r.s.tone}`}>{r.s.label}</span>
                        {(r.extra_approved_questions || r.extra_draft_version_id) && (
                          <span className={ui.muted}>
                            {' '}+ {r.extra_approved_questions ?? 0} extra (AI){r.extra_draft_version_id ? ', draft' : ''}
                          </span>
                        )}
                      </div>
                    ))}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </>
  );
}
