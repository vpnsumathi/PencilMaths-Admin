// Unit tests for turning the AI's reading into draft questions (worksheetQuestions.ts). Run: cd web && npm test
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { checkDraft, normalizeAiQuestions, type AiQuestion, type AiReading, type DraftQuestion } from './worksheetQuestions.ts';

const q = (over: Partial<AiQuestion> = {}): AiQuestion => ({
  label: '1', text: 'What is the value of the digit 4 in 472,586?', answer_type: 'number', answer: '400,000', units: '',
  choices: [], accepted_forms: ['400000'], marks: 1, marks_printed: false, marking_notes: '', skill: 'value of a digit',
  extra_skills: [], difficulty: 1, ...over,
});
const read = (...questions: AiQuestion[]): AiReading => ({ readable: true, problem: '', questions });
const list = ['value of a digit', 'partitioning numbers', 'multiplying by 10'];

test('a plain question comes through as it is', () => {
  const { questions, notes } = normalizeAiQuestions(read(q()), list);
  assert.deepEqual(notes, []);
  assert.deepEqual(questions[0], {
    label: '1', text: 'What is the value of the digit 4 in 472,586?', answer_type: 'number', answer: { value: '400,000' },
    accepted_forms: ['400000'], marks: 1, marking_notes: null, skill: 'value of a digit', extra_skills: [], difficulty: 1,
  });
});

test('marks stay 1 unless printed, and printed marks are kept within 1 to 50', () => {
  const { questions } = normalizeAiQuestions(read(q({ marks: 3 }), q({ label: '2', marks: 3, marks_printed: true }), q({ label: '3', marks: 99, marks_printed: true })), list);
  assert.deepEqual(questions.map((x) => x.marks), [1, 3, 50]);
});

test('true/false questions keep their choices', () => {
  const { questions } = normalizeAiQuestions(read(q({ answer_type: 'multiple_choice', answer: 'True', choices: ['True', 'False'], accepted_forms: [] })), list);
  assert.deepEqual(questions[0].answer, { value: 'True', choices: ['True', 'False'] });
});

test('extra skills: tidied, only from the list, never the main skill, at most 3', () => {
  const { questions, notes } = normalizeAiQuestions(read(
    q({ extra_skills: ['Partitioning  Numbers', 'value of a digit', 'partitioning numbers', 'made up skill'] }),
  ), list);
  assert.deepEqual(questions[0].extra_skills, ['partitioning numbers']);
  assert.match(notes[0], /made up skill/);

  const many = normalizeAiQuestions(read(q({ skill: 'a', extra_skills: ['b', 'c', 'd', 'e'] })), []).questions[0];
  assert.deepEqual(many.extra_skills, ['b', 'c', 'd']);
});

test('no main skill means no extra skills', () => {
  const { questions, notes } = normalizeAiQuestions(read(q({ skill: 'not listed', extra_skills: ['partitioning numbers'] })), list);
  assert.equal(questions[0].skill, null);
  assert.deepEqual(questions[0].extra_skills, []);
  assert.match(notes[0], /not on the skill list/);
});

test('a missing answer becomes a working question with a note', () => {
  const { questions, notes } = normalizeAiQuestions(read(q({ answer: '' })), list);
  assert.equal(questions[0].answer_type, 'working');
  assert.ok(questions[0].marking_notes);
  assert.match(notes[0], /no answer came back/);
});

test('repeated labels are numbered again, empty texts are skipped', () => {
  const { questions } = normalizeAiQuestions(read(q(), q(), q({ label: '2', text: '  ' })), list);
  assert.deepEqual(questions.map((x) => x.label), ['1', '1 (2)']);
});

test('checkDraft refuses extra skills without a main skill, or more than 3', () => {
  const good: DraftQuestion = normalizeAiQuestions(read(q()), list).questions[0];
  assert.equal(checkDraft([good]), null);
  assert.match(checkDraft([{ ...good, skill: null, extra_skills: ['partitioning numbers'] }]) ?? '', /main skill/);
  assert.match(checkDraft([{ ...good, extra_skills: ['a', 'b', 'c', 'd'] }]) ?? '', /at most 3/);
});

test('mergeBuiltQuestions drops repeats, numbers new questions after the draft and keeps the limit', async () => {
  const { mergeBuiltQuestions, MAX_EXTRA_QUESTIONS } = await import('./worksheetQuestions.ts');
  const q = (label: string, text: string): DraftQuestion => ({ label, text, answer_type: 'number', answer: { value: '1' },
    accepted_forms: [], marks: 1, marking_notes: null, skill: null, extra_skills: [], difficulty: 1 });
  const r = mergeBuiltQuestions([q('1', 'Round 35 to the nearest 10.'), q('2', 'Round 64 to the nearest 10.')],
    [q('1', 'round 35 to the nearest ten?'), q('2', 'Round 35  to the NEAREST 10'), q('3', 'What is 4 x 5?'), q('4', 'what is 4 x 5'),
     q('5', 'Partition 3,405.'), q('6', '')],
    ['Partition 3,405'] );
  assert.deepEqual(r.questions.map((x) => `${x.label}:${x.text}`),
    ['1:Round 35 to the nearest 10.', '2:Round 64 to the nearest 10.', '3:round 35 to the nearest ten?', '4:What is 4 x 5?']);
  assert.equal(r.added, 2);
  assert.equal(r.repeats, 4);
  const full = Array.from({ length: MAX_EXTRA_QUESTIONS - 1 }, (_, i) => q(String(i + 1), `Question ${i + 1}`));
  const capped = mergeBuiltQuestions(full, [q('1', 'New A'), q('2', 'New B')], []);
  assert.equal(capped.added, 1);
  assert.equal(capped.overLimit, 1);
  assert.equal(capped.questions.at(-1)?.label, String(MAX_EXTRA_QUESTIONS));
});

