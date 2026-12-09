import Link from 'next/link';
import ui from '@/components/ui.module.css';
import { ANSWER_TYPE_LABELS, DIFFICULTY_LABELS, type AnswerType } from '@/lib/ai/worksheetQuestions';
import { requireStaffOrTeacher } from '@/lib/auth';
import { yearLabel, YEARS } from '@/lib/options';
import { createClient } from '@/lib/supabase/server';

export const metadata = { title: 'Search the question bank' };

type Props = { searchParams: Promise<{ subject?: string; year?: string; q?: string; skill?: string; difficulty?: string; top?: string }> };
type Hit = {
  question_id: string; label: string; text: string; skill: string | null; difficulty: number | null; marks: number;
  answer_type: AnswerType; homework_code: string; lesson_code: string; lesson_name: string; rank: number;
};

// Search the question bank (AI plan stage 1 step 3b, Help/AI/06-accuracy-and-search.md). Plain keyword search
// (search_questions_keyword): the baseline. Only approved questions whose PDF hasn't changed are found, and teachers
// only find questions for the subjects and years they teach. Answers are not shown here.
export default async function SearchPage({ searchParams }: Props) {
  const sp = await searchParams;
  await requireStaffOrTeacher();
  const supabase = await createClient();
  const { data: subjects } = await supabase.from('subjects').select('id, name').order('name');
  const subject = sp.subject || (subjects?.some((s) => s.id === 'maths') ? 'maths' : subjects?.[0]?.id) || 'maths';
  const year = YEARS.includes(Number(sp.year)) ? Number(sp.year) : 5;
  const query = (sp.q ?? '').trim();
  const skill = (sp.skill ?? '').trim();
  const difficulty = [1, 2, 3].includes(Number(sp.difficulty)) ? Number(sp.difficulty) : null;
  const top = sp.top === '20' ? 20 : 5;
  const searched = Boolean(query || skill || difficulty);

  const [{ data: skillRows }, result] = await Promise.all([
    supabase.rpc('skill_list', { p_subject: subject, p_year: year }),
    searched
      ? supabase.rpc('search_questions_keyword', {
          p_query: query, p_subject: subject, p_year: year, p_skill: skill || null, p_difficulty: difficulty, p_limit: top,
        })
      : Promise.resolve({ data: [] as Hit[], error: null }),
  ]);
  if (result.error) console.error('search_questions_keyword failed:', result.error.message);
  const hits = (result.data ?? []) as Hit[];
  const skills = ((skillRows ?? []) as { name: string }[]).map((s) => s.name);

  return (
    <>
      <Link href={`/question-bank?${new URLSearchParams({ subject, year: String(year) })}`} className={ui.back}>← Question bank</Link>
      <div className={ui.header}>
        <div>
          <h1 className={ui.title}>Search the question bank</h1>
          <p className={ui.subtitle}>
            Finds approved questions by their words, lesson and module. Try: <code>rounding</code>, <code>&quot;place value&quot;</code>,
            {' '}<code>negative or minus</code>, <code>fractions -decimals</code>.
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
        <input name="q" defaultValue={query} className={ui.input} placeholder="Search words" aria-label="Search words" />
        <select name="skill" defaultValue={skill} className={ui.select} aria-label="Skill">
          <option value="">Any skill</option>
          {skills.map((s) => <option key={s} value={s}>{s}</option>)}
        </select>
        <select name="difficulty" defaultValue={difficulty ?? ''} className={ui.select} aria-label="Difficulty">
          <option value="">Any difficulty</option>
          {[1, 2, 3].map((d) => <option key={d} value={d}>{DIFFICULTY_LABELS[d]}</option>)}
        </select>
        <select name="top" defaultValue={String(top)} className={ui.select} aria-label="How many">
          <option value="5">Top 5</option>
          <option value="20">Top 20</option>
        </select>
        <button className={ui.primaryButton}>Search</button>
      </form>

      {result.error && <p className={`${ui.alert} ${ui.alertError}`}>The search failed. {result.error.message}</p>}
      {!searched ? <p className={ui.empty}>Type some words, or choose a skill.</p>
        : hits.length === 0 ? <p className={ui.empty}>No approved questions match.</p> : (
        <div className={ui.tableWrap}>
          <table className={ui.table}>
            <thead><tr><th>#</th><th>Question</th><th>Worksheet</th><th>Skill</th><th>Type</th><th>Score</th></tr></thead>
            <tbody>
              {hits.map((h, i) => (
                <tr key={h.question_id}>
                  <td>{i + 1}</td>
                  <td><strong>{h.label}.</strong> {h.text}</td>
                  <td>
                    {h.homework_code}<br /><span className={ui.muted}>{h.lesson_code} · {h.lesson_name}</span>
                  </td>
                  <td>{h.skill ?? '–'}{h.difficulty && <><br /><span className={ui.muted}>{DIFFICULTY_LABELS[h.difficulty]}</span></>}</td>
                  <td>{ANSWER_TYPE_LABELS[h.answer_type] ?? h.answer_type} · {h.marks} {h.marks === 1 ? 'mark' : 'marks'}</td>
                  <td className={ui.muted}>{h.rank.toFixed(2)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </>
  );
}
