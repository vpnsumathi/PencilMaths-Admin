import 'server-only';
import { after } from 'next/server';
import { downloadFile } from '@/lib/google/drive';
import { yearLabel } from '@/lib/options';
import { createAdminClient } from '@/lib/supabase/admin';
import { checkMarking, MARKING_PROMPT_VERSION, markingPrompt, suggestedMark, type KeyQuestion } from './marking.ts';
import { checkHomeworkPages, DEFAULT_GEMINI_MODEL, type AiFile } from './readWorksheet.ts';

// AI first-pass marking (Help/AI/12-ai-marking.md): runs one AI check of a student's submitted homework.
// Started straight after a hand-in (checkAfterHandIn) or by "Run AI check" on the marking page. The database decides
// whether to start (ai_check_start: answer key, files, one run at a time, at most 10), and the result is saved with
// ai_check_finish whatever happens, so a run is never left "running" unless the server itself stops.
//
// Uses the app's full-rights connection (the functions are server only): callers check who is asking first
// (the marking page reads the student's result through the normal database rules; a hand-in is the student's own).
//
// Settings (web/.env.local, and Vercel for Staging):
//   AI_MARKING_ENABLED  "true" to switch AI marking on. Off when missing. Turning it off stops new checks at once;
//                       saved results stay.
//   AI_MARKING_MODEL    optional, see readWorksheet.ts. Also AI_PROVIDER, GEMINI_API_KEY, AI_THINKING as there.

const SCRIPT = 'supabase/migrations/AI/20261214000001_ai_marking.sql';
// What the AI can look at. Word files are turned into PDF by the hand-in page, so they are rare; they are skipped.
const CHECKABLE = new Set(['application/pdf', 'image/jpeg', 'image/png', 'image/webp', 'image/heic', 'image/heif']);
const MAX_BYTES = 14 * 1024 * 1024; // the same limit as readWorksheet.ts

export type MarkingSwitch = { on: true } | { on: false; reason: string };

// Whether AI marking may run here. On the Gemini free tier, Google may use what is sent, so it is refused on the
// live site (Vercel "production") whatever the setting says: only staff-made test hand-ins on Staging go to it.
export function markingSwitch(): MarkingSwitch {
  if (process.env.AI_MARKING_ENABLED?.trim().toLowerCase() !== 'true') {
    return { on: false, reason: 'AI marking is switched off (AI_MARKING_ENABLED is not "true").' };
  }
  const provider = process.env.AI_PROVIDER?.trim().toLowerCase() || 'gemini';
  if (provider === 'gemini' && process.env.VERCEL_ENV === 'production') {
    return { on: false, reason: 'AI marking can\'t use the Gemini free tier on the live site. Use a paid, no-training provider first.' };
  }
  return { on: true };
}

export const markingModel = () =>
  process.env.AI_MARKING_MODEL?.trim() || process.env.AI_WORKSHEET_MODEL?.trim() || DEFAULT_GEMINI_MODEL;

type StartAnswer =
  | { status: 'not_found' | 'no_key' | 'no_files' | 'exists' | 'limit' }
  | { status: 'busy'; check_id: string }
  | {
      status: 'started'; check_id: string; run_no: number; homework_code: string; subject: string; year_group: number;
      max_mark: number | null; files: { id: string; drive_id: string }[]; questions: KeyQuestion[];
    };

const NOT_STARTED: Record<string, string> = {
  not_found: 'Homework not found.',
  no_key: 'This homework has no approved answer key: approve its worksheet in the Question bank first (the PDF must not have changed since).',
  no_files: 'Nothing has been submitted yet.',
  busy: 'An AI check is already running for this homework. Refresh in a minute.',
  exists: 'These files have already been checked.',
  limit: 'This homework has had 10 AI checks already, the most allowed. Mark it by hand.',
};

export type RunOutcome = { started: boolean; ok: boolean; message: string };

export async function runHomeworkAiCheck(sheetId: string, studentId: string, by: string | null, auto: boolean): Promise<RunOutcome> {
  const admin = createAdminClient();
  const { data, error } = await admin.rpc('ai_check_start', {
    p_sheet: sheetId, p_student: studentId, p_prompt_version: MARKING_PROMPT_VERSION, p_model: markingModel(),
    p_by: by, p_auto: auto,
  });
  if (error) {
    console.error('ai_check_start failed:', error.message);
    return { started: false, ok: false, message: error.code === 'PGRST202' ? `Not set up yet: run ${SCRIPT} on Staging first.` : 'Could not start the AI check.' };
  }
  const start = data as StartAnswer;
  if (start.status !== 'started') return { started: false, ok: start.status === 'exists', message: NOT_STARTED[start.status] };

  const finish = async (p: Record<string, unknown>) => {
    const { data: status, error: finishError } = await admin.rpc('ai_check_finish', { p_check: start.check_id, p });
    if (finishError) console.error('ai_check_finish failed:', finishError.message);
    return (status as string | null) ?? null;
  };
  const failed = async (message: string, extra: Record<string, unknown> = {}) => {
    await finish({ status: 'failed', error: message, ...extra });
    return { started: true, ok: false, message: `AI check failed: ${message}` };
  };

  try {
    // 1. The submitted pages from Drive, oldest first (no names or file names go to the AI).
    const files: AiFile[] = [];
    let skipped = 0, bytes = 0;
    for (const f of start.files) {
      let res: Response;
      try {
        res = await downloadFile(f.drive_id);
      } catch (e) {
        console.error('AI check: Drive download failed:', e);
        return await failed('Could not open the submitted files from Google Drive.');
      }
      const type = (res.headers.get('content-type') ?? '').split(';')[0].trim().toLowerCase().replace('image/jpg', 'image/jpeg');
      if (!CHECKABLE.has(type)) {
        skipped++;
        await res.body?.cancel().catch(() => undefined);
        continue;
      }
      const data = await res.arrayBuffer();
      bytes += data.byteLength;
      if (bytes > MAX_BYTES) return await failed('The submitted files are too big for the AI (over 14 MB). Mark this one by hand.');
      files.push({ mimeType: type, data });
    }
    if (!files.length) return await failed('There is no PDF or photo to check (Word files can\'t be checked).');

    // 2. The AI, then the app's own checks on its answer.
    const prompt = markingPrompt(
      { code: start.homework_code, subject: start.subject, year: yearLabel(start.year_group), files: files.length },
      start.questions,
    );
    const r = await checkHomeworkPages(files, prompt);
    const usage = { model: r.model, input_tokens: r.inputTokens, output_tokens: r.outputTokens, seconds: r.seconds };
    if (r.status !== 'ok') return await failed(r.error, { raw: r.raw, ...usage });
    const marking = checkMarking(r.json, start.questions);
    if (!marking.readable) {
      return await failed(`The AI could not read this hand-in${marking.problem ? `: ${marking.problem}` : '.'}`, { raw: r.raw, result: marking, ...usage });
    }
    if (skipped) marking.notes.push(`${skipped} file${skipped === 1 ? ' was' : 's were'} not a PDF or photo, so the AI did not see ${skipped === 1 ? 'it' : 'them'}.`);
    const status = await finish({
      status: 'done', result: marking, raw: r.raw, suggested_mark: suggestedMark(marking.lines, start.max_mark), ...usage,
    });
    if (status !== 'done') return { started: true, ok: false, message: 'A newer AI check replaced this one.' };
    return {
      started: true, ok: true,
      message: marking.unsure
        ? `AI check done: ${marking.unsure} question${marking.unsure === 1 ? '' : 's'} for you to decide (?).`
        : 'AI check done.',
    };
  } catch (e) {
    console.error('AI check failed:', e);
    return await failed('Something went wrong. Try again.');
  }
}

// Straight after a hand-in (the last file of it), when AI marking is on: the check runs after the family's page has
// had its answer, so they never wait for it. If it doesn't finish, the marking page offers Run AI check.
export function checkAfterHandIn(code: string, sheetId: string) {
  if (!markingSwitch().on) return;
  after(async () => {
    try {
      const { data: student, error } = await createAdminClient().from('students').select('id').eq('handin_code', code).maybeSingle();
      if (error || !student) {
        if (error) console.error('AI check after hand-in: student not found:', error.message);
        return;
      }
      const outcome = await runHomeworkAiCheck(sheetId, student.id, null, true);
      if (outcome.started && !outcome.ok) console.warn('AI check after hand-in:', outcome.message);
    } catch (e) {
      console.error('AI check after hand-in failed:', e);
    }
  });
}
