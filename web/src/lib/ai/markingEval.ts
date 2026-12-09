// Scores for the AI marking evals (Help/AI/12-ai-marking.md, section 7; script: web/scripts/ai-eval-marking.ts).
// Pure code, so the sums are tested. Every score is a count with its denominator ("3 of 140 (2.1%)"), never a bare
// percentage, and it is also broken down by question type and photo quality so a good average can't hide a weak spot.
import type { Verdict } from './marking.ts';

// What the teacher says for one question: a verdict, "partly 1" (part marks), or "unreadable" (the AI should say ?).
export type TeacherVerdict = Verdict | 'unreadable';
export type EvalCase = {
  id: string; worksheet: string; files: string[]; photo?: string;
  max_mark?: number | null; teacher_mark?: number | null; teacher: Record<string, string>;
};
export type EvalLine = { label: string; type: string; teacher: TeacherVerdict; ai: Verdict };
export type EvalOutcome = {
  id: string; photo: string; lines: EvalLine[]; suggested: number | null; teacherMark: number | null;
  error?: string; inputTokens: number; outputTokens: number; seconds: number;
};
type Tally = { agree: number; total: number; falseCorrect: number; wrong: number };

const TEACHER = new Set(['correct', 'incorrect', 'partly', 'not_answered', 'unsure', 'unreadable']);

// "correct", "partly 1", "unreadable" -> the verdict (marks for part marks are only used for the teacher's mark).
export function parseTeacher(s: string): TeacherVerdict | null {
  const v = String(s ?? '').trim().toLowerCase().split(/\s+/)[0].replace('-', '_');
  return TEACHER.has(v) ? v as TeacherVerdict : null;
}

export const share = (n: number, d: number) => (d ? `${n} of ${d} (${((100 * n) / d).toFixed(1)}%)` : 'none to count');

const isWrong = (t: TeacherVerdict) => t === 'incorrect' || t === 'partly' || t === 'not_answered';
const agrees = (l: EvalLine) => l.ai === l.teacher || (l.teacher === 'unreadable' && l.ai === 'unsure');
const add = (t: Tally, l: EvalLine) => {
  t.total++;
  if (agrees(l)) t.agree++;
  if (isWrong(l.teacher)) {
    t.wrong++;
    if (l.ai === 'correct') t.falseCorrect++;
  }
};
const empty = (): Tally => ({ agree: 0, total: 0, falseCorrect: 0, wrong: 0 });

export function scoreRun(outcomes: EvalOutcome[]) {
  const all = empty();
  const byType: Record<string, Tally> = {};
  const byPhoto: Record<string, Tally> = {};
  let unreadable = 0, unreadableAsked = 0, unsureReadable = 0, readable = 0;
  let marked = 0, within1 = 0, noSuggestion = 0;
  const ran = outcomes.filter((o) => !o.error);
  for (const o of ran) {
    for (const l of o.lines) {
      add(all, l);
      add(byType[l.type] ??= empty(), l);
      add(byPhoto[o.photo] ??= empty(), l);
      if (l.teacher === 'unreadable') {
        unreadable++;
        if (l.ai === 'unsure') unreadableAsked++;
      } else {
        readable++;
        if (l.ai === 'unsure') unsureReadable++;
      }
    }
    if (o.teacherMark !== null) {
      if (o.suggested === null) noSuggestion++;
      else {
        marked++;
        if (Math.abs(o.suggested - o.teacherMark) <= 1) within1++;
      }
    }
  }
  return {
    cases: outcomes.length, failed: outcomes.length - ran.length,
    agreement: share(all.agree, all.total),
    falseCorrect: share(all.falseCorrect, all.wrong),
    unreadableAsked: share(unreadableAsked, unreadable),
    unsureOnReadable: share(unsureReadable, readable),
    markWithin1: share(within1, marked),
    noSuggestion,
    byType: Object.fromEntries(Object.entries(byType).map(([k, t]) => [k, { agreement: share(t.agree, t.total), falseCorrect: share(t.falseCorrect, t.wrong) }])),
    byPhoto: Object.fromEntries(Object.entries(byPhoto).map(([k, t]) => [k, { agreement: share(t.agree, t.total), falseCorrect: share(t.falseCorrect, t.wrong) }])),
    inputTokens: ran.reduce((n, o) => n + o.inputTokens, 0),
    outputTokens: ran.reduce((n, o) => n + o.outputTokens, 0),
    seconds: Math.round(ran.reduce((n, o) => n + o.seconds, 0) * 10) / 10,
    // The go-live targets (AI plan, Part 2): checked against the raw counts.
    targets: {
      agreement: all.total > 0 && all.agree / all.total >= 0.95,
      falseCorrect: all.wrong > 0 && all.falseCorrect / all.wrong <= 0.02,
      unreadable: unreadableAsked === unreadable,
      markWithin1: marked > 0 && within1 / marked >= 0.9,
    },
  };
}
