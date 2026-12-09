'use server';

import { revalidatePath } from 'next/cache';
import { buildSimilarQuestions, BUILD_PROMPT_VERSION, MAX_BUILD, readWorksheetPdf, PROMPT_VERSION } from '@/lib/ai/readWorksheet';
import { checkDraft, MAX_EXTRA_QUESTIONS, mergeBuiltQuestions, normalizeAiQuestions, type DraftQuestion } from '@/lib/ai/worksheetQuestions';
import { requireStaffOrTeacher } from '@/lib/auth';
import { redirectWith, text } from '@/lib/form';
import { downloadFile } from '@/lib/google/drive';
import { UUID, yearLabel } from '@/lib/options';
import { createClient } from '@/lib/supabase/server';
import { versionQuestions } from './versionQuestions';

// Worksheet review (AI plan stage 1 step 2c, Help/AI/05-worksheet-review.md). Every write goes through a database
// function that checks again who is signed in (admins, and teachers of that subject and year group), so these
// actions only check enough to give a friendly message first.

const QB_SCRIPT = 'supabase/migrations/AI/20261110000001_question_bank.sql';
const EXTRA_SCRIPT = 'supabase/migrations/AI/20261210000001_extra_practice.sql';
const sheetPath = (id: string) => `/question-bank/${id}`;

// The database's own message when it is one of ours ("Not allowed", "Two questions have the same label…"),
// otherwise a general one. Postgres "raise exception" arrives as code P0001.
function dbMessage(error: { code?: string; message: string }, fallback: string) {
  if (error.code === 'P0001') return error.message === 'Not allowed' ? 'You can only review worksheets for the subjects and years you teach.' : error.message;
  if (error.code === 'PGRST202') return `Not set up yet: run ${QB_SCRIPT} and the skill list script in Supabase first.`;
  return fallback;
}

async function start(form: FormData) {
  await requireStaffOrTeacher();
  const id = text(form, 'homework_id');
  if (!UUID.test(id)) redirectWith('/question-bank', 'error', 'Worksheet not found.');
  return { id, supabase: await createClient() };
}

// "Read with AI": sends the worksheet PDF to the AI and puts the questions it finds into the draft.
// If the draft already has questions, the reviewer must tick "Replace" (the AI's list replaces the whole draft).
// Every read is logged in worksheet_ai_reads, including refusals and failures.
export async function readWithAI(form: FormData) {
  const { id, supabase } = await start(form);
  const back = sheetPath(id);
  const { data: sheet } = await supabase.from('worksheet_status')
    .select('lesson_homework_id, homework_code, drive_file_id, lesson_name, subject_id, year_group, draft_version_id, draft_questions')
    .eq('lesson_homework_id', id).maybeSingle();
  if (!sheet) redirectWith('/question-bank', 'error', 'Worksheet not found.');
  if (!sheet.drive_file_id) redirectWith(back, 'error', 'This worksheet has no PDF yet. Upload it in the Lesson library first.');
  const { data: allowed } = await supabase.rpc('can_review_worksheet', { p_lesson_homework: id });
  if (!allowed) redirectWith(back, 'error', 'You can only review worksheets for the subjects and years you teach.');
  if ((sheet.draft_questions ?? 0) > 0 && text(form, 'replace') !== 'yes') {
    redirectWith(back, 'error', `The draft already has ${sheet.draft_questions} questions. Tick "Replace the draft" to read the PDF again.`);
  }

  const [{ data: subject }, { data: skillRows, error: skillError }] = await Promise.all([
    supabase.from('subjects').select('name').eq('id', sheet.subject_id).maybeSingle(),
    supabase.rpc('skill_list', { p_subject: sheet.subject_id, p_year: sheet.year_group }),
  ]);
  if (skillError) console.error('skill_list failed:', skillError.message);
  const skills = ((skillRows ?? []) as { name: string }[]).map((s) => s.name);

  let pdf: ArrayBuffer;
  try {
    pdf = await (await downloadFile(sheet.drive_file_id)).arrayBuffer();
  } catch (e) {
    console.error('readWithAI download failed:', e);
    redirectWith(back, 'error', 'Could not open the worksheet PDF from Google Drive.');
  }

  const result = await readWorksheetPdf(pdf, {
    code: sheet.homework_code, lessonName: sheet.lesson_name, subject: subject?.name ?? sheet.subject_id,
    year: yearLabel(sheet.year_group), skills,
  });

  let versionId: string | null = sheet.draft_version_id;
  let saved = 0;
  let problem: string | null = result.status === 'ok' ? null : result.error;
  let notes: string[] = [];
  if (result.status === 'ok') {
    const { questions, notes: n } = normalizeAiQuestions(result.reading, skills);
    notes = n;
    if (!result.reading.readable || questions.length === 0) {
      problem = `The AI found no questions${result.reading.problem ? `: ${result.reading.problem}` : '.'}`;
    } else {
      if (!versionId) {
        const { data, error } = await supabase.rpc('new_worksheet_version', { p_lesson_homework: id, p_note: 'Read with AI' });
        if (error) problem = dbMessage(error, 'Could not start a draft.');
        versionId = (data as string | null) ?? null;
      }
      if (versionId && !problem) {
        const { error } = await supabase.rpc('save_worksheet_draft', { p_version: versionId, p_questions: questions });
        if (error) {
          console.error('readWithAI save failed:', error.message);
          problem = dbMessage(error, 'The AI read the worksheet, but the questions could not be saved.');
        } else saved = questions.length;
      }
      if (result.reading.problem) notes.unshift(`The AI says: ${result.reading.problem}`);
    }
  }

  const { error: logError } = await supabase.rpc('record_worksheet_ai_read', {
    p: {
      lesson_homework_id: id, worksheet_version_id: saved ? versionId : null, drive_file_id: sheet.drive_file_id,
      model: result.model, prompt_version: PROMPT_VERSION, status: result.status, questions: saved,
      input_tokens: result.inputTokens, output_tokens: result.outputTokens, seconds: result.seconds,
      raw: result.raw, error: problem, purpose: 'read',
    },
  });
  if (logError) console.error('record_worksheet_ai_read failed:', logError.message);

  revalidatePath(back);
  revalidatePath('/question-bank');
  if (!saved) redirectWith(back, 'error', problem ?? 'The AI found no questions.');
  const extra = notes.length ? ` Check: ${notes.slice(0, 3).join(' ')}${notes.length > 3 ? ` (and ${notes.length - 3} more)` : ''}` : '';
  redirectWith(back, 'ok', `The AI found ${saved} questions and saved them as a draft. Check each one against the PDF, then approve.${extra}`);
}

// "Build with AI" (Help/AI/09-build-with-ai.md): the AI writes new practice questions like the worksheet's approved
// ones, and they are added to the worksheet's "Extra practice (AI)" draft for a person to check and approve.
// Only for an approved worksheet whose PDF hasn't changed since (its questions are the examples). Nothing about any
// student is sent. Every build is logged in worksheet_ai_reads (purpose 'build'), including failures.
export async function buildWithAI(form: FormData) {
  const { id, supabase } = await start(form);
  const back = sheetPath(id);
  const count = Math.min(Math.max(Number(text(form, 'count')) || 5, 1), MAX_BUILD);
  const { data: sheet, error: sheetError } = await supabase.from('worksheet_status')
    .select('homework_code, drive_file_id, lesson_name, subject_id, year_group, approved_version_id, pdf_changed, extra_approved_version_id, extra_draft_version_id, extra_approved_questions, extra_draft_questions')
    .eq('lesson_homework_id', id).maybeSingle();
  if (sheetError?.code === '42703') redirectWith(back, 'error', `Not set up yet: run ${EXTRA_SCRIPT} in Supabase first.`);
  if (!sheet) redirectWith('/question-bank', 'error', 'Worksheet not found.');
  if (!sheet.drive_file_id) redirectWith(back, 'error', 'This worksheet has no PDF yet. Upload it in the Lesson library first.');
  if (!sheet.approved_version_id) redirectWith(back, 'error', 'Approve the worksheet\'s own questions first: the AI uses them as examples.');
  if (sheet.pdf_changed) redirectWith(back, 'error', 'The worksheet PDF has changed since its questions were approved. Check and approve them again first.');
  const inSet = (sheet.extra_draft_version_id ? sheet.extra_draft_questions : sheet.extra_approved_questions) ?? 0;
  if (inSet >= MAX_EXTRA_QUESTIONS) redirectWith(back, 'error', `Extra practice already has ${inSet} questions (the most is ${MAX_EXTRA_QUESTIONS}).`);
  const { data: allowed } = await supabase.rpc('can_review_worksheet', { p_lesson_homework: id });
  if (!allowed) redirectWith(back, 'error', 'You can only build questions for the subjects and years you teach.');

  const [{ data: subject }, { data: skillRows, error: skillError }, byVersion] = await Promise.all([
    supabase.from('subjects').select('name').eq('id', sheet.subject_id).maybeSingle(),
    supabase.rpc('skill_list', { p_subject: sheet.subject_id, p_year: sheet.year_group }),
    versionQuestions(supabase, [sheet.approved_version_id, sheet.extra_draft_version_id ?? sheet.extra_approved_version_id]),
  ]);
  if (skillError) console.error('skill_list failed:', skillError.message);
  const skills = ((skillRows ?? []) as { name: string }[]).map((s) => s.name);
  const worksheetQs = byVersion.get(sheet.approved_version_id) ?? [];
  const extraQs = byVersion.get(sheet.extra_draft_version_id ?? sheet.extra_approved_version_id ?? '') ?? [];

  let pdf: ArrayBuffer;
  try {
    pdf = await (await downloadFile(sheet.drive_file_id)).arrayBuffer();
  } catch (e) {
    console.error('buildWithAI download failed:', e);
    redirectWith(back, 'error', 'Could not open the worksheet PDF from Google Drive.');
  }

  // The examples are the worksheet's questions; the extra questions so far are listed too, so they aren't repeated.
  const examples = [...worksheetQs, ...extraQs].map((q) => ({
    text: q.text, answer_type: q.answer_type, answer: q.answer_type === 'working' ? undefined : q.answer.value,
    marks: q.marks, skill: q.skill, difficulty: q.difficulty,
  }));
  const result = await buildSimilarQuestions(pdf, {
    code: sheet.homework_code, lessonName: sheet.lesson_name, subject: subject?.name ?? sheet.subject_id,
    year: yearLabel(sheet.year_group), skills,
  }, examples, Math.min(count, MAX_EXTRA_QUESTIONS - inSet));

  let versionId: string | null = sheet.extra_draft_version_id;
  let added = 0;
  let problem: string | null = result.status === 'ok' ? null : result.error;
  let notes: string[] = [];
  let skipped = '';
  if (result.status === 'ok') {
    const { questions: built, notes: n } = normalizeAiQuestions(result.reading, skills);
    notes = n.filter((x) => !x.startsWith('Two questions were labelled')); // they are numbered again below anyway
    if (built.length === 0) {
      problem = `The AI wrote no questions${result.reading.problem ? `: ${result.reading.problem}` : '.'}`;
    } else {
      if (!versionId) {
        const { data, error } = await supabase.rpc('new_worksheet_version', { p_lesson_homework: id, p_note: 'Build with AI', p_kind: 'extra' });
        if (error) problem = dbMessage(error, 'Could not start the extra practice draft.');
        versionId = (data as string | null) ?? null;
      }
      if (versionId && !problem) {
        // The draft as it is now (a new draft starts with the approved extra questions).
        const current = (await versionQuestions(supabase, [versionId])).get(versionId) ?? [];
        const merged = mergeBuiltQuestions(current, built, worksheetQs.map((q) => q.text));
        if (merged.added === 0) {
          problem = 'Every question the AI wrote repeats one already there. Try again.';
        } else {
          const { error } = await supabase.rpc('save_worksheet_draft', { p_version: versionId, p_questions: merged.questions });
          if (error) {
            console.error('buildWithAI save failed:', error.message);
            problem = dbMessage(error, 'The AI wrote questions, but they could not be saved.');
          } else added = merged.added;
        }
        const left = [merged.repeats && `${merged.repeats} repeated a question already there`, merged.overLimit && `${merged.overLimit} went over the limit of ${MAX_EXTRA_QUESTIONS}`].filter(Boolean);
        if (left.length) skipped = ` Left out: ${left.join('; ')}.`;
      }
      if (result.reading.problem) notes.unshift(`The AI says: ${result.reading.problem}`);
    }
  }

  const { error: logError } = await supabase.rpc('record_worksheet_ai_read', {
    p: {
      lesson_homework_id: id, worksheet_version_id: added ? versionId : null, drive_file_id: sheet.drive_file_id,
      model: result.model, prompt_version: BUILD_PROMPT_VERSION, status: result.status, questions: added,
      input_tokens: result.inputTokens, output_tokens: result.outputTokens, seconds: result.seconds,
      raw: result.raw, error: problem, purpose: 'build',
    },
  });
  if (logError) console.error('record_worksheet_ai_read (build) failed:', logError.message);

  revalidatePath(back);
  revalidatePath('/question-bank');
  if (!added) redirectWith(back, 'error', problem ?? 'The AI wrote no questions.');
  const check = notes.length ? ` Check: ${notes.slice(0, 3).join(' ')}${notes.length > 3 ? ` (and ${notes.length - 3} more)` : ''}` : '';
  redirectWith(back, 'ok', `The AI wrote ${added} new questions into the Extra practice draft.${skipped} Check every question and answer, then approve.${check}`);
}

// Starts a draft by hand (copying the newest version's questions), e.g. to fix an approved worksheet.
export async function startDraft(form: FormData) {
  const { id, supabase } = await start(form);
  // kind=extra: a new version of the Extra practice (AI) set, e.g. to fix or remove an approved extra question.
  const extra = text(form, 'kind') === 'extra';
  const { error } = await supabase.rpc('new_worksheet_version', {
    p_lesson_homework: id, p_note: text(form, 'note') || null, ...(extra ? { p_kind: 'extra' } : {}),
  });
  if (error) redirectWith(sheetPath(id), 'error', dbMessage(error, 'Could not start a draft.'));
  revalidatePath(sheetPath(id));
  revalidatePath('/question-bank');
  redirectWith(sheetPath(id), 'ok', `${extra ? 'Extra practice draft' : 'Draft'} started. Change what is different, save, then approve.`);
}

// Saves the draft's whole question list (sent by the question editor as JSON).
export async function saveDraft(form: FormData) {
  const { id, supabase } = await start(form);
  const back = sheetPath(id);
  const version = text(form, 'version_id');
  let questions: DraftQuestion[];
  try {
    questions = JSON.parse(String(form.get('questions') ?? '[]'));
    if (!Array.isArray(questions)) throw new Error('not a list');
  } catch {
    redirectWith(back, 'error', 'The question list could not be read. Reload the page and try again.');
  }
  const problem = checkDraft(questions);
  if (problem) redirectWith(back, 'error', `Not saved. ${problem}`);
  const { data, error } = await supabase.rpc('save_worksheet_draft', { p_version: version, p_questions: questions });
  if (error) redirectWith(back, 'error', `Not saved. ${dbMessage(error, 'Could not save the draft.')}`);
  const r = data as { questions: number; total_marks: number };
  revalidatePath(back);
  revalidatePath('/question-bank');
  redirectWith(back, 'ok', `Draft saved: ${r.questions} questions, ${r.total_marks} marks.`);
}

// Approves the draft for the PDF the reviewer was looking at (the database refuses if the PDF has changed since).
export async function approveDraft(form: FormData) {
  const { id, supabase } = await start(form);
  const { error } = await supabase.rpc('approve_worksheet_version', {
    p_version: text(form, 'version_id'), p_drive_file_id: text(form, 'drive_file_id'), p_note: text(form, 'note') || null,
  });
  if (error) redirectWith(sheetPath(id), 'error', dbMessage(error, 'Could not approve the worksheet.'));
  revalidatePath(sheetPath(id));
  revalidatePath('/question-bank');
  redirectWith(sheetPath(id), 'ok', 'Approved. These questions are now in the question bank.');
}

export async function discardDraft(form: FormData) {
  const { id, supabase } = await start(form);
  const { error } = await supabase.rpc('discard_worksheet_draft', { p_version: text(form, 'version_id') });
  if (error) redirectWith(sheetPath(id), 'error', dbMessage(error, 'Could not discard the draft.'));
  revalidatePath(sheetPath(id));
  revalidatePath('/question-bank');
  redirectWith(sheetPath(id), 'ok', 'Draft discarded.');
}
