import { Alerts } from '@/components/Alerts';
import { ConfirmButton } from '@/components/ConfirmButton';
import ui from '@/components/ui.module.css';
import { requireStaffOrTeacher } from '@/lib/auth';
import { yearLabel, YEARS } from '@/lib/options';
import { createClient } from '@/lib/supabase/server';
import { addSkill, retireSkill, startSkillList } from './actions';

export const metadata = { title: 'Skill list' };

type Props = { searchParams: Promise<{ subject?: string; year?: string; ok?: string; error?: string }> };
type Skill = { id: string; name: string; module: string | null; questions: number };
type Retired = { id: string; name: string; module: string | null };

const SCRIPT = 'supabase/migrations/AI/20261204000001_question_bank_skills.sql';
const NO_MODULE = 'Other skills';

// Skill list (AI plan stage 1 step 2, Help/AI/03-skill-list.md): the skills a question can be tagged with, for one
// subject and year group, grouped by Lesson library module. Admins and teachers of that subject and year group can
// change it; other staff see it read-only; teachers see only the subjects and years they teach (database rules).
export default async function SkillListPage({ searchParams }: Props) {
  const sp = await searchParams;
  const viewer = await requireStaffOrTeacher();
  const supabase = await createClient();

  // Year 5 Maths first (the only year in the Lesson library so far); a teacher starts on a subject and year they teach.
  const [{ data: subjects }, { data: taught }] = await Promise.all([
    supabase.from('subjects').select('id, name').order('name'),
    viewer.kind === 'teacher'
      ? supabase.from('batches').select('subject_id, year_group').is('closed_on', null).order('year_group').limit(1).maybeSingle()
      : Promise.resolve({ data: null }),
  ]);
  const subject = sp.subject || taught?.subject_id || (subjects?.some((s) => s.id === 'maths') ? 'maths' : subjects?.[0]?.id) || 'maths';
  const year = YEARS.includes(Number(sp.year)) ? Number(sp.year) : taught?.year_group ?? 5;
  const subjectName = subjects?.find((s) => s.id === subject)?.name ?? subject;

  const [listRes, retiredRes, canEditRes, lessonsRes] = await Promise.all([
    supabase.rpc('skill_list', { p_subject: subject, p_year: year }),
    supabase.from('skills').select('id, name, module').eq('subject_id', subject).eq('year_group', year).eq('active', false).order('name'),
    supabase.rpc('can_edit_skills', { p_subject: subject, p_year: year }),
    supabase.from('lessons').select('module').eq('subject_id', subject).eq('year_group', year).eq('active', true),
  ]);
  const notReady = listRes.error?.code === 'PGRST202';
  if (listRes.error && !notReady) console.error('skill_list failed:', listRes.error.message);
  const skills = (listRes.data ?? []) as Skill[];
  const retired = (retiredRes.data ?? []) as Retired[];
  const canEdit = canEditRes.data === true;
  const lessonCount = lessonsRes.data?.length ?? 0;
  const hasList = skills.length > 0 || retired.length > 0;

  // Modules in Lesson library order of first appearance, then any only on the list.
  const modules: string[] = [];
  for (const m of [...(lessonsRes.data ?? []).map((l) => l.module), ...skills.map((s) => s.module)]) {
    const name = m?.trim() || NO_MODULE;
    if (!modules.includes(name)) modules.push(name);
  }
  const groups = modules
    .map((m) => ({ module: m, skills: skills.filter((s) => (s.module?.trim() || NO_MODULE) === m) }))
    .filter((g) => g.skills.length);
  const tagged = skills.reduce((t, s) => t + Number(s.questions), 0);
  const hidden = (
    <>
      <input type="hidden" name="subject_id" value={subject} />
      <input type="hidden" name="year_group" value={year} />
    </>
  );

  return (
    <>
      <div className={ui.header}>
        <div>
          <h1 className={ui.title}>Skill list</h1>
          <p className={ui.subtitle}>
            The skills a question can be tagged with, for one subject and year group. Once a list exists, questions can
            only use skills from it, and the AI chooses only from it.
          </p>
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
      </div>
      <Alerts ok={sp.ok} problem={sp.error} />

      {notReady ? (
        <p className={`${ui.alert} ${ui.alertWarn}`}>Not set up yet: run <code>{SCRIPT}</code> in Supabase.</p>
      ) : !hasList ? (
        <section className={ui.card}>
          <h2>No skill list yet for {subjectName}, {yearLabel(year)}</h2>
          <p className={ui.hint}>
            Until there is a list, any skill can be typed on a question. Starting the list turns each Lesson library
            lesson name into a skill, grouped by its module ({lessonCount} lessons for {yearLabel(year)}). You can then add
            finer skills, such as &quot;partitioning numbers&quot;.
          </p>
          {canEdit && lessonCount > 0 && (
            <form action={startSkillList}>{hidden}<button className={ui.primaryButton}>Start from Lesson library</button></form>
          )}
          {canEdit && lessonCount === 0 && <p className={ui.muted}>Import this year&apos;s lesson plan in the Lesson library first, or add skills below.</p>}
          {!canEdit && <p className={ui.muted}>Only admins and teachers of {subjectName} {yearLabel(year)} can start the list.</p>}
        </section>
      ) : (
        <p className={ui.muted}>
          {skills.length} skills in {groups.length} modules · used {tagged} times on questions
          {!canEdit && ' · read only: only admins and teachers of this subject and year group can change it'}
        </p>
      )}

      {!notReady && canEdit && (
        <section className={ui.card} style={{ margin: '16px 0' }}>
          <h2>Add a skill</h2>
          <p className={ui.hint}>A short name for one thing a student can do, e.g. &quot;partitioning numbers&quot;. It is saved in lower case.</p>
          <form action={addSkill} className={ui.formActions}>
            {hidden}
            <label className={ui.field} style={{ flex: '2 1 260px' }}>
              <span className={ui.label}>Skill</span>
              <input name="name" required maxLength={80} className={ui.input} placeholder="partitioning numbers" />
            </label>
            <label className={ui.field} style={{ flex: '1 1 200px' }}>
              <span className={ui.label}>Module</span>
              <select name="module" className={ui.select} defaultValue={modules[0] === NO_MODULE ? '' : modules[0] ?? ''}>
                {modules.filter((m) => m !== NO_MODULE).map((m) => <option key={m} value={m}>{m}</option>)}
                <option value="">{NO_MODULE}</option>
              </select>
            </label>
            <button className={ui.primaryButton} style={{ alignSelf: 'flex-end' }}>Add skill</button>
          </form>
        </section>
      )}

      {groups.map((g) => (
        <section key={g.module} style={{ marginTop: 16 }}>
          <h2 style={{ fontSize: 16, margin: '0 0 8px' }}>
            {g.module} <span className={ui.muted} style={{ fontWeight: 400, fontSize: 13 }}>· {g.skills.length} skills</span>
          </h2>
          <div className={ui.tableWrap}>
            <table className={ui.table}>
              <thead><tr><th>Skill</th><th style={{ textAlign: 'right' }}>Questions</th>{canEdit && <th />}</tr></thead>
              <tbody>
                {g.skills.map((s) => (
                  <tr key={s.id}>
                    <td>{s.name}</td>
                    <td style={{ textAlign: 'right' }}>{s.questions}</td>
                    {canEdit && (
                      <td style={{ textAlign: 'right' }}>
                        <form action={retireSkill}>
                          {hidden}
                          <input type="hidden" name="skill_id" value={s.id} />
                          <ConfirmButton className={ui.dangerButton} message={`Retire "${s.name}"? It won't be offered for new questions. ${s.questions} questions already tagged keep the tag.`}>
                            Retire
                          </ConfirmButton>
                        </form>
                      </td>
                    )}
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </section>
      ))}

      {retired.length > 0 && (
        <details className={ui.card} style={{ marginTop: 16 }}>
          <summary><b>Retired skills ({retired.length})</b> <span className={ui.muted}>· no longer offered; tagged questions keep them</span></summary>
          <ul className={ui.list} style={{ marginTop: 8 }}>
            {retired.map((r) => (
              <li key={r.id}>
                <span>{r.name} <span className={ui.muted}>· {r.module || NO_MODULE}</span></span>
                {canEdit && (
                  <form action={addSkill}>
                    {hidden}
                    <input type="hidden" name="name" value={r.name} />
                    <input type="hidden" name="module" value={r.module ?? ''} />
                    <button className={ui.button}>Bring back</button>
                  </form>
                )}
              </li>
            ))}
          </ul>
        </details>
      )}
    </>
  );
}
