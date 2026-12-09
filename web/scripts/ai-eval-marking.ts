// The AI marking evals (Help/AI/12-ai-marking.md, section 7): runs the AI check on every staff-made test hand-in in a
// folder on your computer, compares it with the teacher's own marking, and prints the scores against the go-live
// targets, by question type and by photo quality. Nothing goes into the database; each run is saved in the folder's
// "runs" subfolder so prompt or model changes can be compared.
//
//   cd web
//   npm run eval:marking -- "C:\path\to\marking-tests"
//   npm run eval:marking -- "C:\path\to\marking-tests" --limit 5            (first 5 hand-ins only)
//   npm run eval:marking -- "C:\path\to\marking-tests" --only A001-03
//   npm run eval:marking -- "C:\path\to\marking-tests" --model gemini-3.5-flash --price-in 0.30 --price-out 2.50
//
// The folder holds the photos/PDFs and a cases.json (example in the guide). Keep it OUT of the repository: these are
// pictures of handwriting. Staff-made test hand-ins only while AI_PROVIDER is the Gemini free tier.
// Needs in web/.env.local: GEMINI_API_KEY, and NEXT_PUBLIC_SUPABASE_URL + SUPABASE_SECRET_KEY to read the approved
// answer keys (only reads). Each hand-in uses one AI call from the free daily allowance (about 20 a day).

import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { extname, join } from 'node:path';
import { createClient } from '@supabase/supabase-js';
import { checkMarking, MARKING_PROMPT_VERSION, markingPrompt, suggestedMark, type KeyQuestion } from '../src/lib/ai/marking.ts';
import { parseTeacher, scoreRun, type EvalCase, type EvalOutcome } from '../src/lib/ai/markingEval.ts';
import { checkHomeworkPages, type AiFile } from '../src/lib/ai/readWorksheet.ts';
import { yearLabel } from '../src/lib/options.ts';

const args = process.argv.slice(2);
const flags: Record<string, string> = {};
let folder: string | undefined;
for (let i = 0; i < args.length; i++) {
  if (args[i].startsWith('--')) flags[args[i].slice(2)] = args[++i] ?? '';
  else folder ??= args[i];
}
if (!folder || !existsSync(join(folder, 'cases.json'))) {
  console.error('Give the folder that holds cases.json, e.g.  npm run eval:marking -- "C:\\path\\to\\marking-tests"');
  process.exit(1);
}
if (flags.model) process.env.AI_MARKING_MODEL = flags.model;
const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
const secret = process.env.SUPABASE_SECRET_KEY;
if (!url || !secret) {
  console.error('NEXT_PUBLIC_SUPABASE_URL and SUPABASE_SECRET_KEY must be in web/.env.local (to read the answer keys).');
  process.exit(1);
}
const supabase = createClient(url, secret, { auth: { persistSession: false, autoRefreshToken: false } });

const MIME: Record<string, string> = {
  '.pdf': 'application/pdf', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg', '.png': 'image/png', '.webp': 'image/webp',
  '.heic': 'image/heic', '.heif': 'image/heif',
};
let cases = (JSON.parse(readFileSync(join(folder, 'cases.json'), 'utf8')) as { cases: EvalCase[] }).cases;
if (flags.only) cases = cases.filter((c) => c.id === flags.only);
if (flags.limit) cases = cases.slice(0, Number(flags.limit));
const pause = Number(flags.pause ?? 5) * 1000; // the free tier allows only a few calls a minute

// The approved answer key for a worksheet code, as the app uses it (the PDF must not have changed since approval).
type Key = { questions: KeyQuestion[]; subject: string; year: string };
const keys = new Map<string, Key | string>();
async function answerKey(code: string): Promise<Key | string> {
  const { data: hw, error } = await supabase.from('lesson_homework')
    .select('id, code, drive_file_id, lessons(year_group, subjects(name))').eq('code', code).maybeSingle();
  if (error) return `could not read the Lesson library: ${error.message}`;
  if (!hw) return `no worksheet ${code} in the Lesson library`;
  const { data: v } = await supabase.from('worksheet_versions').select('id, drive_file_id, homework_code')
    .eq('lesson_homework_id', hw.id).eq('kind', 'worksheet').eq('status', 'approved').maybeSingle();
  if (!v || v.drive_file_id !== hw.drive_file_id || v.homework_code !== hw.code) return `${code} has no approved answer key for its current PDF`;
  const { data: rows, error: rowsError } = await supabase.from('worksheet_version_questions')
    .select('position, label, question_versions(id, text, answer_type, answer, accepted_forms, marks, marking_notes, skill)')
    .eq('worksheet_version_id', v.id).order('position');
  if (rowsError || !rows?.length) return `could not read the questions of ${code}`;
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  const lesson: any = Array.isArray(hw.lessons) ? hw.lessons[0] : hw.lessons;
  return {
    subject: (Array.isArray(lesson?.subjects) ? lesson.subjects[0] : lesson?.subjects)?.name ?? 'Maths',
    year: yearLabel(lesson?.year_group ?? null),
    // eslint-disable-next-line @typescript-eslint/no-explicit-any
    questions: rows.map((r: any) => {
      const q = Array.isArray(r.question_versions) ? r.question_versions[0] : r.question_versions;
      return { position: r.position, label: r.label, question_version_id: q.id, text: q.text, answer_type: q.answer_type,
        answer: q.answer ?? {}, accepted_forms: q.accepted_forms ?? [], marks: q.marks, marking_notes: q.marking_notes, skill: q.skill };
    }),
  };
}

console.log(`AI marking eval: ${cases.length} hand-in${cases.length === 1 ? '' : 's'}, prompt ${MARKING_PROMPT_VERSION}, model ${process.env.AI_MARKING_MODEL || process.env.AI_WORKSHEET_MODEL || '(default)'}\n`);
const outcomes: EvalOutcome[] = [];
for (const [i, c] of cases.entries()) {
  const photo = c.photo ?? 'unknown';
  const fail = (error: string) => {
    outcomes.push({ id: c.id, photo, lines: [], suggested: null, teacherMark: c.teacher_mark ?? null, error, inputTokens: 0, outputTokens: 0, seconds: 0 });
    console.log(`${String(i + 1).padStart(2)}. ${c.id}: FAILED  ${error}`);
  };
  if (!keys.has(c.worksheet)) keys.set(c.worksheet, await answerKey(c.worksheet));
  const key = keys.get(c.worksheet)!;
  if (typeof key === 'string') { fail(key); continue; }
  const unknown = Object.entries(c.teacher).filter(([, v]) => !parseTeacher(v)).map(([k]) => k);
  if (unknown.length) { fail(`cases.json: the teacher's verdict for ${unknown.join(', ')} is not one of correct, incorrect, partly, not_answered, unreadable`); continue; }
  const files: AiFile[] = [];
  for (const f of c.files) {
    const path = join(folder, f);
    const mimeType = MIME[extname(f).toLowerCase()];
    if (!existsSync(path) || !mimeType) { fail(`file ${f} is missing or not a PDF or photo`); break; }
    const b = readFileSync(path);
    files.push({ mimeType, data: b.buffer.slice(b.byteOffset, b.byteOffset + b.byteLength) as ArrayBuffer });
  }
  if (files.length !== c.files.length) continue;
  if (i > 0 && pause) await new Promise((r) => setTimeout(r, pause));

  const r = await checkHomeworkPages(files, markingPrompt({ code: c.worksheet, subject: key.subject, year: key.year, files: files.length }, key.questions));
  if (r.status !== 'ok') { fail(r.error); continue; }
  const m = checkMarking(r.json, key.questions);
  const byLabel = new Map(Object.entries(c.teacher).map(([k, v]) => [k.trim().toLowerCase(), parseTeacher(v)!]));
  const lines = m.lines.filter((l) => byLabel.has(l.label.toLowerCase())).map((l) => ({
    label: l.label, type: key.questions.find((q) => q.position === l.position)?.answer_type ?? 'other',
    teacher: byLabel.get(l.label.toLowerCase())!, ai: l.verdict,
  }));
  const suggested = suggestedMark(m.lines, c.max_mark ?? null);
  outcomes.push({ id: c.id, photo, lines, suggested, teacherMark: c.teacher_mark ?? null, inputTokens: r.inputTokens, outputTokens: r.outputTokens, seconds: r.seconds });
  const misses = lines.filter((l) => !(l.ai === l.teacher || (l.teacher === 'unreadable' && l.ai === 'unsure')));
  console.log(`${String(i + 1).padStart(2)}. ${c.id} (${photo}): ${lines.length - misses.length}/${lines.length} agree` +
    `${suggested !== null && c.teacher_mark != null ? `, mark ${suggested} vs teacher ${c.teacher_mark}` : ''}, ${r.seconds} s` +
    `${misses.length ? `\n      different: ${misses.map((l) => `${l.label} teacher ${l.teacher} / AI ${l.ai}`).join('; ')}` : ''}` +
    `${m.lines.length > lines.length ? `\n      (${m.lines.length - lines.length} question(s) have no teacher verdict in cases.json: not scored)` : ''}`);
}

const s = scoreRun(outcomes);
const tick = (ok: boolean) => (ok ? 'meets target' : 'below target');
console.log(`
Question agreement:        ${s.agreement}   target 95% or more: ${tick(s.targets.agreement)}
False "correct":           ${s.falseCorrect}   target 2% or less (of answers the teacher marked wrong): ${tick(s.targets.falseCorrect)}
Unreadable marked ?:       ${s.unreadableAsked}   target every one: ${tick(s.targets.unreadable)}
? on readable answers:     ${s.unsureOnReadable}   (sent to the teacher; lower is better)
Mark within 1:             ${s.markWithin1}   target 90%: ${tick(s.targets.markWithin1)}${s.noSuggestion ? `   (${s.noSuggestion} hand-in(s) had a ? so no mark was suggested)` : ''}
Failed hand-ins:           ${s.failed} of ${s.cases}
Tokens:                    ${s.inputTokens} in, ${s.outputTokens} out, ${s.seconds} s in all`);
const priceIn = Number(flags['price-in']), priceOut = Number(flags['price-out']);
if (priceIn >= 0 && priceOut >= 0 && flags['price-in'] && flags['price-out']) {
  const cost = (s.inputTokens * priceIn + s.outputTokens * priceOut) / 1e6;
  const ran = s.cases - s.failed;
  console.log(`Cost at those prices:      $${cost.toFixed(4)}${ran ? `, about $${(cost / ran).toFixed(4)} per hand-in` : ''}`);
}
console.log('\nBy question type:');
for (const [k, v] of Object.entries(s.byType)) console.log(`  ${k.padEnd(16)} agreement ${v.agreement}; false "correct" ${v.falseCorrect}`);
console.log('By photo quality:');
for (const [k, v] of Object.entries(s.byPhoto)) console.log(`  ${k.padEnd(16)} agreement ${v.agreement}; false "correct" ${v.falseCorrect}`);

const runs = join(folder, 'runs');
mkdirSync(runs, { recursive: true });
const stamp = new Date().toISOString().slice(0, 16).replace(/[:T]/g, '-');
const model = (process.env.AI_MARKING_MODEL || process.env.AI_WORKSHEET_MODEL || 'default').replace(/[^\w.-]/g, '_');
const out = join(runs, `${stamp} ${model} ${MARKING_PROMPT_VERSION}.json`);
writeFileSync(out, JSON.stringify({ prompt: MARKING_PROMPT_VERSION, model, scores: s, outcomes }, null, 2));
console.log(`\nSaved: ${out}`);
