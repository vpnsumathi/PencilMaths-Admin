import { test } from 'node:test';
import assert from 'node:assert/strict';
import { PDFDocument } from 'pdf-lib';
import { answerText, buildRevisionPackPdf, choicesToPrint, pdfSafe, wrapLines, type PackQuestion } from './pdf.ts';

const q = (over: Partial<PackQuestion> = {}): PackQuestion => ({
  text: 'Round 4,682 to the nearest 100.', answer_type: 'number', answer: { value: '4700' }, accepted_forms: [],
  marks: 1, marking_notes: null, source: 'TY5-A001 Q1', ...over,
});

test('pdfSafe writes out maths signs the PDF font lacks and keeps the ones it has', () => {
  const printable = new Set([...'ab 12-<=x÷×½?'].map((c) => c.codePointAt(0)!));
  assert.equal(pdfSafe('1 − 2 ≤ a × b ÷ ½', printable), '1 - 2 <= a × b ÷ ½');
  assert.equal(pdfSafe('a★b', printable), 'a?b');
  assert.equal(pdfSafe('a\nb', printable), 'a\nb');
});

test('wrapLines fits words to the width and keeps line breaks', () => {
  const measure = (s: string) => s.length;
  assert.deepEqual(wrapLines('one two three four', 9, measure), ['one two', 'three', 'four']);
  assert.deepEqual(wrapLines('a\nb c', 9, measure), ['a', 'b c']);
  assert.deepEqual(wrapLines('abcdefghij', 4, measure), ['abcd', 'efgh', 'ij']);
});

test('answerText shows units, other accepted forms and the mark scheme for working', () => {
  assert.equal(answerText(q({ answer: { value: '12', units: 'cm' } })), '12 cm');
  assert.equal(answerText(q({ answer: { value: '1/2' }, accepted_forms: ['0.5', '1/2'] })), '1/2 (also accept: 0.5)');
  assert.equal(answerText(q({ answer_type: 'working', answer: {}, marking_notes: 'Compares tenths.' })), 'Mark scheme: Compares tenths.');
});

test('choicesToPrint prints multiple-choice options only when the question does not already show them', () => {
  assert.deepEqual(choicesToPrint(q({ answer_type: 'multiple_choice', text: 'Which is equal to 3/4?', answer: { value: '6/8', choices: ['6/8', '4/6'] } })), ['6/8', '4/6']);
  assert.deepEqual(choicesToPrint(q({ answer_type: 'multiple_choice', text: 'Circle: 6/8 4/6', answer: { value: '6/8', choices: ['6/8', '4/6'] } })), []);
});

test('buildRevisionPackPdf makes a PDF with question pages and an answer page', async () => {
  const many = Array.from({ length: 30 }, (_, i) => q({ text: `Question ${i + 1}: work out ${i} × 7 − 3 ≤ ?`, source: `TY5-A00${i % 3} Q${i}` }));
  const bytes = await buildRevisionPackPdf({
    title: 'Revision pack', forName: 'Sam', subtitle: 'Maths Year 5 · 8 Dec 2026',
    areas: [{ name: 'Place value', questions: many }, { name: 'Rounding', questions: [q({ answer_type: 'working', answer: {}, marking_notes: 'Shows steps.' })] }],
  });
  const doc = await PDFDocument.load(bytes);
  assert.ok(doc.getPageCount() >= 3, `expected at least 3 pages, got ${doc.getPageCount()}`);
  assert.equal(doc.getTitle(), 'Revision pack');
});

test('buildRevisionPackPdf can make only the questions, or only the answers', async () => {
  const info = { title: 'Pack', forName: 'Sam', subtitle: 'Maths', areas: [{ name: 'Place value', questions: [q({ source: '' })] }] };
  const both = await PDFDocument.load(await buildRevisionPackPdf(info));
  const questions = await PDFDocument.load(await buildRevisionPackPdf({ ...info, parts: { questions: true, answers: false } }));
  const answers = await PDFDocument.load(await buildRevisionPackPdf({ ...info, parts: { questions: false, answers: true } }));
  assert.equal(both.getPageCount(), 2);
  assert.equal(questions.getPageCount(), 1);
  assert.equal(answers.getPageCount(), 1);
});

test('buildRevisionPackPdf prints an area tip, even a long one with signs the font lacks', async () => {
  const tip = 'Line up the digits by place value first − and check each column ≤ 9 before you carry. '.repeat(3);
  const doc = await PDFDocument.load(await buildRevisionPackPdf({
    title: 'Pack', forName: 'Sam', subtitle: 'Maths', areas: [{ name: 'Adding', tip, questions: [q()] }, { name: 'Rounding', tip: null, questions: [q()] }],
  }));
  assert.equal(doc.getPageCount(), 2);
});
