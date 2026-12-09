'use server';

import { revalidatePath } from 'next/cache';
import { redirect } from 'next/navigation';
import { requireStaffOrTeacher } from '@/lib/auth';
import { redirectWith, text } from '@/lib/form';
import { UUID } from '@/lib/options';
import { isReason } from '@/lib/questionReports';
import { createClient } from '@/lib/supabase/server';

// Report a problem with a question, and deal with reports (Help/AI/11-report-a-problem.md). The database functions
// check again who is signed in (staff and teachers report; admins and that subject's teachers deal with reports), so
// these actions only check enough to give a friendly message first.

const REPORT_SCRIPT = 'supabase/migrations/AI/20261213000001_question_reports.sql';

function dbMessage(error: { code?: string; message: string }, fallback: string) {
  if (error.code === 'P0001') {
    return error.message === 'Not allowed' ? 'You can only report or check questions for the subjects and years you teach.' : error.message;
  }
  if (error.code === 'PGRST202') return `Not set up yet: run ${REPORT_SCRIPT} in Supabase first.`;
  return fallback;
}

// Reported from a revision pack's page (student + pack) or from the Worksheet review page (homework_id).
// The pack page has its own messages, so it gets ?reported=1 or ?error=… rather than ?ok=….
export async function reportQuestion(form: FormData) {
  await requireStaffOrTeacher();
  const student = text(form, 'student');
  const pack = text(form, 'pack');
  const homework = text(form, 'homework_id');
  const fromPack = UUID.test(student) && UUID.test(pack);
  const back = fromPack ? `/students/${student}/revision-pack/${pack}` : UUID.test(homework) ? `/question-bank/${homework}` : '/question-bank';
  const question = text(form, 'question');
  const reason = text(form, 'reason');
  if (!UUID.test(question)) redirectWith(back, 'error', 'Question not found.');
  if (!isReason(reason)) redirectWith(back, 'error', 'Choose what is wrong with the question.');

  const { error } = await (await createClient()).rpc('report_question', {
    p_question: question, p_reason: reason, p_note: text(form, 'note') || null, p_pack: fromPack ? pack : null,
  });
  if (error) redirectWith(back, 'error', dbMessage(error, 'Could not save the report.'));
  revalidatePath('/question-bank');
  if (fromPack) redirect(`${back}?reported=1`);
  redirectWith(back, 'ok', 'Reported. The question won’t go into new revision packs until it is checked.');
}

const DONE: Record<string, string> = {
  dismissed: 'Closed as not a problem. The question can go into revision packs again.',
  kept_out: 'The question is kept out of revision packs. Press Put back in packs to undo.',
  put_back: 'Put back: the question can go into revision packs again.',
};

// "Not a problem", "Keep out of packs" or "Put back in packs", for all reports on one question.
export async function resolveQuestionReports(form: FormData) {
  await requireStaffOrTeacher();
  const homework = text(form, 'homework_id');
  const back = UUID.test(homework) ? `/question-bank/${homework}` : '/question-bank';
  const question = text(form, 'question');
  const status = text(form, 'status');
  if (!UUID.test(question) || !DONE[status]) redirectWith(back, 'error', 'Question not found.');
  const { error } = await (await createClient()).rpc('resolve_question_reports', {
    p_question: question, p_status: status, p_note: text(form, 'note') || null,
  });
  if (error) redirectWith(back, 'error', dbMessage(error, 'Could not save that.'));
  revalidatePath('/question-bank');
  revalidatePath(back);
  redirectWith(back, 'ok', DONE[status]);
}
