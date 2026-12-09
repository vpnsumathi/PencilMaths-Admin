// Report a problem with a question (Help/AI/11-report-a-problem.md, AI/20261213000001_question_reports.sql).
// Shared by the staff pages (Question bank, Worksheet review, revision pack) and the student's Revision packs page.
// No server-only code, so the tests can import it (questionReports.test.ts).
import type { SupabaseClient } from '@supabase/supabase-js';

export const REPORT_REASONS = ['wrong_answer', 'unclear', 'needs_picture', 'other'] as const;
export type ReportReason = (typeof REPORT_REASONS)[number];
export type ReportStatus = 'open' | 'fixed' | 'dismissed' | 'kept_out';

// What staff see, and what students are offered (in their words). Same four reasons.
export const REASON_LABELS: Record<ReportReason, string> = {
  wrong_answer: 'Wrong answer',
  unclear: 'Unclear or has a mistake',
  needs_picture: 'Needs a picture or diagram',
  other: 'Something else',
};
export const STUDENT_REASON_LABELS: Record<ReportReason, string> = {
  wrong_answer: 'The answer looks wrong',
  unclear: 'The question doesn’t make sense or has a mistake',
  needs_picture: 'A picture or diagram is missing',
  other: 'Something else',
};
// What the student sees about their own report.
export const STUDENT_STATUS_TEXT: Record<ReportStatus, string> = {
  open: 'your teacher will check it',
  fixed: 'fixed, thank you',
  dismissed: 'checked, no change needed',
  kept_out: 'thank you, it won’t be used in new packs',
};

export const MAX_REPORT_NOTE = 300;

export const isReason = (s: string): s is ReportReason => (REPORT_REASONS as readonly string[]).includes(s);

// One row of the question_report_list view.
export type QuestionReport = {
  id: string; question_id: string; question_version_id: string | null; reason: ReportReason; note: string | null;
  reporter: 'staff' | 'teacher' | 'student'; status: ReportStatus; created_at: string; resolved_at: string | null;
  resolve_note: string | null; pack_id: string | null; pack_position: number | null; pack_student_id: string | null;
  kind: 'worksheet' | 'extra'; lesson_homework_id: string; homework_code: string; lesson_code: string; lesson_name: string;
  subject_id: string; year_group: number; question_text: string | null; question_version_no: number | null; label: string | null;
};
const COLUMNS = 'id, question_id, question_version_id, reason, note, reporter, status, created_at, resolved_at, resolve_note, pack_id, pack_position, pack_student_id, kind, lesson_homework_id, homework_code, lesson_code, lesson_name, subject_id, year_group, question_text, question_version_no, label';

// Open and "kept out of packs" reports, newest first. ready = false before the script has run (the pages then hide
// everything about reports). The database decides who sees which (staff, teachers of that subject and year).
export async function activeReports(
  supabase: SupabaseClient,
  where: { homeworkId?: string; questionIds?: string[]; subject?: string; year?: number },
): Promise<{ ready: boolean; reports: QuestionReport[] }> {
  if (where.questionIds && !where.questionIds.length) return { ready: true, reports: [] };
  let q = supabase.from('question_report_list').select(COLUMNS).in('status', ['open', 'kept_out']);
  if (where.homeworkId) q = q.eq('lesson_homework_id', where.homeworkId);
  if (where.questionIds) q = q.in('question_id', where.questionIds);
  if (where.subject) q = q.eq('subject_id', where.subject);
  if (where.year != null) q = q.eq('year_group', where.year);
  const { data, error } = await q.order('created_at', { ascending: false }).limit(300);
  if (error) {
    // 42P01 / PGRST205: the view isn't there yet (script not run). Anything else is worth a log line.
    if (error.code !== '42P01' && error.code !== 'PGRST205') console.error('question_report_list failed:', error.message);
    return { ready: false, reports: [] };
  }
  return { ready: true, reports: (data ?? []) as QuestionReport[] };
}

// The reports on each question, by question id (newest first, as loaded).
export function byQuestion(reports: QuestionReport[]): Map<string, QuestionReport[]> {
  const out = new Map<string, QuestionReport[]>();
  for (const r of reports) {
    const list = out.get(r.question_id);
    if (list) list.push(r);
    else out.set(r.question_id, [r]);
  }
  return out;
}

// "Kept out of packs" once a reviewer chose it; otherwise "Reported: wrong answer, unclear" (each reason once).
export function reportSummary(reports: QuestionReport[]): { text: string; keptOut: boolean } | null {
  const open = reports.filter((r) => r.status === 'open');
  if (open.length) return { text: `Reported: ${[...new Set(open.map((r) => REASON_LABELS[r.reason].toLowerCase()))].join(', ')}`, keptOut: false };
  if (reports.some((r) => r.status === 'kept_out')) return { text: 'Kept out of revision packs', keptOut: true };
  return null;
}

// Where a question sits, as staff say it: "TY5-A001 Q3" or "TY5-A001 Extra 2".
export const questionPlace = (r: Pick<QuestionReport, 'homework_code' | 'kind' | 'label'>) =>
  r.kind === 'extra' ? `${r.homework_code} Extra ${r.label ?? '?'}` : `${r.homework_code} Q${r.label ?? '?'}`;

export const reporterText = (r: Pick<QuestionReport, 'reporter' | 'pack_position'>) =>
  r.reporter === 'student' ? `a student (pack question ${r.pack_position ?? '?'})`
    : r.reporter === 'teacher' ? 'a teacher' : 'staff';

// The student's own reports (my_question_reports), for one pack: question number -> newest report.
export type MyReport = { pack_id: string; position: number; reason: ReportReason; status: ReportStatus; created_at: string };
export function myReportsForPack(all: MyReport[], packId: string): MyReport[] {
  const seen = new Set<number>();
  return all.filter((r) => r.pack_id === packId && !seen.has(r.position) && seen.add(r.position)).sort((a, b) => a.position - b.position);
}
