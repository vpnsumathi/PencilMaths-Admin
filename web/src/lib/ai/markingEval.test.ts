// Unit tests for the AI marking eval scores (markingEval.ts). Run: cd web && npm test
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { parseTeacher, scoreRun, share, type EvalOutcome } from './markingEval.ts';

test('teacher verdicts are read leniently', () => {
  assert.equal(parseTeacher('correct'), 'correct');
  assert.equal(parseTeacher(' Partly 1 '), 'partly');
  assert.equal(parseTeacher('not-answered'), 'not_answered');
  assert.equal(parseTeacher('Unreadable'), 'unreadable');
  assert.equal(parseTeacher('great'), null);
});

test('scores are counts with denominators', () => {
  assert.equal(share(3, 140), '3 of 140 (2.1%)');
  assert.equal(share(0, 0), 'none to count');
});

const outcome = (id: string, photo: string, lines: [string, string, string, string][], suggested: number | null, teacherMark: number | null): EvalOutcome => ({
  id, photo, suggested, teacherMark, inputTokens: 1000, outputTokens: 200, seconds: 10,
  lines: lines.map(([label, type, teacher, ai]) => ({ label, type, teacher: teacher as never, ai: ai as never })),
});

test('a run is scored overall, by question type and by photo', () => {
  const s = scoreRun([
    outcome('a', 'clear', [['1', 'number', 'correct', 'correct'], ['2', 'number', 'incorrect', 'correct'], ['3', 'fraction', 'unreadable', 'unsure']], 7, 7.5),
    outcome('b', 'tilted', [['1', 'number', 'partly', 'partly'], ['2', 'number', 'not_answered', 'not_answered'], ['3', 'fraction', 'correct', 'unsure']], null, 5),
    { ...outcome('c', 'clear', [], null, null), error: 'The AI is busy.' },
  ]);
  assert.equal(s.cases, 3);
  assert.equal(s.failed, 1);
  assert.equal(s.agreement, '4 of 6 (66.7%)');
  assert.equal(s.falseCorrect, '1 of 3 (33.3%)', 'only over the answers the teacher marked wrong');
  assert.equal(s.unreadableAsked, '1 of 1 (100.0%)');
  assert.equal(s.unsureOnReadable, '1 of 5 (20.0%)');
  assert.equal(s.markWithin1, '1 of 1 (100.0%)');
  assert.equal(s.noSuggestion, 1);
  assert.deepEqual(s.byType.number, { agreement: '3 of 4 (75.0%)', falseCorrect: '1 of 3 (33.3%)' });
  assert.deepEqual(s.byPhoto.tilted, { agreement: '2 of 3 (66.7%)', falseCorrect: '0 of 2 (0.0%)' });
  assert.deepEqual([s.inputTokens, s.outputTokens, s.seconds], [2000, 400, 20], 'failed cases are left out of the totals');
  assert.deepEqual(s.targets, { agreement: false, falseCorrect: false, unreadable: true, markWithin1: true });
});
