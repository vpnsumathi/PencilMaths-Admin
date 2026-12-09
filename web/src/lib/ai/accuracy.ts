// How close the AI's reading of a worksheet was to what the teacher approved (AI plan stage 1 step 3a;
// Help/AI/06-accuracy-and-search.md). Pure functions, so they can be unit tested (accuracy.test.ts).
//
// Questions are matched by label (1, 2a…). For each matched question we check, field by field, whether the teacher
// kept what the AI wrote. The answer counts as right when the approved answer is the AI's answer or one of the
// forms the AI said to accept, ignoring spaces, commas and case ("93,670" = "93670", "d) 2000" = "D)2000").

import { normalizeAiQuestions, type AiReading, type AnswerType, type DraftQuestion } from './worksheetQuestions.ts';

export type FieldName = 'answer' | 'answer_type' | 'marks' | 'skill' | 'extra_skills' | 'difficulty' | 'text';
export const FIELD_LABELS: Record<FieldName, string> = {
  answer: 'Answer', answer_type: 'Answer type', marks: 'Marks', skill: 'Main skill', extra_skills: 'Extra skills',
  difficulty: 'Difficulty', text: 'Question text',
};
const FIELDS = Object.keys(FIELD_LABELS) as FieldName[];

export type QuestionCheck = {
  label: string;
  type: AnswerType;                 // the approved answer type (or the AI's, for an extra question)
  status: 'kept' | 'changed' | 'missing' | 'extra';
  changed: FieldName[];             // fields the teacher changed
  ai?: string;                      // the AI's answer, when the answer changed
  approved?: string;                // the approved answer, when the answer changed
};
export type Tally = { right: number; of: number };
export type SheetAccuracy = {
  questions: QuestionCheck[];
  approved: number;                 // questions in the approved version
  found: number;                    // questions the AI wrote
  matched: number;                  // in both
  fields: Record<FieldName, Tally>; // over matched questions (answer: only those with a written answer)
  answersByType: Partial<Record<AnswerType, Tally>>;
};

export const squash = (s: string | null | undefined) => (s ?? '').toLowerCase().replace(/[\s,]/g, '');
const words = (s: string) => s.toLowerCase().replace(/[^a-z0-9]+/g, ' ').trim();
const sameSet = (a: string[], b: string[]) => a.length === b.length && a.every((x) => b.includes(x));

function answerRight(ai: DraftQuestion, ok: DraftQuestion) {
  const want = squash(ok.answer.value);
  return [ai.answer.value, ...ai.accepted_forms].some((f) => squash(f) === want);
}

export function compareSheet(aiQuestions: DraftQuestion[], approved: DraftQuestion[]): SheetAccuracy {
  const key = (q: DraftQuestion) => q.label.trim().toLowerCase();
  const byLabel = new Map(aiQuestions.map((q) => [key(q), q]));
  const fields = Object.fromEntries(FIELDS.map((f) => [f, { right: 0, of: 0 }])) as Record<FieldName, Tally>;
  const answersByType: SheetAccuracy['answersByType'] = {};
  const questions: QuestionCheck[] = [];
  const count = (f: FieldName, right: boolean) => { fields[f].of++; if (right) fields[f].right++; };

  for (const ok of approved) {
    const ai = byLabel.get(key(ok));
    if (!ai) { questions.push({ label: ok.label, type: ok.answer_type, status: 'missing', changed: [] }); continue; }
    byLabel.delete(key(ok));
    const changed: FieldName[] = [];
    const check = (f: FieldName, right: boolean) => { count(f, right); if (!right) changed.push(f); };

    check('answer_type', ai.answer_type === ok.answer_type);
    if (ok.answer_type !== 'working') {
      const right = answerRight(ai, ok);
      check('answer', right);
      const t = (answersByType[ok.answer_type] ??= { right: 0, of: 0 });
      t.of++; if (right) t.right++;
    }
    check('marks', ai.marks === ok.marks);
    check('skill', (ai.skill ?? null) === (ok.skill ?? null));
    check('extra_skills', sameSet(ai.extra_skills ?? [], ok.extra_skills ?? []));
    check('difficulty', (ai.difficulty ?? null) === (ok.difficulty ?? null));
    check('text', words(ai.text) === words(ok.text));

    questions.push({
      label: ok.label, type: ok.answer_type, status: changed.length ? 'changed' : 'kept', changed,
      ...(changed.includes('answer') ? { ai: ai.answer.value ?? '', approved: ok.answer.value ?? '' } : {}),
    });
  }
  for (const ai of byLabel.values()) questions.push({ label: ai.label, type: ai.answer_type, status: 'extra', changed: [] });

  return {
    questions, approved: approved.length, found: aiQuestions.length,
    matched: approved.length - questions.filter((q) => q.status === 'missing').length, fields, answersByType,
  };
}

// The AI's questions as they were saved into the draft (the same tidy-up as Read with AI, without the skill-list
// filter, so a skill the AI made up counts as a skill the teacher had to change).
export function aiQuestionsFromRaw(raw: unknown): DraftQuestion[] {
  const reading = raw as AiReading | null;
  if (!reading || !Array.isArray(reading.questions)) return [];
  return normalizeAiQuestions(reading, []).questions;
}

// Adds sheets together for the summary line.
export function addUp(sheets: SheetAccuracy[]) {
  const total = (pick: (s: SheetAccuracy) => Tally | undefined): Tally =>
    sheets.reduce((t, s) => { const x = pick(s); return x ? { right: t.right + x.right, of: t.of + x.of } : t; }, { right: 0, of: 0 });
  const types = [...new Set(sheets.flatMap((s) => Object.keys(s.answersByType)))] as AnswerType[];
  return {
    sheets: sheets.length,
    approved: sheets.reduce((n, s) => n + s.approved, 0),
    found: sheets.reduce((n, s) => n + s.found, 0),
    missing: sheets.reduce((n, s) => n + s.questions.filter((q) => q.status === 'missing').length, 0),
    extra: sheets.reduce((n, s) => n + s.questions.filter((q) => q.status === 'extra').length, 0),
    fields: Object.fromEntries(FIELDS.map((f) => [f, total((s) => s.fields[f])])) as Record<FieldName, Tally>,
    answersByType: Object.fromEntries(types.map((t) => [t, total((s) => s.answersByType[t])])) as Partial<Record<AnswerType, Tally>>,
  };
}

export const percent = (t: Tally) => (t.of ? `${Math.round((100 * t.right) / t.of)}%` : '–');
