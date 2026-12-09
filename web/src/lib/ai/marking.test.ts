// Unit tests for AI first-pass marking (marking.ts). Run: cd web && npm test
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { answerText, checkMarking, markingPrompt, marksFor, normLabel, suggestedMark, type KeyQuestion } from './marking.ts';

const q = (position: number, label: string, value: string, marks = 1, more: Partial<KeyQuestion> = {}): KeyQuestion => ({
  position, label, question_version_id: `qv-${label}`, text: `Question ${label}`, answer_type: 'number',
  answer: { value }, accepted_forms: [], marks, marking_notes: null, skill: `skill ${label}`, ...more,
});
const key = [q(1, '1', '400,000', 1, { accepted_forms: ['400000'] }), q(2, '2a', '3,500', 2), q(3, '2b', '0.3')];
const info = { code: 'TY5-A001', subject: 'Maths', year: 'Year 5', files: 1 };

test('the prompt has the key, the rules and no personal details', () => {
  const p = markingPrompt(info, [...key, q(4, '3', '', 2, { answer_type: 'working', marking_notes: 'Must show the column method.' })]);
  assert.match(p, /worksheet TY5-A001 \(Maths, Year 5\)/);
  assert.match(p, /Q 1\n {2}question: Question 1\n {2}answer: 400,000\n {2}also accept: 400000\n {2}marks: 1/);
  assert.match(p, /Q 3\n.*\n {2}answer: \(see marking notes\)\n {2}marks: 2\n {2}marking notes: Must show the column method\./);
  assert.match(p, /Never guess: if in doubt, use unsure/);
  assert.match(p, /Never give the correct answer/);
  assert.match(p, /The attached file is/);
  assert.match(markingPrompt({ ...info, files: 2 }, key), /The attached 2 files are/);
});

test('answers are written as a teacher would', () => {
  assert.equal(answerText({ answer_type: 'number', answer: { value: '12', units: 'cm', tolerance: 0.5 } }), '12 cm (± 0.5)');
  assert.equal(answerText({ answer_type: 'multiple_choice', answer: { value: 'B', choices: ['A', 'B'] } }), 'B');
  assert.equal(answerText({ answer_type: 'working', answer: {} }), '(see marking notes)');
});

test('labels match however the AI writes them', () => {
  assert.equal(normLabel(' Q2a. '), '2a');
  assert.equal(normLabel('2(a)'), '2a');
  assert.equal(normLabel('Question 7'), '7');
  assert.equal(normLabel(3), '3');
});

test('a good answer becomes one checked line per question, in key order', () => {
  const m = checkMarking({ readable: true, problem: '', questions: [
    { label: '2b', wrote: '0.3', verdict: 'correct', marks: 1, comment: 'Great!', page: 1 },
    { label: 'Q1', wrote: '40,000', verdict: 'incorrect', marks: 1, comment: ' Check   which column the 4 is in. ', page: 1 },
    { label: '2a', wrote: '3,400', verdict: 'partly', marks: 1, comment: 'Look at the tens digit.', page: 2 },
  ] }, key);
  assert.deepEqual(m.lines.map((l) => [l.label, l.verdict, l.marks, l.max_marks, l.comment, l.wrote, l.page, l.skill]), [
    ['1', 'incorrect', 0, 1, 'Check which column the 4 is in.', '40,000', 1, 'skill 1'],
    ['2a', 'partly', 1, 2, 'Look at the tens digit.', '3,400', 2, 'skill 2a'],
    ['2b', 'correct', 1, 1, '', '0.3', 1, 'skill 2b'],
  ]);
  assert.deepEqual([m.total, m.out_of, m.unsure, m.notes], [2, 4, 0, []]);
  assert.equal(m.lines[0].question_version_id, 'qv-1');
});

test('anything missing or impossible becomes ? for the teacher, never a guessed mark', () => {
  const m = checkMarking({ questions: [
    { label: '1', verdict: 'maybe', marks: 1 },               // unknown verdict
    { label: '2a', verdict: 'partly', marks: 2 },             // "partly" with full marks
    { label: '9', verdict: 'correct', marks: 1 },             // not in the key
  ] }, key);
  assert.deepEqual(m.lines.map((l) => [l.label, l.verdict, l.marks]), [['1', 'unsure', null], ['2a', 'unsure', null], ['2b', 'unsure', null]]);
  assert.equal(m.unsure, 3);
  assert.equal(m.total, 0);
  assert.deepEqual(m.notes, [
    'The AI did not judge 1 question: marked ? for you to decide.',
    '1 part-mark answer was not possible and became ?.',
    'The AI answered 1 question that is not in the answer key (left out).',
  ]);
});

test('marks follow the verdict and stay within the question', () => {
  const m = checkMarking({ questions: [
    { label: '1', verdict: 'correct', marks: 0 },
    { label: '2a', verdict: 'not_answered', marks: 2, comment: 'Try it!' },
    { label: '2b', verdict: 'incorrect', marks: 1 },
  ] }, key);
  assert.deepEqual(m.lines.map((l) => [l.marks, l.comment]), [[1, ''], [0, ''], [0, '']]);
});

test('a comment that gives the answer away is removed', () => {
  const m = checkMarking({ questions: [
    { label: '1', verdict: 'incorrect', marks: 0, comment: 'It should be 400000.' },
    { label: '2a', verdict: 'incorrect', marks: 0, comment: 'Round up: the answer is 3,500.' },
    { label: '2b', verdict: 'incorrect', marks: 0, comment: 'Count the tenths.' },
  ] }, key);
  assert.deepEqual(m.lines.map((l) => l.comment), ['', '', 'Count the tenths.']);
  assert.deepEqual(m.notes, ['2 comments gave the answer away and were removed.']);
});

test('an unreadable hand-in is reported', () => {
  const m = checkMarking({ readable: false, problem: 'These pages are a different worksheet.', questions: [] }, key);
  assert.equal(m.readable, false);
  assert.equal(m.problem, 'These pages are a different worksheet.');
  assert.equal(m.unsure, 3);
  assert.equal(checkMarking(null, key).lines.length, 3, 'even a broken answer gives one line per question');
});

test('the suggested mark is scaled to the homework and waits for every ? to be decided', () => {
  const lines = [{ verdict: 'correct', marks: 1, max_marks: 1 }, { verdict: 'partly', marks: 1, max_marks: 2 }, { verdict: 'incorrect', marks: 0, max_marks: 1 }] as const;
  assert.equal(suggestedMark([...lines], 4), 2);
  assert.equal(suggestedMark([...lines], null), 2);
  assert.equal(suggestedMark([...lines], 10), 5, '2 of 4 on a homework out of 10');
  assert.equal(suggestedMark([...lines], 3), 1.5, 'to the nearest half mark');
  assert.equal(suggestedMark([...lines, { verdict: 'unsure', marks: null, max_marks: 1 }], 10), null);
});

test('picking a verdict sets its marks', () => {
  assert.equal(marksFor('correct', 2, null), 2);
  assert.equal(marksFor('incorrect', 2, 1), 0);
  assert.equal(marksFor('unsure', 2, 1), null);
  assert.equal(marksFor('partly', 2, 1.5), 1.5);
  assert.equal(marksFor('partly', 4, 0), 2);
  assert.equal(marksFor('partly', 1, null), 0.5);
});
