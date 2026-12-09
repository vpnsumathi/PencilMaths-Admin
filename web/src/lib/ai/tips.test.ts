// Unit tests for revision pack tips (tips.ts). Run: cd web && npm test
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { cleanTips, givesAnswerAway, tipsPrompt, type TipArea } from './tips.ts';

const areas: TipArea[] = [
  { area_no: 1, name: 'Place value', questions: ['What is the 4 worth in 472,586?'], answers: ['400000', '400,000'] },
  { area_no: 2, name: 'Decimals', questions: ['Write 3 tenths as a decimal.'], answers: ['0.3', '5'] },
];

test('the prompt has the areas and questions but no answers', () => {
  const p = tipsPrompt('Maths', 'Year 5', areas);
  assert.match(p, /Area 1: Place value/);
  assert.match(p, /What is the 4 worth in 472,586\?/);
  assert.doesNotMatch(p, /400000|400,000|0\.3/);
});

test('a tip that gives an answer away is spotted', () => {
  assert.equal(givesAnswerAway('The 4 is worth 400,000 here.', ['400000']), true);
  assert.equal(givesAnswerAway('It comes to 400000.', ['400,000']), true);
  assert.equal(givesAnswerAway('Three tenths is 0.3 as a decimal.', ['0.3']), true);
  assert.equal(givesAnswerAway('Say the column of each digit, from ones to hundred thousands.', ['400000']), false);
  assert.equal(givesAnswerAway('0.35 is not the same as 3.5.', ['0.3']), false, 'only whole numbers count');
  assert.equal(givesAnswerAway('Count 5 places.', ['5']), false, 'single characters are too common to check');
});

test('cleanTips keeps one tidy tip per area and drops the rest', () => {
  const { tips, dropped } = cleanTips({ tips: [
    { area_no: 1, tip: '  **Say** each digit\'s   column out loud. ' },
    { area_no: 2, tip: 'Three tenths is 0.3.' },
    { area_no: 9, tip: 'Not an area in the pack.' },
  ] }, areas);
  assert.deepEqual(tips, [{ area_no: 1, tip: 'Say each digit\'s column out loud.' }]);
  assert.deepEqual(dropped, [2]);
});

test('cleanTips refuses tips that are too long, empty or missing', () => {
  assert.deepEqual(cleanTips({ tips: [{ area_no: 1, tip: 'a'.repeat(301) }, { area_no: 2, tip: ' ' }] }, areas).dropped, [1, 2]);
  assert.deepEqual(cleanTips(null, areas), { tips: [], dropped: [1, 2] });
});
