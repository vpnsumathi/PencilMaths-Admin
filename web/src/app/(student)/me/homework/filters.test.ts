// Unit tests for the My homework Module and Lesson filters (filters.ts). Run: cd web && npm test
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { homeworkHref, makeFilter, OTHER, type HomeworkLesson } from './filters.ts';

const l = (sheet_id: string, lesson_code: string, lesson: string, module: string, position: number, subject = 'Maths', term = 1): HomeworkLesson =>
  ({ sheet_id, subject, module, lesson_code, lesson, term, position });
const lessons = [
  l('s3', 'Y5-L3', 'Fractions', 'Fractions', 3),
  l('s1', 'Y5-L1', 'Place value', 'Number', 1),
  l('s2', 'Y5-L1', 'Place value', 'Number', 1),
  l('s4', 'Y5-L2', 'Rounding', 'Number', 2),
];
const sheets = ['s1', 's2', 's3', 's4', 'plain'];

test('offers modules and lessons in Lesson library order, and Other homework when there is some', () => {
  const { options, picked } = makeFilter(sheets, lessons, {});
  assert.deepEqual(options.modules.map((m) => m.value), ['Number', 'Fractions']);
  assert.deepEqual(options.lessons.map((c) => [c.value, c.label, c.module]),
    [['Y5-L1', 'Place value', 'Number'], ['Y5-L2', 'Rounding', 'Number'], ['Y5-L3', 'Fractions', 'Fractions']]);
  assert.equal(options.other, true);
  assert.deepEqual(picked, { module: null, lesson: null });
  assert.equal(makeFilter(['s1'], lessons, {}).options.other, false);
});

test('only offers what is on the page', () => {
  const { options } = makeFilter(['s3'], lessons, {});
  assert.deepEqual(options.modules.map((m) => m.value), ['Fractions']);
  assert.deepEqual(options.lessons.map((c) => c.value), ['Y5-L3']);
});

test('a module keeps its lessons; a lesson keeps its homework; Other keeps the rest', () => {
  const byModule = makeFilter(sheets, lessons, { module: 'Number' });
  assert.deepEqual(sheets.filter(byModule.keep), ['s1', 's2', 's4']);
  const byLesson = makeFilter(sheets, lessons, { lesson: 'Y5-L1' });
  assert.deepEqual(byLesson.picked, { module: 'Number', lesson: 'Y5-L1' }, 'the lesson\'s module is picked with it');
  assert.deepEqual(sheets.filter(byLesson.keep), ['s1', 's2']);
  const other = makeFilter(sheets, lessons, { module: OTHER });
  assert.deepEqual(sheets.filter(other.keep), ['plain']);
});

test('ignores choices that are not on offer, or a lesson from another module', () => {
  assert.deepEqual(makeFilter(sheets, lessons, { module: 'Algebra', lesson: 'X-1' }).picked, { module: null, lesson: null });
  assert.deepEqual(makeFilter(sheets, lessons, { module: 'Fractions', lesson: 'Y5-L1' }).picked, { module: 'Fractions', lesson: null });
  assert.deepEqual(makeFilter(['s1'], lessons, { module: OTHER }).picked, { module: null, lesson: null });
  assert.equal(makeFilter(sheets, lessons, { module: 'Algebra' }).keep('plain'), true, 'nothing picked: everything is kept');
});

test('more than one subject: the subject is part of the module; same-named lessons show their codes', () => {
  const two = [...lessons, l('e1', 'E5-L1', 'Place value', 'Number', 1, 'English')];
  const { options, keep } = makeFilter([...sheets, 'e1'], two, { module: 'English · Number' });
  assert.deepEqual(options.modules.map((m) => m.value), ['English · Number', 'Maths · Number', 'Maths · Fractions']);
  assert.deepEqual(options.lessons.filter((c) => c.value.endsWith('L1')).map((c) => c.label), ['Place value (E5-L1)', 'Place value (Y5-L1)']);
  assert.deepEqual([...sheets, 'e1'].filter(keep), ['e1']);
});

test('homeworkHref leaves out the defaults', () => {
  assert.equal(homeworkHref('todo', { module: null, lesson: null }), '/me/homework');
  assert.equal(homeworkHref('marked', { module: 'Number', lesson: 'Y5-L1' }), '/me/homework?tab=marked&module=Number&lesson=Y5-L1');
  assert.equal(homeworkHref('todo', { module: 'Maths · Number', lesson: null }), '/me/homework?module=Maths+%C2%B7+Number');
});
