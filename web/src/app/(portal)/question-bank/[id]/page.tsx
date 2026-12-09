import Link from 'next/link';
import { notFound } from 'next/navigation';
import { Alerts } from '@/components/Alerts';
import ui from '@/components/ui.module.css';
import { MAX_BUILD } from '@/lib/ai/readWorksheet';
import { ANSWER_TYPE_LABELS, DIFFICULTY_LABELS, MAX_EXTRA_QUESTIONS, type DraftQuestion } from '@/lib/ai/worksheetQuestions';
import { requireStaffOrTeacher } from '@/lib/auth';
import { UUID, yearLabel } from '@/lib/options';
import { activeReports, byQuestion, type QuestionReport } from '@/lib/questionReports';
import { createClient } from '@/lib/supabase/server';
import { startDraft } from '../actions';
import { BuildWithAI } from '../BuildWithAI';
import { PdfPages } from '../PdfPages';
import { QuestionEditor } from '../QuestionEditor';
import { ReadWithAI } from '../ReadWithAI';
import { ReportBadge, ReportedProblems, ReportQuestion } from '../Reports';
import { versionQuestions } from '../versionQuestions';
import styles from '../question-bank.module.css';

export const metadata = { title: 'Worksheet review' };
// "Read with AI" waits for the AI to read the whole PDF (usually 20 to 60 seconds; the AI call gives up at 110).
// On Vercel, 120 needs Fluid compute (on by default for newer projects); without it the limit is 60.
export const maxDuration = 120;

type Props = { params: Promise<{ id: string }>; searchParams: Promise<{ ok?: string; error?: string }> };
type Sheet = {
  lesson_homework_id: string; homework_code: string; slot: number; drive_file_id: string | null; file_name: string | null;
  lesson_id: string; lesson_code: string; lesson_name: string; subject_id: string; year_group: number; term: number;
  approved_version_id: string | null; approved_version_no: number | null; approved_at: string | null; pdf_changed: boolean;
  approved_questions: number; approved_total_marks: number;
  draft_version_id: string | null; draft_version_no: number | null; draft_questions: number;
  // Extra practice (AI), from AI/20261210000001_extra_practice.sql; missing before that script has run.
  extra_approved_version_id?: string | null; extra_approved_version_no?: number | null; extra_approved_at?: string | null;
  extra_approved_questions?: number; extra_draft_version_id?: string | null; extra_draft_version_no?: number | null;
  extra_draft_questions?: number;
};
const SHEET_COLUMNS = 'lesson_homework_id, homework_code, slot, drive_file_id, file_name, lesson_id, lesson_code, lesson_name, subject_id, year_group, term, approved_version_id, approved_version_no, approved_at, pdf_changed, approved_questions, approved_total_marks, draft_version_id, draft_version_no, draft_questions';
const EXTRA_COLUMNS = 'extra_approved_version_id, extra_approved_version_no, extra_approved_at, extra_approved_questions, extra_draft_version_id, extra_draft_version_no, extra_draft_questions';
type AiRead = { status: string; model: string; questions: number; seconds: number | null; error: string | null; created_at: string };

const when = (iso: string) => new Date(iso).toLocaleString('en-GB', {
  timeZone: 'Europe/London', day: 'numeric', month: 'short', hour: 'numeric', minute: '2-digit', hour12: true,
});

// reportFor (approved questions only, once the reports script has run): the worksheet id, to show each question's
// reports and a "Problem with this question?" form (Help/AI/11).
function ReadOnlyQuestions({ questions, reports, reportFor }: {
  questions: DraftQuestion[]; reports?: Map<string, QuestionReport[]>; reportFor?: string;
}) {
  return (
    <div>
      {questions.map((q) => (
        <div key={q.question_id ?? q.label} className={styles.readQuestion}>
          <strong>{q.label}.</strong> {q.text}
          {q.question_id && reports?.has(q.question_id) && <> <ReportBadge reports={reports.get(q.question_id)} /></>}
          <div className={ui.muted}>
            {ANSWER_TYPE_LABELS[q.answer_type]}: {q.answer_type === 'working' ? q.marking_notes : q.answer.value}
            {q.answer.units ? ` ${q.answer.units}` : ''}
            {q.accepted_forms.length > 0 && <> (also {q.accepted_forms.join(', ')})</>}
            {' · '}{q.marks} {q.marks === 1 ? 'mark' : 'marks'}
            {q.skill && <> · {[q.skill, ...q.extra_skills].join(' + ')}</>}
            {q.difficulty && <> · {DIFFICULTY_LABELS[q.difficulty]}</>}
          </div>
          {reportFor && q.question_id && <ReportQuestion questionId={q.question_id} homeworkId={reportFor} />}
        </div>
      ))}
    </div>
  );
}

// Worksheet review (AI plan stage 1 step 2c, Help/AI/05-worksheet-review.md): the worksheet PDF beside its
// questions. Admins and teachers of that subject and year group can read it with AI, check and change the
// questions, and approve them; other staff can only look.
export default async function WorksheetReviewPage({ params, searchParams }: Props) {
  const { id } = await params;
  const { ok, error: problem } = await searchParams;
  if (!UUID.test(id)) notFound();
  await requireStaffOrTeacher();
  const supabase = await createClient();
  let { data, error } = await supabase.from('worksheet_status').select(`${SHEET_COLUMNS}, ${EXTRA_COLUMNS}`)
    .eq('lesson_homework_id', id).maybeSingle();
  const extraReady = error?.code !== '42703'; // before the extra practice script has run: the page works without it
  if (!extraReady) ({ data, error } = await supabase.from('worksheet_status').select(SHEET_COLUMNS).eq('lesson_homework_id', id).maybeSingle());
  const sheet = data as Sheet | null;
  if (!sheet) notFound();
  const aiLog = (purpose: string) => {
    const q = supabase.from('worksheet_ai_reads').select('status, model, questions, seconds, error, created_at').eq('lesson_homework_id', id);
    return (extraReady ? q.eq('purpose', purpose) : q).order('created_at', { ascending: false }).limit(1).maybeSingle();
  };

  const [{ data: canEdit }, { data: subject }, { data: skillRows }, { data: lastRead }, { data: lastBuild }, byVersion, reported] = await Promise.all([
    supabase.rpc('can_review_worksheet', { p_lesson_homework: id }),
    supabase.from('subjects').select('name').eq('id', sheet.subject_id).maybeSingle(),
    supabase.rpc('skill_list', { p_subject: sheet.subject_id, p_year: sheet.year_group }),
    aiLog('read'),
    extraReady ? aiLog('build') : Promise.resolve({ data: null }),
    versionQuestions(supabase, [sheet.draft_version_id, sheet.approved_version_id, sheet.extra_draft_version_id ?? null,
      sheet.extra_approved_version_id ?? null]),
    activeReports(supabase, { homeworkId: id }),
  ]);
  const reports = byQuestion(reported.reports);
  const reportFor = reported.ready ? id : undefined; // nothing about reports before AI/20261213000001 has run
  const draft = (sheet.draft_version_id && byVersion.get(sheet.draft_version_id)) || [];
  const approved = (sheet.approved_version_id && byVersion.get(sheet.approved_version_id)) || [];
  const skills = ((skillRows ?? []) as { name: string }[]).map((s) => s.name);
  const read = lastRead as AiRead | null;
  const build = lastBuild as AiRead | null;
  const extraDraft = (sheet.extra_draft_version_id && byVersion.get(sheet.extra_draft_version_id)) || [];
  const extraApproved = (sheet.extra_approved_version_id && byVersion.get(sheet.extra_approved_version_id)) || [];
  const extraCount = sheet.extra_draft_version_id ? extraDraft.length : extraApproved.length;
  const buildOptions = [5, 10, MAX_BUILD].filter((n, i, a) => a.indexOf(n) === i && n <= MAX_EXTRA_QUESTIONS - extraCount);
  // Why Build with AI can't be used yet, if it can't.
  const buildBlocked = !extraReady ? 'Build with AI needs supabase/migrations/AI/20261210000001_extra_practice.sql to be run first.'
    : !sheet.approved_version_id ? 'Build with AI: approve this worksheet\'s own questions first. The AI uses them as examples.'
    : sheet.pdf_changed ? 'Build with AI: the PDF has changed since approval. Check and approve the questions again first.'
    : !buildOptions.length ? `Extra practice is full (${MAX_EXTRA_QUESTIONS} questions).`
    : null;
  const aiReady = Boolean(process.env.GEMINI_API_KEY);
  const listLink = `/question-bank?${new URLSearchParams({ subject: sheet.subject_id, year: String(sheet.year_group) })}`;
  const skillsLink = `/question-bank/skills?${new URLSearchParams({ subject: sheet.subject_id, year: String(sheet.year_group) })}`;
  const pdfUrl = sheet.drive_file_id ? `/question-bank/${id}/pdf?${new URLSearchParams({ file: sheet.drive_file_id })}` : null;

  return (
    <>
      <Link href={listLink} className={ui.back}>← Question bank</Link>
      <div className={ui.header}>
        <div>
          <h1 className={ui.title}>{sheet.homework_code} · Hw-{sheet.slot}</h1>
          <p className={ui.subtitle}>
            {sheet.lesson_code} · {sheet.lesson_name} · {subject?.name ?? sheet.subject_id} {yearLabel(sheet.year_group)} · Term {sheet.term}
          </p>
        </div>
        <Link href={skillsLink} className={ui.button}>Skill list ({skills.length})</Link>
      </div>
      <Alerts ok={ok} problem={problem} />

      {!pdfUrl ? (
        <p className={`${ui.alert} ${ui.alertWarn}`}>This worksheet has no PDF yet. Upload it in the Lesson library first.</p>
      ) : (
        <div className={styles.review}>
          <div className={`${ui.card} ${styles.pdf}`}>
            <PdfPages url={pdfUrl} title={sheet.file_name ?? `${sheet.homework_code}.pdf`} />
          </div>

          <div className={styles.side}>
            <section className={ui.card}>
              <h2>Where it is up to</h2>
              {sheet.approved_version_id ? (
                <p>
                  <span className={`${ui.badge} ${sheet.pdf_changed ? ui.badgeWarn : ui.badgeOk}`}>
                    {sheet.pdf_changed ? 'PDF changed since approval' : 'Approved'}
                  </span>{' '}
                  Version {sheet.approved_version_no}: {sheet.approved_questions} questions, {sheet.approved_total_marks} marks
                  {sheet.approved_at && <span className={ui.muted}> · {when(sheet.approved_at)}</span>}
                </p>
              ) : <p className={ui.muted}>Not approved yet.</p>}
              {sheet.draft_version_id && <p>Draft version {sheet.draft_version_no}: {sheet.draft_questions} questions, not approved.</p>}
              {read && (
                <p className={ui.muted}>
                  Last AI read {when(read.created_at)}: {read.status === 'ok' ? `${read.questions} questions` : read.error ?? read.status}
                  {' · '}{read.model}{read.seconds != null && `, ${read.seconds} s`}
                </p>
              )}
              {extraReady && (sheet.extra_approved_version_id || sheet.extra_draft_version_id) && (
                <p>
                  <span className={`${ui.badge} ${ui.badgeBrand}`}>Extra practice (AI)</span>{' '}
                  {sheet.extra_approved_version_id
                    ? <>Version {sheet.extra_approved_version_no}: {sheet.extra_approved_questions} questions approved</>
                    : 'Not approved yet'}
                  {sheet.extra_draft_version_id && <>; draft version {sheet.extra_draft_version_no}: {sheet.extra_draft_questions} questions</>}
                </p>
              )}
              {build && (
                <p className={ui.muted}>
                  Last AI build {when(build.created_at)}: {build.status === 'ok' ? `${build.questions} questions` : build.error ?? build.status}
                  {' · '}{build.model}{build.seconds != null && `, ${build.seconds} s`}
                </p>
              )}
              {skills.length === 0 && (
                <p className={`${ui.alert} ${ui.alertWarn}`}>
                  This subject and year has no skill list yet, so the AI will make up skill names. <Link href={skillsLink} className={ui.link}>Start the skill list</Link> first.
                </p>
              )}

              {canEdit ? (
                <>
                  {!aiReady && (
                    <p className={`${ui.alert} ${ui.alertWarn}`}>Read with AI is not set up: add GEMINI_API_KEY to the app settings.</p>
                  )}
                  {aiReady && <ReadWithAI homeworkId={id} draftQuestions={sheet.draft_version_id ? sheet.draft_questions : 0} />}
                  {!sheet.draft_version_id && (
                    <form action={startDraft} className={ui.formActions}>
                      <input type="hidden" name="homework_id" value={id} />
                      <button className={ui.button}>{sheet.approved_version_id ? 'Start a new version by hand' : 'Type the questions by hand'}</button>
                    </form>
                  )}
                  <p className={ui.hint}>
                    The AI only sees the blank worksheet. It works out the answers itself, so check every one against the PDF before approving.
                  </p>
                  {aiReady && (buildBlocked
                    ? <p className={ui.hint}>{buildBlocked}</p>
                    : (
                      <>
                        <BuildWithAI homeworkId={id} options={buildOptions} />
                        <p className={ui.hint}>
                          Build with AI writes new practice questions like this worksheet&apos;s, into a separate Extra practice (AI)
                          set that is not on the PDF. Revision packs can use them once approved. Check every answer.
                        </p>
                      </>
                    ))}
                </>
              ) : (
                <p className={ui.muted}>Only admins and teachers of {yearLabel(sheet.year_group)} {subject?.name ?? ''} can change this worksheet.</p>
              )}
            </section>

            <ReportedProblems reports={reported.reports} homeworkId={id} canEdit={Boolean(canEdit)} />

            {sheet.draft_version_id && canEdit ? (
              <section className={ui.card}>
                <h2>Draft (version {sheet.draft_version_no})</h2>
                <QuestionEditor key={`${sheet.draft_version_id}-${draft.length}-${ok ?? ''}`} homeworkId={id}
                  versionId={sheet.draft_version_id} driveFileId={sheet.drive_file_id} initial={draft} skills={skills} />
              </section>
            ) : sheet.draft_version_id ? (
              <section className={ui.card}>
                <h2>Draft (version {sheet.draft_version_no})</h2>
                {draft.length ? <ReadOnlyQuestions questions={draft} /> : <p className={ui.empty}>No questions yet.</p>}
              </section>
            ) : null}

            {approved.length > 0 && (
              <section className={ui.card}>
                <h2>Approved questions (version {sheet.approved_version_no})</h2>
                <ReadOnlyQuestions questions={approved} reports={reports} reportFor={reportFor} />
              </section>
            )}

            {sheet.extra_draft_version_id && (
              <section className={ui.card}>
                <h2>Extra practice (AI): draft (version {sheet.extra_draft_version_no})</h2>
                <p className={ui.hint}>Written by AI, not on the worksheet PDF. Check each question and answer, change or remove any, then approve.</p>
                {canEdit
                  ? <QuestionEditor key={`${sheet.extra_draft_version_id}-${extraDraft.length}-${ok ?? ''}`} homeworkId={id}
                      versionId={sheet.extra_draft_version_id} driveFileId={sheet.drive_file_id} initial={extraDraft} skills={skills} />
                  : extraDraft.length ? <ReadOnlyQuestions questions={extraDraft} /> : <p className={ui.empty}>No questions yet.</p>}
              </section>
            )}

            {extraApproved.length > 0 && (
              <section className={ui.card}>
                <h2>Extra practice (AI): approved (version {sheet.extra_approved_version_no})</h2>
                <ReadOnlyQuestions questions={extraApproved} reports={reports} reportFor={reportFor} />
                {canEdit && !sheet.extra_draft_version_id && (
                  <form action={startDraft} className={ui.formActions}>
                    <input type="hidden" name="homework_id" value={id} />
                    <input type="hidden" name="kind" value="extra" />
                    <button className={ui.button}>Change extra practice</button>
                  </form>
                )}
              </section>
            )}
          </div>
        </div>
      )}
    </>
  );
}
