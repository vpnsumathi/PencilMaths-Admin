// AI first-pass marking (Help/AI/12-ai-marking.md): the prompt, the answer shape, and the checks on what comes back.
// Pure code (no server, no database), so it can be tested with `npm test` and reused by the eval script.
//
// The AI is given the worksheet's approved answer key and the student's submitted pages, never the student's name.
// It judges each question as correct, incorrect, partly (some marks), not answered, or unsure. Unsure is the safe
// answer for anything it can't read: the teacher decides those. Everything it says is a draft for the teacher.
import { givesAnswerAway } from './tips.ts';

export const MARKING_PROMPT_VERSION = 'mark-handin-v1'; // change this whenever markingPrompt or the schema changes

export const VERDICTS = ['correct', 'incorrect', 'partly', 'not_answered', 'unsure'] as const;
export type Verdict = (typeof VERDICTS)[number];
const MAX_COMMENT = 200;

// One question of the approved answer key, as ai_check_start gives it.
export type KeyQuestion = {
  position: number; label: string; question_version_id: string; text: string; answer_type: string;
  answer: { value?: string; units?: string; tolerance?: number | string; choices?: string[] };
  accepted_forms: string[]; marks: number; marking_notes: string | null; skill: string | null;
};
// One checked line, as saved in homework_ai_checks.result and shown on the marking page.
export type MarkLine = {
  position: number; label: string; question_version_id: string; skill: string | null;
  verdict: Verdict; marks: number | null; max_marks: number; comment: string; wrote: string; page: number;
};
export type Marking = {
  readable: boolean; problem: string; lines: MarkLine[];
  total: number; out_of: number; unsure: number; notes: string[];
};
export type MarkingInfo = { code: string; subject: string; year: string; files: number };

export const MARKING_SCHEMA = {
  type: 'object',
  required: ['readable', 'problem', 'questions'],
  properties: {
    readable: { type: 'boolean', description: 'false if the pages are not this worksheet, or cannot be read at all' },
    problem: { type: 'string', description: 'why not, or anything the teacher should check; "" if none' },
    questions: {
      type: 'array',
      items: {
        type: 'object',
        required: ['label', 'wrote', 'verdict', 'marks', 'comment', 'page'],
        properties: {
          label: { type: 'string', description: 'the question label exactly as in the answer key' },
          wrote: { type: 'string', description: 'the pupil\'s final answer, copied as written; "" if none' },
          verdict: { type: 'string', enum: [...VERDICTS] },
          marks: { type: 'number', description: 'marks earned' },
          comment: { type: 'string', description: 'one short kind sentence for the pupil, only for incorrect or partly; otherwise ""' },
          page: { type: 'integer', description: 'page of the hand-in the answer is on (1 = first page), 0 if not found' },
        },
      },
    },
  },
} as const;

// The answer as a teacher would write it: "3,500", "12 cm (± 0.5)", "B".
export function answerText(q: Pick<KeyQuestion, 'answer_type' | 'answer'>) {
  const a = q.answer ?? {};
  if (q.answer_type === 'working') return '(see marking notes)';
  const value = String(a.value ?? '').trim();
  const units = a.units ? ` ${String(a.units).trim()}` : '';
  const tolerance = a.tolerance !== undefined && a.tolerance !== null && String(a.tolerance) !== '' ? ` (± ${a.tolerance})` : '';
  return `${value}${units}${tolerance}`;
}

const oneLine = (s: string | null | undefined) => (s ?? '').replace(/\s+/g, ' ').trim();

export function markingPrompt(w: MarkingInfo, key: KeyQuestion[]) {
  const rows = key.map((q) => [
    `Q ${q.label}`,
    `question: ${oneLine(q.text)}`,
    `answer: ${answerText(q)}`,
    q.accepted_forms.length ? `also accept: ${q.accepted_forms.map(oneLine).join(' | ')}` : '',
    q.answer_type === 'multiple_choice' && q.answer.choices?.length ? `choices: ${q.answer.choices.join(' | ')}` : '',
    `marks: ${q.marks}`,
    q.marking_notes ? `marking notes: ${oneLine(q.marking_notes)}` : '',
  ].filter(Boolean).join('\n  ')).join('\n');
  return `The attached ${w.files === 1 ? 'file is' : `${w.files} files are`} a pupil's completed homework: worksheet ${w.code} (${w.subject}, ${w.year}).
Photos or scans of their work, in order: page 1 is the first page of the first file.
Check every question in the answer key below against what the pupil wrote. Give exactly one entry per question,
with the label exactly as in the key, in the same order.

- wrote: the pupil's final answer, copied as written (e.g. "3,450"). "" if there is none.
- verdict:
  correct      the final answer matches the answer or an "also accept" form. Ignore spaces, commas in numbers,
               and missing units unless the marking notes ask for units.
  incorrect    an answer is given and it is wrong.
  partly       only for questions worth more than 1 mark: some marks are earned under the marking notes
               (e.g. a correct method with a slip at the end).
  not_answered the question is blank, or only crossed out.
  unsure       you cannot read the writing, cannot find the question, or cannot tell which answer is the final one.
               Never guess: if in doubt, use unsure. The teacher will decide.
- marks: full marks for correct; 0 for incorrect, not_answered and unsure; in between for partly.
- comment: only for incorrect or partly: one short, kind sentence for the pupil (${w.year}) about the first wrong step,
  e.g. "Check which digit is in the hundreds column." Never give the correct answer and never work it out for
  them. "" for every other verdict.
- page: the page of the hand-in where the answer is (1 for the first page). 0 if not found.

Judge only what is written on the pages. If a name or other personal detail is visible, do not repeat it.
If the pages are not this worksheet, or cannot be read at all, set readable false and say why in "problem".
Use "problem" also for anything the teacher should check (an answer that could be argued, a page missing).
Otherwise "".

Answer key:
${rows}`;
}

// "Q2a", "2(a)", " 2A. " all mean the key's "2a".
export const normLabel = (s: unknown) => String(s ?? '').toLowerCase().replace(/^\s*(question|q)\s*/, '').replace(/[\s().:]/g, '');
const half = (n: number) => Math.round(n * 2) / 2;

// The AI's answer turned into one line per question of the key, with every value checked: a question the AI left out,
// or judged in a way we can't use, becomes "unsure"; marks follow the verdict and stay within the question's marks; a
// comment that gives away the answer is removed. Notes say what was changed, for the teacher.
export function checkMarking(raw: unknown, key: KeyQuestion[]): Marking {
  const r = (raw && typeof raw === 'object' ? raw : {}) as { readable?: unknown; problem?: unknown; questions?: unknown };
  const given = Array.isArray(r.questions) ? r.questions as Record<string, unknown>[] : [];
  const byLabel = new Map<string, Record<string, unknown>>();
  let extra = 0;
  const known = new Set(key.map((q) => normLabel(q.label)));
  for (const g of given) {
    const l = normLabel(g?.label);
    if (!known.has(l)) extra++;
    else if (!byLabel.has(l)) byLabel.set(l, g);
  }

  const notes: string[] = [];
  let missing = 0, hidden = 0, fixed = 0;
  const lines = key.map((q): MarkLine => {
    const g = byLabel.get(normLabel(q.label));
    const max = Math.max(1, Number(q.marks) || 1);
    const base = { position: q.position, label: q.label, question_version_id: q.question_version_id, skill: q.skill, max_marks: max };
    if (!g) {
      missing++;
      return { ...base, verdict: 'unsure', marks: null, comment: '', wrote: '', page: 0 };
    }
    let verdict: Verdict = VERDICTS.includes(g.verdict as Verdict) ? g.verdict as Verdict : 'unsure';
    let marks: number | null = Number.isFinite(Number(g.marks)) ? half(Number(g.marks)) : null;
    if (verdict === 'correct') marks = max;
    else if (verdict === 'incorrect' || verdict === 'not_answered') marks = 0;
    else if (verdict === 'unsure') marks = null;
    else if (marks === null || marks <= 0 || marks >= max) {
      // "partly" needs marks strictly between 0 and full marks; anything else is the teacher's call.
      verdict = 'unsure';
      marks = null;
      fixed++;
    }
    const wrote = oneLine(String(g.wrote ?? '')).slice(0, 120);
    let comment = verdict === 'incorrect' || verdict === 'partly' ? oneLine(String(g.comment ?? '')) : '';
    if (comment.length > MAX_COMMENT) comment = `${comment.slice(0, MAX_COMMENT - 1).replace(/\s+\S*$/, '')}…`;
    if (comment && givesAnswerAway(comment, [String(q.answer?.value ?? ''), ...q.accepted_forms])) {
      comment = '';
      hidden++;
    }
    const page = Number.isInteger(Number(g.page)) && Number(g.page) > 0 ? Number(g.page) : 0;
    return { ...base, verdict, marks, comment, wrote, page };
  });

  if (missing) notes.push(`The AI did not judge ${missing} question${missing === 1 ? '' : 's'}: marked ? for you to decide.`);
  if (fixed) notes.push(`${fixed} part-mark answer${fixed === 1 ? ' was' : 's were'} not possible and became ?.`);
  if (hidden) notes.push(`${hidden} comment${hidden === 1 ? '' : 's'} gave the answer away and ${hidden === 1 ? 'was' : 'were'} removed.`);
  if (extra) notes.push(`The AI answered ${extra} question${extra === 1 ? '' : 's'} that ${extra === 1 ? 'is' : 'are'} not in the answer key (left out).`);

  const readable = r.readable !== false;
  return {
    readable,
    problem: oneLine(typeof r.problem === 'string' ? r.problem : '').slice(0, 300),
    lines,
    ...totals(lines),
    notes,
  };
}

// Marks so far, out of the key's total, and how many lines are still ? (not counted: a ? never becomes 0 by itself).
export function totals(lines: Pick<MarkLine, 'verdict' | 'marks' | 'max_marks'>[]) {
  return {
    total: half(lines.reduce((s, l) => s + (l.verdict === 'unsure' ? 0 : l.marks ?? 0), 0)),
    out_of: lines.reduce((s, l) => s + l.max_marks, 0),
    unsure: lines.filter((l) => l.verdict === 'unsure').length,
  };
}

// The homework's mark from the questions' marks: scaled when the homework's "Mark out of" differs from the key's total
// (e.g. 7 of 14 on a homework out of 10 is 5), to the nearest half mark. null while a line is still ?.
export function suggestedMark(lines: Pick<MarkLine, 'verdict' | 'marks' | 'max_marks'>[], maxMark: number | null) {
  const t = totals(lines);
  if (t.unsure > 0 || t.out_of === 0) return null;
  if (!maxMark || maxMark === t.out_of) return t.total;
  return Math.min(maxMark, half((t.total * maxMark) / t.out_of));
}

// Marks that go with a verdict the teacher picks on the marking page (they can still change part marks).
export function marksFor(verdict: Verdict, max: number, current: number | null) {
  if (verdict === 'correct') return max;
  if (verdict === 'incorrect' || verdict === 'not_answered') return 0;
  if (verdict === 'unsure') return null;
  return current !== null && current > 0 && current < max ? current : max > 1 ? half(max / 2) : 0.5;
}
