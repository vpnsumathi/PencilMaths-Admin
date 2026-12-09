import Link from 'next/link';
import { notFound, redirect } from 'next/navigation';
import { ConfirmButton } from '@/components/ConfirmButton';
import { PendingButton } from '@/components/PendingButton';
import ui from '@/components/ui.module.css';
import { requireStaffOrTeacher } from '@/lib/auth';
import { formatDay } from '@/lib/format';
import { UUID } from '@/lib/options';
import { activeReports, byQuestion } from '@/lib/questionReports';
import { canMakePacks } from '@/lib/revisionPack/access';
import { answerText } from '@/lib/revisionPack/pdf';
import { loadPack } from '@/lib/revisionPack/packs';
import { createClient } from '@/lib/supabase/server';
import { ReportBadge, ReportLines, ReportQuestion } from '@/app/(portal)/question-bank/Reports';
import { deleteRevisionPack, savePackTips, saveRevisionPackToDrive, setPackAnswers, writeTipsWithAI } from '../actions';

export const metadata = { title: 'Revision pack' };
export const maxDuration = 60; // Save to Drive

type Props = {
  params: Promise<{ id: string; pack: string }>;
  searchParams: Promise<{
    ok?: string; drive?: string; answers?: string; error?: string; tips?: string; tips_error?: string; dropped?: string; reported?: string;
  }>;
};

// A saved revision pack (Help/AI/08-revision-packs.md): download, open in Drive, and the questions it holds.
export default async function RevisionPackPage({ params, searchParams }: Props) {
  await requireStaffOrTeacher();
  const { id, pack: packId } = await params;
  const { ok, drive, answers, error, tips: tipsDone, tips_error: tipsError, dropped, reported: justReported } = await searchParams;
  if (!UUID.test(id) || !UUID.test(packId)) notFound();
  if (!(await canMakePacks())) redirect(`/students/${id}`);
  const supabase = await createClient();
  const loaded = await loadPack(supabase, packId, id);
  if (!loaded) notFound();
  const { pack, areas, info, student, tips, tipsReady } = loaded;
  // Open or kept-out reports on this pack's questions (Help/AI/11); ready = false before that script has run.
  const questionIds = [...new Set(areas.flatMap((a) => a.rows.map((r) => r.question_id)).filter((q): q is string => !!q))];
  const reported = await activeReports(supabase, { questionIds });
  const reports = byQuestion(reported.reports);
  let n = 0;
  // answers_shown_at is undefined (not null) before the student packs script has run: then the switch is hidden.
  const studentScript = pack.answers_shown_at !== undefined;

  return (
    <>
      <Link href={`/students/${id}#practice`} className={ui.back}>← {student?.first_name} {student?.last_name}</Link>
      <div className={ui.header}>
        <div>
          <h1 className={ui.title}>{pack.title}</h1>
          <p className={ui.subtitle}>For {info.forName} · {info.subtitle} · {areas.reduce((s, a) => s + a.rows.length, 0)} questions</p>
        </div>
        <div className={ui.formActions}>
          <a href={`/students/${id}/revision-pack/${packId}/pdf`} className={ui.primaryButton}>Download PDF</a>
          {pack.drive_url
            ? <a href={pack.drive_url} target="_blank" rel="noreferrer" className={ui.secondaryButton}>Open in Drive</a>
            : (
              <form action={saveRevisionPackToDrive}>
                <input type="hidden" name="student" value={id} />
                <input type="hidden" name="pack" value={packId} />
                <PendingButton className={ui.secondaryButton} pendingText="Saving to Drive…">Save to Drive</PendingButton>
              </form>
            )}
        </div>
      </div>
      {ok && <p className={ui.alertOk}>Revision pack made and saved in {info.forName}&apos;s Drive folder (Revision packs).</p>}
      {error && <p className={ui.alertError}>{error}</p>}
      {answers === 'shown' && <p className={ui.alertOk}>{info.forName} can now download the answers.</p>}
      {answers === 'hidden' && <p className={ui.alertOk}>The answers are hidden from {info.forName} again.</p>}
      {justReported && (
        <p className={ui.alertOk}>
          Reported. The question won&apos;t go into new revision packs until it is checked on its worksheet in the Question bank.
          This pack is not changed, so tell {info.forName} if the answer was wrong.
        </p>
      )}
      {studentScript && (
        <section className={ui.card} style={{ marginBottom: 16, maxWidth: 900 }}>
          <h2>In {info.forName}&apos;s login</h2>
          <p>
            {info.forName} can download the questions from their home page.{' '}
            {pack.answers_shown_at
              ? <>Answers shown since {formatDay(pack.answers_shown_at)}.</>
              : <>The answers are hidden until you show them.</>}
            {' '}{pack.done_at ? <strong>Marked as done on {formatDay(pack.done_at)}.</strong> : 'Not marked as done yet.'}
          </p>
          <div className={ui.formActions}>
            <form action={setPackAnswers}>
              <input type="hidden" name="student" value={id} />
              <input type="hidden" name="pack" value={packId} />
              <input type="hidden" name="show" value={pack.answers_shown_at ? '0' : '1'} />
              <PendingButton className={pack.answers_shown_at ? ui.secondaryButton : ui.primaryButton} pendingText="Saving…">
                {pack.answers_shown_at ? 'Hide answers from student' : 'Show answers to student'}
              </PendingButton>
            </form>
            <form action={deleteRevisionPack}>
              <input type="hidden" name="student" value={id} />
              <input type="hidden" name="pack" value={packId} />
              <ConfirmButton className={ui.dangerButton}
                message={`Delete this revision pack? ${info.forName} will no longer see it, its PDF goes to the Drive bin, and its questions can be picked again.`}>
                Delete pack
              </ConfirmButton>
            </form>
          </div>
        </section>
      )}
      {tipsReady && (
        <section id="tips" className={ui.card} style={{ marginBottom: 16, maxWidth: 900 }}>
          <h2>Tips for each area</h2>
          <p className={ui.hint}>
            A short tip printed at the top of each area, for {info.forName}. Only tips ticked &quot;Show to student&quot; are printed.
            Write tips with AI sends the subject, year, area names and questions, never {info.forName}&apos;s name, marks, work or answers.
          </p>
          {tipsError && <p className={ui.alertError}>{tipsError}</p>}
          {tipsDone === 'written' && (
            <p className={ui.alertOk}>
              The AI wrote tips as drafts. Check each one, tick Show to student, then Save tips.
              {dropped && <> No tip was kept for area {dropped.split(',').join(', ')}: it was too long or gave an answer away. Write one by hand, or try again.</>}
            </p>
          )}
          {tipsDone === 'saved' && <p className={ui.alertOk}>Tips saved.{pack.drive_file_id && !drive ? ' The Drive PDF now matches.' : ''}</p>}
          <form action={savePackTips}>
            <input type="hidden" name="student" value={id} />
            <input type="hidden" name="pack" value={packId} />
            {areas.map((a) => {
              const t = tips.find((x) => x.area_no === a.no);
              return (
                <div key={a.no} style={{ marginBottom: 12 }}>
                  <label htmlFor={`tip_${a.no}`}><strong>{a.no}. {a.name}</strong>
                    {t && !t.approved && t.source === 'ai' && <span className={ui.muted}> · written by AI, check it</span>}
                  </label>
                  <textarea id={`tip_${a.no}`} name={`tip_${a.no}`} defaultValue={t?.tip ?? ''} maxLength={300} rows={2}
                    style={{ display: 'block', width: '100%', marginTop: 4 }} placeholder="No tip for this area" />
                  <label style={{ display: 'inline-flex', gap: 6, marginTop: 4 }}>
                    <input type="checkbox" name={`approved_${a.no}`} defaultChecked={t?.approved ?? false} /> Show to student
                  </label>
                </div>
              );
            })}
            <PendingButton className={ui.primaryButton} pendingText="Saving tips…">Save tips</PendingButton>
          </form>
          <form action={writeTipsWithAI} style={{ marginTop: 10 }}>
            <input type="hidden" name="student" value={id} />
            <input type="hidden" name="pack" value={packId} />
            <PendingButton className={ui.secondaryButton} pendingText="Writing tips… (about 10 seconds)">Write tips with AI</PendingButton>
            <span className={ui.muted}> For areas without a ticked tip. Takes about 10 seconds; save your own changes first.</span>
          </form>
        </section>
      )}
      {drive && <p className={ui.alertWarn}>The pack is saved, but it could not be put in Drive: {drive}. Use Download PDF, or try Save to Drive again.</p>}
      {areas.map((a) => (
        <section key={a.no} className={ui.card} style={{ marginBottom: 16, maxWidth: 900 }}>
          <h2>{a.no}. {a.name}</h2>
          {a.tip && <p className={ui.hint}>Tip: {a.tip}</p>}
          <ul className={ui.list}>
            {a.rows.map((q, i) => {
              n += 1;
              return (
                <li key={q.position} style={{ justifyContent: 'flex-start', alignItems: 'flex-start' }}>
                  <strong style={{ minWidth: 28 }}>{n})</strong>
                  <div style={{ flex: 1 }}>
                    <div style={{ whiteSpace: 'pre-wrap' }}>{q.text}</div>
                    <div className={ui.stamp}>{q.source} · {q.marks} mark{q.marks === 1 ? '' : 's'} · Answer: {answerText(a.questions[i])}</div>
                    {q.question_id && reports.has(q.question_id) && (
                      <div style={{ marginTop: 4 }}>
                        <ReportBadge reports={reports.get(q.question_id)} />
                        <ReportLines reports={reports.get(q.question_id) ?? []} />
                      </div>
                    )}
                    {reported.ready && q.question_id && <ReportQuestion questionId={q.question_id} pack={{ student: id, id: packId }} />}
                  </div>
                </li>
              );
            })}
          </ul>
        </section>
      ))}
      <p className={ui.hint}>Made {formatDay(pack.created_at)}. These questions won&apos;t be picked for {info.forName} again.</p>
    </>
  );
}
