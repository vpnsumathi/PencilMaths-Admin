// Try "Read with AI" on one worksheet PDF from your own computer, without the website or the database.
// Prints the questions the AI found and, when there is an answer file in scripts/ai-read-expected/ for this
// worksheet code, how many answers it got right. Nothing is saved. Guide: Help/AI/04-read-with-ai.md.
//
//   cd web
//   npm run ai:read -- "C:\path\to\Y5 - A001.pdf"
//   npm run ai:read -- "C:\path\to\Y5 - A001.pdf" --skills "digits and their places; partitioning numbers"
//   npm run ai:read -- "C:\path\to\Y5 - A001.pdf" --lesson "Digits and their places" --save
//
// Needs GEMINI_API_KEY in web/.env.local. Each run uses one read from the free daily allowance.

import { readFileSync, existsSync, writeFileSync } from 'node:fs';
import { basename, dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { readWorksheetPdf, PROMPT_VERSION } from '../src/lib/ai/readWorksheet.ts';
import { normalizeAiQuestions, type DraftQuestion } from '../src/lib/ai/worksheetQuestions.ts';

// Arguments: the PDF path, plus --code X, --skills "a; b", --lesson "name" and --save.
const args = process.argv.slice(2);
const flags: Record<string, string> = {};
let pdfPath: string | undefined;
for (let i = 0; i < args.length; i++) {
  if (args[i] === '--save') flags.save = 'yes';
  else if (args[i].startsWith('--')) flags[args[i].slice(2)] = args[++i] ?? '';
  else pdfPath ??= args[i];
}
const flag = (name: string): string | undefined => flags[name];
if (!pdfPath || !existsSync(pdfPath)) {
  console.error('Give the path of a worksheet PDF, e.g.  npm run ai:read -- "C:\\path\\to\\Y5 - A001.pdf"');
  process.exit(1);
}

// "Y5 - A001.pdf" -> "Y5-A001"
const code = flag('code') ?? basename(pdfPath).replace(/\.pdf$/i, '').replace(/\s+/g, '');
const skills = (flag('skills') ?? 'digits and their places').split(';').map((s) => s.trim().toLowerCase()).filter(Boolean);
const lessonName = flag('lesson') ?? '';

console.log(`Reading ${basename(pdfPath)} as ${code} with ${process.env.AI_PROVIDER || 'gemini'} (prompt ${PROMPT_VERSION})…`);
console.log(`Skill list given to the AI: ${skills.join('; ') || '(none)'}\n`);

const pdf = readFileSync(pdfPath);
const result = await readWorksheetPdf(pdf.buffer.slice(pdf.byteOffset, pdf.byteOffset + pdf.byteLength) as ArrayBuffer, {
  code, lessonName, subject: 'Maths', year: 'Year 5', skills,
});
console.log(`Model ${result.model}: ${result.inputTokens} tokens in, ${result.outputTokens} out, ${result.seconds} s\n`);
if (result.status !== 'ok') {
  console.error(`${result.status.toUpperCase()}: ${result.error}`);
  if (result.raw) console.error(JSON.stringify(result.raw, null, 2).slice(0, 2000));
  process.exit(1);
}

const { questions, notes } = normalizeAiQuestions(result.reading, skills);
if (!result.reading.readable) console.log(`The AI says the sheet can't be read: ${result.reading.problem}`);
const answerOf = (q: DraftQuestion) => q.answer_type === 'working' ? `(working) ${q.marking_notes ?? ''}` : q.answer.value ?? '';

// Compare with the answer file, if there is one.
const squash = (s: string) => s.toLowerCase().replace(/[\s,.)(]/g, '');
const here = dirname(fileURLToPath(import.meta.url));
const expectedFile = join(here, 'ai-read-expected', `${code}.json`);
const expected: Map<string, string[]> | null = existsSync(expectedFile)
  ? new Map((JSON.parse(readFileSync(expectedFile, 'utf8')).questions as { label: string; accept: string[] }[])
      .map((e) => [e.label.toLowerCase(), e.accept.map(squash)]))
  : null;
const verdict = (q: DraftQuestion) => {
  const want = expected?.get(q.label.toLowerCase());
  if (!expected) return '';
  if (!want) return 'extra?';
  const given = [q.answer.value ?? '', ...q.accepted_forms].map(squash).filter(Boolean);
  return given.some((g) => want.includes(g)) ? 'right' : 'WRONG';
};

console.table(questions.map((q) => ({
  label: q.label,
  question: q.text.length > 60 ? `${q.text.slice(0, 57)}…` : q.text,
  type: q.answer_type,
  answer: answerOf(q),
  marks: q.marks,
  skill: [q.skill ?? '', ...q.extra_skills].filter(Boolean).join(' + '),
  diff: q.difficulty ?? '',
  ...(expected ? { check: verdict(q) } : {}),
})));

console.log(`\n${questions.length} questions, ${questions.reduce((n, q) => n + q.marks, 0)} marks.`);
if (expected) {
  const found = new Set(questions.map((q) => q.label.toLowerCase()));
  const right = questions.filter((q) => verdict(q) === 'right').length;
  const missing = [...expected.keys()].filter((l) => !found.has(l));
  console.log(`Answer check against ${basename(expectedFile)}: ${right} of ${expected.size} right.` +
    (missing.length ? ` Missing: ${missing.join(', ')}.` : ''));
}
if (result.reading.problem) console.log(`\nThe AI says: ${result.reading.problem}`);
for (const n of notes) console.log(`Note: ${n}`);

if (flags.save) {
  const out = pdfPath.replace(/\.pdf$/i, '') + '.ai-read.json';
  writeFileSync(out, JSON.stringify({ code, model: result.model, prompt: PROMPT_VERSION, questions, notes, raw: result.raw }, null, 2));
  console.log(`\nSaved to ${out}`);
}
