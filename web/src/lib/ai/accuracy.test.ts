// Unit tests for the AI accuracy report (accuracy.ts). Run: cd web && npm test
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { addUp, aiQuestionsFromRaw, compareSheet, percent } from './accuracy.ts';
import type { DraftQuestion } from './worksheetQuestions.ts';

const q = (over: Partial<DraftQuestion> = {}): DraftQuestion => ({
  label: '1', text: 'What is the value of the digit 4 in 472,586?', answer_type: 'number', answer: { value: '400,000' },
  accepted_forms: ['400000'], marks: 1, marking_notes: null, skill: 'value of a digit', extra_skills: [], difficulty: 1, ...over,
});

test('a question the teacher kept as it was', () => {
  const r = compareSheet([q()], [q()]);
  assert.equal(r.questions[0].status, 'kept');
  assert.deepEqual(r.fields.answer, { right: 1, of: 1 });
  assert.deepEqual(r.answersByType.number, { right: 1, of: 1 });
});

test('the same answer written differently still counts as right', () => {
  assert.equal(compareSheet([q()], [q({ answer: { value: '400000' } })]).questions[0].status, 'kept');
  assert.equal(compareSheet([q({ accepted_forms: ['four hundred thousand'] })], [q({ answer: { value: 'Four hundred thousand' } })]).fields.answer.right, 1);
  assert.equal(compareSheet([q({ answer: { value: 'd) 2000' } })], [q({ answer: { value: 'D)2,000' } })]).fields.answer.right, 1);
});

test('a changed answer is reported with both versions', () => {
  const r = compareSheet([q({ label: '8b', answer: { value: '42,059' }, accepted_forms: [] })], [q({ label: '8b', answer: { value: '42,095' } })]);
  assert.deepEqual(r.questions[0], { label: '8b', type: 'number', status: 'changed', changed: ['answer'], ai: '42,059', approved: '42,095' });
  assert.equal(percent(r.fields.answer), '0%');
});

test('skills, marks, difficulty and text are checked one by one', () => {
  const r = compareSheet([q()], [q({ skill: 'partitioning numbers', extra_skills: ['value of a digit'], marks: 2, difficulty: 2, text: 'What is the value of the 4 in 472,586?' })]);
  assert.deepEqual(r.questions[0].changed, ['marks', 'skill', 'extra_skills', 'difficulty', 'text']);
  // punctuation and capitals alone are not a text change
  assert.deepEqual(compareSheet([q()], [q({ text: 'what is the value of the digit 4 in 472586' })]).questions[0].changed, ['text']);
  assert.deepEqual(compareSheet([q()], [q({ text: 'What is the value of the digit 4 in 472,586 ?' })]).questions[0].changed, []);
});

test('missing and extra questions, matched by label', () => {
  const r = compareSheet([q({ label: '1' }), q({ label: '9' })], [q({ label: '1' }), q({ label: '2A' })]);
  assert.deepEqual(r.questions.map((x) => [x.label, x.status]), [['1', 'kept'], ['2A', 'missing'], ['9', 'extra']]);
  assert.equal(r.matched, 1);
});

test('working questions have no answer to compare', () => {
  const w = q({ answer_type: 'working', answer: {}, marking_notes: 'Explain' });
  assert.deepEqual(compareSheet([w], [w]).fields.answer, { right: 0, of: 0 });
});

test('the saved AI reading is read back, and sheets add up', () => {
  const raw = { readable: true, problem: '', questions: [{ label: '1', text: 'Q', answer_type: 'number', answer: '5', units: '', choices: [], accepted_forms: [], marks: 1, marks_printed: false, marking_notes: '', skill: 'made up', extra_skills: [], difficulty: 1 }] };
  const ai = aiQuestionsFromRaw(raw);
  assert.equal(ai[0].skill, 'made up'); // not filtered: a made-up skill counts as one the teacher changed
  assert.deepEqual(aiQuestionsFromRaw(null), []);
  const a = compareSheet(ai, [{ ...ai[0], skill: 'counting' }]);
  const total = addUp([a, compareSheet([q()], [q()])]);
  assert.deepEqual(total.fields.skill, { right: 1, of: 2 });
  assert.deepEqual(total.fields.answer, { right: 2, of: 2 });
  assert.equal(total.approved, 2);
});
