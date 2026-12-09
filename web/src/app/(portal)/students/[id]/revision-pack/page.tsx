import Link from 'next/link';
import { notFound, redirect } from 'next/navigation';
import { PendingButton } from '@/components/PendingButton';
import ui from '@/components/ui.module.css';
import { requireStaffOrTeacher } from '@/lib/auth';
import { DIFFICULTY_LABELS } from '@/lib/ai/worksheetQuestions';
import { formatDay } from '@/lib/format';
import { UUID } from '@/lib/options';
import { canMakePacks } from '@/lib/revisionPack/access';
import { createClient } from '@/lib/supabase/server';
import { makeRevisionPack } from './actions';

export const metadata = { title: 'Make revision pack' };
export const maxDuration = 60; // making the PDF and saving it to Drive

type Props = {
  params: Promise<{ id: string }>;
  searchParams: Promise<{ lesson?: string | string[]; n?: string; error?: string }>;
};
type Row = {
  area_no: number; lesson_id: string; lesson_code: string; lesson_name: string; available: number;
  question_id: string | null; question_version_id: string | null; source: string | null; text: string | null;
  answer_type: string | null; answer: { value?: string; units?: string; choices?: string[] } | null;
  marks: number | null; marking_notes: string | null; skill: string | null; difficulty: number | null;
};

// Step 2 of revision packs (Help/AI/08-revision-packs.md): the questions the database picked for the ticked areas,
// for the teacher to check before the PDF is made. Untick any question that needs a picture: the pack prints text only.
export default async function RevisionPackPreview({ params, searchParams }: Props) {
  await requireStaffOrTeacher();
  const { id } = await params;
  const sp = await searchParams;
  if (!UUID.test(id)) notFound();
  if (!(await canMakePacks())) redirect(`/students/${id}`);
  const lessons = [...new Set([sp.lesson ?? []].flat().filter((l) => UUID.test(l)))].slice(0, 10);
  const n = Math.min(Math.max(Number(sp.n) || 5, 1), 20);

  const supabase = await createClient();
  const { data: student } = await supabase.from('students').select('id, first_name, last_name').eq('id', id).maybeSingle();
  if (!student) notFound();
  const back = <Link href={`/students/${id}#practice`} className={ui.back}>← {student.first_name} {student.last_name}</Link>;
  if (!lessons.length) {
    return (<>{back}<h1 className={ui.title}>Make revision pack</h1>
      <p className={ui.empty}>No areas ticked. Go back and tick at least one area to practise.</p></>);
  }

  const { data, error } = await supabase.rpc('choose_revision_questions', { p_student: id, p_lessons: lessons, p_per_area: n });
  if (error) {
    return (<>{back}<h1 className={ui.title}>Make revision pack</h1>
      <p className={ui.alertError}>{error.code === 'PGRST202' ? 'Run AI/20261209000001_revision_packs.sql first.' : error.message}</p></>);
  }
  const areas: { no: number; lesson_id: string; name: string; code: string; available: number; rows: Row[] }[] = [];
  for (const r of (data ?? []) as Row[]) {
    let a = areas.find((x) => x.no === r.area_no);
    if (!a) areas.push(a = { no: r.area_no, lesson_id: r.lesson_id, name: r.lesson_name, code: r.lesson_code, available: r.available, rows: [] });
    if (r.question_version_id) a.rows.push(r);
  }
  const total = areas.reduce((s, a) => s + a.rows.length, 0);
  const today = formatDay(new Date().toISOString());

  return (
    <>
      {back}
      <div className={ui.header}>
        <div>
          <h1 className={ui.title}>Make revision pack</h1>
          <p className={ui.subtitle}>
            For {student.first_name}: {total} question{total === 1 ? '' : 's'} from the approved question bank that{' '}
            {student.first_name} hasn&apos;t seen, easiest first. Nothing is saved until you press Make the PDF.
          </p>
        </div>
      </div>
      {sp.error && <p className={ui.alertError}>{sp.error}</p>}
      <form action={makeRevisionPack} className={ui.form}>
        <input type="hidden" name="student" value={id} />
        <input type="hidden" name="back" value={`/students/${id}/revision-pack?${new URLSearchParams([...lessons.map((l) => ['lesson', l]), ['n', String(n)]])}`} />
        <section className={ui.card}>
          <label className={ui.field}>
            <span className={ui.label}>Title on the pack</span>
            <input name="title" className={ui.input} defaultValue={`Revision pack · ${today}`} maxLength={120} required />
          </label>
          <p className={ui.hint} style={{ marginTop: 8 }}>
            The pack prints the question text only. Untick any question that needs a picture, shape or number line to make sense.
            Questions someone has reported as a problem are left out until they are checked in the Question bank.
          </p>
        </section>
        {areas.map((a) => (
          <section key={a.no} className={ui.card}>
            <h2>{a.no}. {a.name}</h2>
            <p className={ui.hint}>
              {a.available === 0
                ? 'No unseen questions on this area\'s skills yet. Approve more worksheets that test them in the Question bank.'
                : a.available > a.rows.length
                  ? `Showing the ${a.rows.length} easiest of ${a.available} unseen questions.`
                  : `All ${a.available} unseen question${a.available === 1 ? '' : 's'} on this area's skills${a.available < n ? ` (you asked for ${n})` : ''}.`}
            </p>
            <ul className={ui.list}>
              {a.rows.map((q) => (
                <li key={q.question_version_id} style={{ justifyContent: 'flex-start', alignItems: 'flex-start' }}>
                  <input type="checkbox" name="q" value={`${a.lesson_id}:${q.question_version_id}`} defaultChecked
                    aria-label="Include this question" style={{ width: 17, height: 17, marginTop: 2, accentColor: 'var(--brand)', flex: 'none' }} />
                  <div style={{ flex: 1 }}>
                    <div style={{ whiteSpace: 'pre-wrap' }}>{q.text}</div>
                    {q.answer_type === 'multiple_choice' && (q.answer?.choices ?? []).length > 0 && (
                      <div className={ui.muted}>Options: {q.answer!.choices!.join(' · ')}</div>
                    )}
                    <div className={ui.stamp}>
                      {q.source} · {q.marks} mark{q.marks === 1 ? '' : 's'}
                      {q.difficulty ? ` · ${DIFFICULTY_LABELS[q.difficulty]}` : ''}{q.skill ? ` · ${q.skill}` : ''} · Answer:{' '}
                      {q.answer_type === 'working' ? (q.marking_notes ?? 'see working') : [q.answer?.value, q.answer?.units].filter(Boolean).join(' ')}
                    </div>
                  </div>
                </li>
              ))}
            </ul>
          </section>
        ))}
        <div className={ui.formActions}>
          {total > 0 && <PendingButton className={ui.primaryButton} pendingText="Making the PDF…">Make the PDF</PendingButton>}
          <Link href={`/students/${id}#practice`} className={ui.button}>Cancel</Link>
          {total > 0 && <span className={ui.muted}>Saves the pack, makes the PDF with an answer page and puts it in {student.first_name}&apos;s Drive folder.</span>}
        </div>
      </form>
    </>
  );
}
