import 'server-only';
import { MARKING_SCHEMA } from './marking.ts';
import { TIPS_PROMPT_VERSION, TIPS_SCHEMA, cleanTips, tipsPrompt, type AiTip, type TipArea } from './tips.ts';
import { AI_READING_SCHEMA, type AiReading } from './worksheetQuestions.ts';

// Reads one worksheet PDF with an AI model and returns its questions (AI plan stage 1 step 2b; Help/AI/04-read-with-ai.md).
// Also "Build with AI": new practice questions like the worksheet's (buildSimilarQuestions; Help/AI/09-build-with-ai.md),
// and tips for each area of a revision pack (writeAreaTips; Help/AI/08-revision-packs.md section 10, text only, no PDF),
// and AI first-pass marking of a student's submitted pages (checkHomeworkPages; Help/AI/12-ai-marking.md).
// The PDF goes to the model as a file (it sees the pages as images, so coloured or highlighted digits count), and the
// answer must follow AI_READING_SCHEMA, so it can be turned into a draft without guessing. Nothing is saved here:
// the caller saves the draft and the log line (record_worksheet_ai_read).
//
// Settings (web/.env.local, and Vercel when it goes online):
//   AI_PROVIDER         optional. "gemini" (the default and, for now, the only one).
//   GEMINI_API_KEY      required for gemini. From Google AI Studio (aistudio.google.com, "Get API key").
//   AI_WORKSHEET_MODEL  optional. Default gemini-3.8-flash.
//   AI_FALLBACK_MODEL   optional. Used when the main model is too busy (Google's "high demand"). Default
//                       gemini-3.5-flash. Set it to "none" to only ever use the main model.
//   AI_THINKING         optional. How long the model thinks first: LOW, MEDIUM (default) or HIGH. Higher can be
//                       more accurate but slower; HIGH may not finish within the time limit.
//   AI_MARKING_MODEL    optional. The model for AI marking only (default: AI_WORKSHEET_MODEL), so the evals can
//                       compare models without changing the worksheet reading.
//
// Google's free tier may use what we send to improve its products, so only blank worksheets, question texts and
// STAFF-MADE test hand-ins on Staging go through this, never real student work (decision 9 Dec 2026). Before
// Production: a paid provider that does not train on what it is sent, then the marking evals again.

export const PROMPT_VERSION = 'read-worksheet-v2'; // change this whenever the prompt below changes (kept in the log)
export const BUILD_PROMPT_VERSION = 'build-similar-v1'; // the same, for buildingPrompt
export const MAX_BUILD = 15; // questions per Build with AI press (keeps the answer short enough to finish in time)
export const DEFAULT_GEMINI_MODEL = 'gemini-3.8-flash';
export const DEFAULT_FALLBACK_MODEL = 'gemini-3.5-flash';
const GEMINI_URL = 'https://generativelanguage.googleapis.com/v1beta/models';
const TIMEOUT_MS = 110_000; // the Worksheet review page allows 120 seconds (maxDuration)
// Gemini takes at most 20 MB per request, and a PDF grows by a third when sent as text (base64): 14 MB leaves room.
const MAX_PDF_BYTES = 14 * 1024 * 1024;

export type WorksheetInfo = { code: string; lessonName: string; subject: string; year: string; skills: string[] };
type Usage = { model: string; inputTokens: number; outputTokens: number; seconds: number };
export type ReadResult =
  | ({ status: 'ok'; reading: AiReading; raw: unknown } & Usage)
  | ({ status: 'refused' | 'failed'; error: string; raw: unknown } & Usage);
export type TipsResult =
  | ({ status: 'ok'; tips: AiTip[]; dropped: number[]; promptVersion: string; raw: unknown } & Usage)
  | ({ status: 'refused' | 'failed'; error: string; raw: unknown } & Usage);
export type JsonResult =
  | ({ status: 'ok'; json: unknown; raw: unknown } & Usage)
  | ({ status: 'refused' | 'failed'; error: string; raw: unknown } & Usage);
export type AiFile = { mimeType: string; data: ArrayBuffer }; // a PDF or a photo
type AskOptions = { schema: object; maxOutputTokens: number; timeoutMs: number; thinking: string; model?: string };
const PDF_TASK = (): AskOptions => ({
  schema: AI_READING_SCHEMA, maxOutputTokens: 32000, timeoutMs: TIMEOUT_MS,
  // The default (HIGH) thinks for over a minute on a 3-page worksheet; MEDIUM is enough to work out the answers.
  thinking: process.env.AI_THINKING?.trim().toUpperCase() || 'MEDIUM',
});

export function readingPrompt(w: WorksheetInfo) {
  const skills = w.skills.length
    ? `Skills: choose each question's main skill from this list (copy it exactly), or "" if none fits. In extra_skills,
  list up to 3 more skills from the same list that the question also needs; [] if none. Do not invent skills.
${w.skills.map((s) => `  - ${s}`).join('\n')}`
    : 'Skills: there is no skill list yet. Give each question a short main skill in lower case (2 to 5 words, e.g. "rounding to the nearest 10") and extra_skills [].';
  return `This PDF is the homework worksheet ${w.code}${w.lessonName ? ` for the lesson "${w.lessonName}"` : ''} (${w.subject}, ${w.year}).
Write down every question a student must answer, in the order printed.

- label: the number as printed (1, 2, 3a, 3b). One entry per answer the student writes: a question with parts
  (a), (b) is one entry per part, and a table or "match" question is one entry per row, labelled 7a, 7b… in order
  if the sheet has no letters. Repeat the shared wording in each part's text so it makes sense on its own.
- text: the question as printed, with the numbers it needs. Leave out story wording that does not change the maths.
  If a diagram, table, colour or highlight matters, describe it in words (e.g. "the highlighted digit is the 2 in
  62,195"). Do not include the answer.
- answer_type and answer: work out the correct answer yourself and check it.
  number = a number, written as on the sheet (e.g. 93,670), units in "units"; fraction = a fraction like 3/4;
  expression = algebra like 2x + 6; multiple_choice = the correct option exactly as one of "choices" (True/False
  questions are multiple_choice with choices ["True", "False"]; lettered options keep their letter, e.g. "a) 245,000");
  short_text = a word or phrase; working = "show that", "explain", or a drawing: answer "" and the mark scheme in marking_notes.
- accepted_forms: other ways of writing the same correct answer a teacher would accept (93670, the letter on its
  own, 0.75 for 3/4). [] if none.
- marks: the marks printed next to the question, with marks_printed true. If no marks are printed, 1 and marks_printed false.
- ${skills}
- difficulty: 1 = recall a fact or do one routine step; 2 = apply a method in a few steps; 3 = reason, explain,
  or solve a problem in context.

If this is not a worksheet with questions, or the pages can't be read, set readable false and say why in "problem".
Use "problem" also for anything the teacher should check (an answer that could be argued, a part you could not
read). Otherwise "".`;
}

// A question already in the bank, shown to the AI as an example (and so it doesn't repeat it).
export type ExampleQuestion = { text: string; answer_type: string; answer?: string; marks: number; skill: string | null; difficulty: number | null };

// The prompt for Build with AI. Pure (no server code), so it can be tested.
export function buildingPrompt(w: WorksheetInfo, examples: ExampleQuestion[], count: number) {
  const skills = w.skills.length
    ? `Use only these skills (copy exactly) for skill and extra_skills, and mostly the ones the examples use:
${w.skills.map((s) => `  - ${s}`).join('\n')}`
    : 'There is no skill list yet: use the same skill names as the examples.';
  const list = examples.map((q, i) => `${i + 1}. ${q.text.replace(/\s+/g, ' ').trim()} [${q.answer_type}${q.answer ? `, answer ${q.answer}` : ''}; ${q.marks} mark${q.marks === 1 ? '' : 's'}; skill ${q.skill ?? 'none'}; difficulty ${q.difficulty ?? '?'}]`).join('\n');
  return `This PDF is the homework worksheet ${w.code}${w.lessonName ? ` for the lesson "${w.lessonName}"` : ''} (${w.subject}, ${w.year}).
Its questions, already checked by a teacher, are listed below. Write ${count} NEW practice questions for the same
lesson: the same kinds of question, skills and level, but different numbers, words and contexts. A student who did
the worksheet should get useful extra practice, not the same questions again.

Rules:
- Do not repeat or lightly reword any question below. Each new question must be different from the others too.
- Text only: a question must make sense with no picture, diagram, grid or colour. Write any table in words.
- Keep the difficulty spread like the worksheet's (more 1s and 2s than 3s), from easier to harder.
- Work out each answer yourself and check it twice. answer_type, answer, units, choices and accepted_forms work as
  on a worksheet: number, fraction, expression, multiple_choice (answer is exactly one of "choices"), short_text, or
  working (answer "" and the mark scheme in marking_notes).
- label: 1, 2, 3 in order. marks: 1 to 4, like the similar worksheet question, with marks_printed true.
- ${skills}
- difficulty: 1 = recall a fact or do one routine step; 2 = apply a method in a few steps; 3 = reason, explain, or
  solve a problem in context.
- readable: true. problem: anything the teacher should check, otherwise "".

The worksheet's questions:
${list}`;
}

export async function readWorksheetPdf(pdf: ArrayBuffer, w: WorksheetInfo): Promise<ReadResult> {
  return askAi(pdf, readingPrompt(w), 'read this worksheet');
}

export async function buildSimilarQuestions(pdf: ArrayBuffer, w: WorksheetInfo, examples: ExampleQuestion[], count: number): Promise<ReadResult> {
  const n = Math.min(Math.max(Math.round(count) || 5, 1), MAX_BUILD);
  return askAi(pdf, buildingPrompt(w, examples, n), 'write questions for this worksheet');
}

async function askAi(pdf: ArrayBuffer, prompt: string, task: string): Promise<ReadResult> {
  const r = await askProvider([{ mimeType: 'application/pdf', data: pdf }], prompt, task, PDF_TASK());
  if (r.status !== 'ok') return r;
  const reading = r.json as AiReading;
  if (typeof reading !== 'object' || !Array.isArray(reading?.questions)) {
    return { ...r, status: 'failed', error: 'The AI answer could not be read.', raw: r.raw };
  }
  return { ...r, status: 'ok', reading, raw: reading };
}

// Tips for a revision pack: text only (no PDF, no student details), short, so LOW thinking and 45 seconds are plenty
// (the pack page allows 60). The tips are checked by cleanTips before anything is saved.
export async function writeAreaTips(subject: string, year: string, areas: TipArea[]): Promise<TipsResult> {
  const r = await askProvider([], tipsPrompt(subject, year, areas), 'write tips for this pack',
    { schema: TIPS_SCHEMA, maxOutputTokens: 4000, timeoutMs: 45_000, thinking: 'LOW' });
  if (r.status !== 'ok') return r;
  const { tips, dropped } = cleanTips(r.json, areas);
  return { ...r, status: 'ok', tips, dropped, promptVersion: TIPS_PROMPT_VERSION };
}

// AI first-pass marking: the student's pages (PDFs and photos, in hand-in order) and the prompt from marking.ts, which
// holds the answer key. markHandin.ts checks the answer (checkMarking) before anything is saved. The marking page
// allows 120 seconds, and the files are fetched from Drive first, so the AI gets 100.
export const MARKING_TIMEOUT_MS = 100_000;
export async function checkHomeworkPages(files: AiFile[], prompt: string): Promise<JsonResult> {
  return askProvider(files, prompt, 'check this homework', {
    schema: MARKING_SCHEMA, maxOutputTokens: 16000, timeoutMs: MARKING_TIMEOUT_MS,
    thinking: process.env.AI_THINKING?.trim().toUpperCase() || 'MEDIUM',
    model: process.env.AI_MARKING_MODEL?.trim() || undefined,
  });
}

async function askProvider(files: AiFile[], prompt: string, task: string, opts: AskOptions): Promise<JsonResult> {
  const provider = process.env.AI_PROVIDER?.trim().toLowerCase() || 'gemini';
  if (provider !== 'gemini') {
    return { status: 'failed', error: `AI_PROVIDER "${provider}" is not set up in this version. Use gemini.`, raw: null, model: provider, inputTokens: 0, outputTokens: 0, seconds: 0 };
  }
  return askGemini(files, prompt, task, opts);
}

// Gemini generateContent (REST, no extra package). Docs: ai.google.dev/api/generate-content
async function askGemini(files: AiFile[], prompt: string, task: string, opts: AskOptions): Promise<JsonResult> {
  const model = opts.model || process.env.AI_WORKSHEET_MODEL?.trim() || DEFAULT_GEMINI_MODEL;
  const key = process.env.GEMINI_API_KEY?.trim();
  const started = Date.now();
  const none = { model, inputTokens: 0, outputTokens: 0 };
  const took = () => Math.round((Date.now() - started) / 100) / 10;
  if (!key) return { status: 'failed', error: 'The AI is not set up: add GEMINI_API_KEY to the app settings.', raw: null, ...none, seconds: 0 };
  const bytes = files.reduce((n, f) => n + f.data.byteLength, 0);
  if (bytes > MAX_PDF_BYTES) {
    const size = `${Math.round(bytes / 1048576)} MB; the most is 14 MB`;
    return { status: 'failed', error: task.startsWith('check') ? `The submitted files are too big for the AI (${size}). Mark this one by hand.` : `The PDF is too big for the AI (${size}). Save a smaller copy, or type the questions by hand.`, raw: null, ...none, seconds: 0 };
  }

  // Google answers 503 "high demand" (or 500) when the model is busy, often on the free tier. Then: wait and try
  // the same model once more, then the fallback model once. All tries share one time limit.
  const fallback = process.env.AI_FALLBACK_MODEL?.trim() || DEFAULT_FALLBACK_MODEL;
  const tries = fallback.toLowerCase() === 'none' || fallback === model ? [model, model] : [model, model, fallback];
  const signal = AbortSignal.timeout(opts.timeoutMs);
  const request = JSON.stringify({
        contents: [{
          role: 'user',
          parts: [
            ...files.map((f) => ({ inlineData: { mimeType: f.mimeType, data: Buffer.from(f.data).toString('base64') } })),
            { text: prompt },
          ],
        }],
        generationConfig: {
          responseMimeType: 'application/json', responseJsonSchema: opts.schema, maxOutputTokens: opts.maxOutputTokens,
          thinkingConfig: { thinkingLevel: opts.thinking },
        },
      });
  let res: Response | null = null;
  try {
    for (let i = 0; i < tries.length; i++) {
      if (i > 0) await new Promise((r) => setTimeout(r, 2000 * i));
      res = await fetch(`${GEMINI_URL}/${encodeURIComponent(tries[i])}:generateContent`, {
        method: 'POST', headers: { 'content-type': 'application/json', 'x-goog-api-key': key }, signal, body: request,
      });
      if (res.status !== 503 && res.status !== 500) break;
      console.warn(`AI: ${tries[i]} is busy (HTTP ${res.status}), try ${i + 1} of ${tries.length}`);
    }
  } catch (e) {
    console.error(`AI (gemini) failed to ${task}:`, e);
    const timedOut = e instanceof Error && (e.name === 'TimeoutError' || e.name === 'AbortError');
    return { status: 'failed', error: timedOut ? `The AI took too long (over ${Math.round(opts.timeoutMs / 1000)} seconds). Try again${files.length ? ', or set AI_THINKING=LOW' : ''}.` : 'Could not reach the AI service.', raw: null, ...none, seconds: took() };
  }

  if (!res) return { status: 'failed', error: 'Could not reach the AI service.', raw: null, ...none, seconds: took() };
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  const body: any = await res.json().catch(() => null);
  if (!res.ok) {
    const msg: string = body?.error?.message ?? `HTTP ${res.status}`;
    const error =
      res.status === 429 ? 'The AI is busy or today\'s free allowance is used up. Try again later (the free tier resets at 8 am UK time).'
      : res.status === 403 || /API key/i.test(msg) ? `Google refused the AI key (GEMINI_API_KEY). Google said: ${msg}`
      : res.status === 503 || res.status === 500 ? 'Google\'s AI is very busy right now (it tried 3 times). Try again in a few minutes.'
      : res.status === 404 ? `The AI model "${model}" was not found (AI_WORKSHEET_MODEL${opts.model ? " / AI_MARKING_MODEL" : ""}).`
      : `The AI service said: ${msg}`;
    return { status: 'failed', error, raw: { http: res.status, error: body?.error ?? null }, ...none, seconds: took() };
  }

  const meta = body?.usageMetadata ?? {};
  const usage: Usage = {
    model: body?.modelVersion ?? model,
    inputTokens: meta.promptTokenCount ?? 0,
    outputTokens: (meta.candidatesTokenCount ?? 0) + (meta.thoughtsTokenCount ?? 0), // thinking is billed as output
    seconds: took(),
  };
  const blocked = body?.promptFeedback?.blockReason;
  const cand = body?.candidates?.[0];
  const finish: string | undefined = cand?.finishReason;
  if (blocked || ['SAFETY', 'PROHIBITED_CONTENT', 'BLOCKLIST', 'SPII', 'RECITATION', 'IMAGE_SAFETY'].includes(finish ?? '')) {
    return { status: 'refused', error: `The AI declined to ${task}.`, raw: { blockReason: blocked ?? null, finishReason: finish ?? null }, ...usage };
  }
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  const text = ((cand?.content?.parts ?? []) as any[]).filter((p) => !p.thought && typeof p.text === 'string').map((p) => p.text).join('');
  if (finish === 'MAX_TOKENS') {
    return { status: 'failed', error: task.startsWith('read') ? 'The worksheet is too long for one read. Split it, or type the rest by hand.' : task.startsWith('write tips') || task.startsWith('check') ? 'The AI\'s answer was too long. Try again.' : 'The AI\'s answer was too long. Ask for fewer questions.', raw: { finishReason: finish, text }, ...usage };
  }
  if (finish !== 'STOP' || !text) {
    return { status: 'failed', error: `The AI stopped without an answer (${finish ?? 'no reason given'}).`, raw: { finishReason: finish ?? null, text }, ...usage };
  }
  let json: unknown;
  try {
    json = JSON.parse(text);
  } catch {
    return { status: 'failed', error: 'The AI answer could not be read.', raw: { finishReason: finish, text }, ...usage };
  }
  return { status: 'ok', json, raw: json, ...usage };
}
