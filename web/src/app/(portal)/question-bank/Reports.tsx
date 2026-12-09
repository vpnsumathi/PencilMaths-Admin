import Link from 'next/link';
import { PendingButton } from '@/components/PendingButton';
import ui from '@/components/ui.module.css';
import { formatDay } from '@/lib/format';
import {
  byQuestion, MAX_REPORT_NOTE, questionPlace, REASON_LABELS, REPORT_REASONS, reportSummary, reporterText, type QuestionReport,
} from '@/lib/questionReports';
import { reportQuestion, resolveQuestionReports } from './reportActions';
import styles from './question-bank.module.css';

// Report a problem with a question (Help/AI/11-report-a-problem.md): the pieces the staff pages share.

// "Problem with this question?" under a question. From the Worksheet review page give homeworkId; from a revision
// pack's page give pack (the report then records the pack and the question's number in it).
export function ReportQuestion({ questionId, homeworkId, pack }: {
  questionId: string; homeworkId?: string; pack?: { student: string; id: string };
}) {
  return (
    <details className={styles.report}>
      <summary>Problem with this question?</summary>
      <form action={reportQuestion} className={styles.reportForm}>
        <input type="hidden" name="question" value={questionId} />
        {homeworkId && <input type="hidden" name="homework_id" value={homeworkId} />}
        {pack && <input type="hidden" name="student" value={pack.student} />}
        {pack && <input type="hidden" name="pack" value={pack.id} />}
        <select name="reason" required defaultValue="" className={ui.select} aria-label="What is wrong">
          <option value="" disabled>What is wrong?</option>
          {REPORT_REASONS.map((r) => <option key={r} value={r}>{REASON_LABELS[r]}</option>)}
        </select>
        <input name="note" maxLength={MAX_REPORT_NOTE} className={ui.input} aria-label="Details"
          placeholder="Details (needed for Something else)" />
        <PendingButton className={ui.button} pendingText="Reporting…">Report</PendingButton>
      </form>
    </details>
  );
}

// "Reported: wrong answer" (open reports) or "Kept out of revision packs".
export function ReportBadge({ reports }: { reports: QuestionReport[] | undefined }) {
  const s = reports?.length ? reportSummary(reports) : null;
  if (!s) return null;
  return <span className={`${ui.badge} ${s.keptOut ? ui.badgeMuted : ui.badgeWarn}`}>{s.text}</span>;
}

// Each report on a question: reason, note, who, when.
export function ReportLines({ reports }: { reports: QuestionReport[] }) {
  return (
    <ul className={styles.reportLines}>
      {reports.map((r) => (
        <li key={r.id}>
          {REASON_LABELS[r.reason]}{r.note && <>: &ldquo;{r.note}&rdquo;</>}
          <span className={ui.muted}> · {reporterText(r)} · {formatDay(r.created_at)}{r.status === 'kept_out' ? ' · kept out of packs' : ''}</span>
        </li>
      ))}
    </ul>
  );
}

function ResolveButton({ questionId, homeworkId, status, label, primary }: {
  questionId: string; homeworkId: string; status: 'dismissed' | 'kept_out' | 'put_back'; label: string; primary?: boolean;
}) {
  return (
    <form action={resolveQuestionReports}>
      <input type="hidden" name="question" value={questionId} />
      <input type="hidden" name="homework_id" value={homeworkId} />
      <input type="hidden" name="status" value={status} />
      <PendingButton className={primary ? ui.primaryButton : ui.button} pendingText="Saving…">{label}</PendingButton>
    </form>
  );
}

// Worksheet review page: every open or kept-out report on this worksheet's questions (both sets), with what the
// reviewer can do. Fixing happens in the editor: approving a version that changes the question closes its reports.
export function ReportedProblems({ reports, homeworkId, canEdit }: { reports: QuestionReport[]; homeworkId: string; canEdit: boolean }) {
  const groups = [...byQuestion(reports)];
  if (!groups.length) return null;
  return (
    <section className={ui.card} id="reports">
      <h2>Reported problems ({groups.length})</h2>
      <p className={ui.hint}>
        These questions are left out of new revision packs. To fix one, start a new version, change or remove the question
        and approve: its reports close by themselves. Packs already made are not changed.
      </p>
      {groups.map(([questionId, list]) => {
        const hasOpen = list.some((r) => r.status === 'open');
        const keptOut = list.some((r) => r.status === 'kept_out');
        return (
          <div key={questionId} className={styles.reportItem}>
            <div className={styles.chips}><strong>{questionPlace(list[0])}</strong> <ReportBadge reports={list} /></div>
            {list[0].question_text && <div className={styles.reportText}>{list[0].question_text}</div>}
            <ReportLines reports={list} />
            {canEdit && (
              <div className={ui.formActions}>
                {hasOpen && <ResolveButton questionId={questionId} homeworkId={homeworkId} status="dismissed" label="Not a problem" />}
                {hasOpen && <ResolveButton questionId={questionId} homeworkId={homeworkId} status="kept_out" label="Keep out of packs" />}
                {keptOut && <ResolveButton questionId={questionId} homeworkId={homeworkId} status="put_back" label="Put back in packs" />}
              </div>
            )}
          </div>
        );
      })}
    </section>
  );
}

// Question bank list: reported questions first, then (folded) the ones kept out of packs, each linking to its worksheet.
export function ReportedList({ reports }: { reports: QuestionReport[] }) {
  const groups = [...byQuestion(reports)];
  const open = groups.filter(([, l]) => l.some((r) => r.status === 'open'));
  const kept = groups.filter(([, l]) => !l.some((r) => r.status === 'open'));
  if (!groups.length) return null;
  const row = ([questionId, list]: [string, QuestionReport[]]) => (
    <li key={questionId}>
      <div style={{ minWidth: 0 }}>
        <Link href={`/question-bank/${list[0].lesson_homework_id}#reports`} className={ui.link}>{questionPlace(list[0])}</Link>{' '}
        <ReportBadge reports={list} />
        {list[0].question_text && <div className={styles.reportText}>{list[0].question_text}</div>}
      </div>
      <span className={ui.muted}>{list.length} report{list.length === 1 ? '' : 's'} · {formatDay(list[0].created_at)}</span>
    </li>
  );
  return (
    <section className={ui.card} style={{ marginBottom: 16 }}>
      <h2>Reported questions ({open.length})</h2>
      {open.length
        ? <>
            <p className={ui.hint}>Left out of new revision packs until checked. Open the worksheet to fix the question or close the report.</p>
            <ul className={ui.list}>{open.map(row)}</ul>
          </>
        : <p className={ui.muted}>None waiting.</p>}
      {kept.length > 0 && (
        <details className={styles.report}>
          <summary>Kept out of revision packs ({kept.length})</summary>
          <ul className={ui.list}>{kept.map(row)}</ul>
        </details>
      )}
    </section>
  );
}
