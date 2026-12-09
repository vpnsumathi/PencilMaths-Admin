// Unit tests for the Build with AI prompt (readWorksheet.ts). Run: cd web && npm test
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { buildingPrompt, MAX_BUILD } from './readWorksheet.ts';

test('buildingPrompt asks for the number of new questions, lists the examples and only the skill list', () => {
  const p = buildingPrompt({ code: 'Y5-A038', lessonName: 'Rounding', subject: 'Maths', year: 'Year 5', skills: ['rounding', 'value of a digit'] },
    [{ text: 'Round 35 to\nthe nearest 10.', answer_type: 'number', answer: '40', marks: 1, skill: 'rounding', difficulty: 1 }], 7);
  assert.match(p, /Write 7 NEW practice questions/);
  assert.match(p, /1\. Round 35 to the nearest 10\. \[number, answer 40; 1 mark; skill rounding; difficulty 1\]/);
  assert.match(p, /- rounding\n {2}- value of a digit/);
  assert.match(p, /Text only/);
  assert.ok(MAX_BUILD >= 10 && MAX_BUILD <= 20);
});

test('buildingPrompt without a skill list asks for the examples\' skill names', () => {
  const p = buildingPrompt({ code: 'Y5-A001', lessonName: '', subject: 'Maths', year: 'Year 5', skills: [] }, [], 5);
  assert.match(p, /There is no skill list yet/);
});
