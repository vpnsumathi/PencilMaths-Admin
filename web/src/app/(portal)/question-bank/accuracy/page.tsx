import Link from 'next/link';
import ui from '@/components/ui.module.css';
import { addUp, aiQuestionsFromRaw, compareSheet, FIELD_LABELS, percent, type FieldName, type SheetAccuracy } from '@/lib/ai/accuracy';
import { ANSWER_TYPE_LABELS, type AnswerType } from '@/lib/ai/worksheetQuestions';
import { requireStaffOrTeacher } from '@/lib/auth';
import { yearLabel, YEARS } from '@/lib/options';
import { createClient } from '@/lib/supabase/server';
import { versionQuestions } from '../versionQuestions';

export const metadata = { title: 'AI accuracy' };

type Props = { searchParams: Promise<{ subject?: string; year?: string }> };
type Sheet = { lesson_homework_id: string; homework_code: string; lesson_name: string; approved_version_id: string };
type Read = { worksheet_version_id: string; model: string; prompt_version: string; raw: unknown; created_at: string };

const SHOWN: FieldName[] = ['answer', 'answer_type', 'marks', 'skill', 'extra_skills', 'difficulty', 'text'];

// AI accuracy (AI plan stage 1 step 3a, Help/AI/06-accuracy-and-search.md): for every approved worksheet that was read
// with AI, how much of what the AI wrote the teacher kept. Nothing to fill in: it compares the saved AI reading
// with the approved questions. Shows where to trust the AI and where to check harder.
export default async function AccuracyPage({ searchParams }: Props) {
  const sp = await searchParams;
  await requireStaffOrTeacher();
  const supabase = await createClient();
  const { data: subjects } = await supabase.from('subjects').select('id, name').order('name');
  const subject = sp.subject || (subjects?.some((s) => s.id === 'maths') ? 'maths' : subjects?.[0]?.id) || 'maths';
  const year = YEARS.includes(Number(sp.year)) ? Number(sp.year) : 5;

  const { data: sheetRows } = await supabase.from('worksheet_status')
    .select('lesson_homework_id, homework_code, lesson_name, approved_version_id')
    .eq('subject_id', subject).eq('year_group', year).not('approved_version_id', 'is', null)
    .order('term').order('position').order('slot');
  const sheets = (sheetRows ?? []) as Sheet[];
  const versionIds = sheets.map((s) => s.approved_version_id);

  const [{ data: readRows }, byVersion] = await Promise.all([
    versionIds.length
      ? supabase.from('worksheet_ai_reads').select('worksheet_version_id, model, prompt_version, raw, created_at')
          .eq('status', 'ok').in('worksheet_version_id', versionIds).order('created_at', { ascending: false })
      : Promise.resolve({ data: [] as Read[] }),
    versionQuestions(supabase, versionIds),
  ]);
  // The newest AI reading saved into each approved version.
  const readOf = new Map<string, Read>();
  for (const r of (readRows ?? []) as Read[]) if (!readOf.has(r.worksheet_version_id)) readOf.set(r.worksheet_version_id, r);

  const results: { sheet: Sheet; read: Read; acc: SheetAccuracy }[] = [];
  for (const s of sheets) {
    const read = readOf.get(s.approved_version_id);
    if (!read) continue;
    results.push({ sheet: s, read, acc: compareSheet(aiQuestionsFromRaw(read.raw), byVersion.get(s.approved_version_id) ?? []) });
  }
  const total = addUp(results.map((r) => r.acc));
  const byHand = sheets.length - results.length;

  return (
    <>
      <Link href={`/question-bank?${new URLSearchParams({ subject, year: String(year) })}`} className={ui.back}>← Question bank</Link>
      <div className={ui.header}>
        <div>
          <h1 className={ui.title}>AI accuracy</h1>
          <p className={ui.subtitle}>
            For each approved worksheet read with AI: how much of what the AI wrote you kept. Answers count as right when
            you kept the AI&apos;s answer or one of the forms it said to accept.
          </p>
        </div>
      </div>

      <form className={ui.filters}>
        <select name="subject" defaultValue={subject} className={ui.select} aria-label="Subject">
          {(subjects ?? []).map((s) => <option key={s.id} value={s.id}>{s.name}</option>)}
        </select>
        <select name="year" defaultValue={year} className={ui.select} aria-label="Year group">
          {YEARS.map((y) => <option key={y} value={y}>{yearLabel(y)}</option>)}
        </select>
        <button className={ui.button}>Show</button>
      </form>

      {results.length === 0 ? (
        <p className={ui.empty}>No approved worksheets read with AI yet{byHand ? ` (${byHand} approved worksheets were typed by hand)` : ''}.</p>
      ) : (
        <>
          <section className={ui.card}>
            <h2>All {results.length} worksheets{byHand ? ` (${byHand} typed by hand are left out)` : ''}</h2>
            <p>
              The AI wrote {total.found} questions; {total.approved} were approved.
              {total.missing > 0 && <> {total.missing} approved questions were missing from the AI&apos;s list.</>}
              {total.extra > 0 && <> {total.extra} of the AI&apos;s questions were removed.</>}
            </p>
            <div className={ui.tableWrap}>
              <table className={ui.table}>
                <thead><tr><th>What the AI wrote</th><th>Kept</th><th>Right</th></tr></thead>
                <tbody>
                  {SHOWN.map((f) => (
                    <tr key={f}><td>{FIELD_LABELS[f]}</td><td>{total.fields[f].right} of {total.fields[f].of}</td><td>{percent(total.fields[f])}</td></tr>
                  ))}
                </tbody>
              </table>
            </div>
            <h2>Answers by question type</h2>
            <div className={ui.tableWrap}>
              <table className={ui.table}>
                <thead><tr><th>Type</th><th>Right</th><th></th></tr></thead>
                <tbody>
                  {(Object.entries(total.answersByType) as [AnswerType, { right: number; of: number }][]).map(([t, x]) => (
                    <tr key={t}><td>{ANSWER_TYPE_LABELS[t]}</td><td>{x.right} of {x.of}</td><td>{percent(x)}</td></tr>
                  ))}
                </tbody>
              </table>
            </div>
          </section>

          <section className={ui.card}>
            <h2>Each worksheet</h2>
            <div className={ui.tableWrap}>
              <table className={ui.table}>
                <thead><tr><th>Worksheet</th><th>Answers right</th><th>Main skill kept</th><th>What you changed</th><th>Read by</th></tr></thead>
                <tbody>
                  {results.map(({ sheet, read, acc }) => {
                    const changes = acc.questions.filter((q) => q.status !== 'kept');
                    return (
                      <tr key={sheet.lesson_homework_id}>
                        <td><Link href={`/question-bank/${sheet.lesson_homework_id}`} className={ui.link}>{sheet.homework_code}</Link><br /><span className={ui.muted}>{sheet.lesson_name}</span></td>
                        <td>{acc.fields.answer.right} of {acc.fields.answer.of}</td>
                        <td>{acc.fields.skill.right} of {acc.fields.skill.of}</td>
                        <td>
                          {changes.length === 0 ? <span className={ui.muted}>Nothing</span> : changes.map((q) => (
                            <div key={q.label}>
                              <strong>{q.label}</strong>{' '}
                              {q.status === 'missing' ? 'added by you (the AI missed it)'
                                : q.status === 'extra' ? 'removed (not a real question)'
                                : q.changed.map((f) => FIELD_LABELS[f].toLowerCase()).join(', ')}
                              {q.ai !== undefined && <span className={ui.muted}> (AI: {q.ai || '–'} → {q.approved || '–'})</span>}
                            </div>
                          ))}
                        </td>
                        <td className={ui.muted}>{read.model}<br />{read.prompt_version}</td>
                      </tr>
                    );
                  })}
                </tbody>
              </table>
            </div>
          </section>
        </>
      )}
    </>
  );
}
