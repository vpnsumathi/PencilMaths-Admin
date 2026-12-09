// Unit tests for question reports (questionReports.ts). Run: cd web && npm test
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { byQuestion, isReason, myReportsForPack, questionPlace, reportSummary, reporterText, type MyReport, type QuestionReport } from './questionReports.ts';

const report = (over: Partial<QuestionReport>): QuestionReport => ({
  id: 'r1', question_id: 'q1', question_version_id: 'v1', reason: 'wrong_answer', note: null, reporter: 'staff', status: 'open',
  created_at: '2026-12-09T10:00:00Z', resolved_at: null, resolve_note: null, pack_id: null, pack_position: null, pack_student_id: null,
  kind: 'worksheet', lesson_homework_id: 'h1', homework_code: 'TY5-A001', lesson_code: 'TY5-L1', lesson_name: 'Place value',
  subject_id: 'maths', year_group: 5, question_text: 'What is the 4 worth?', question_version_no: 1, label: '3', ...over,
});

test('only the four reasons are accepted', () => {
  assert.equal(isReason('wrong_answer'), true);
  assert.equal(isReason('needs_picture'), true);
  assert.equal(isReason('too hard'), false);
  assert.equal(isReason(''), false);
});

test('reports are grouped by question, keeping their order', () => {
  const g = byQuestion([report({ id: 'a' }), report({ id: 'b', question_id: 'q2' }), report({ id: 'c' })]);
  assert.deepEqual([...g.keys()], ['q1', 'q2']);
  assert.deepEqual(g.get('q1')?.map((r) => r.id), ['a', 'c']);
});

test('the summary names each open reason once, or says kept out', () => {
  assert.deepEqual(reportSummary([report({}), report({ id: 'b', reason: 'unclear' }), report({ id: 'c' })]),
    { text: 'Reported: wrong answer, unclear or has a mistake', keptOut: false });
  assert.deepEqual(reportSummary([report({ status: 'kept_out' })]), { text: 'Kept out of revision packs', keptOut: true });
  assert.equal(reportSummary([]), null);
});

test('a question is named as staff say it', () => {
  assert.equal(questionPlace(report({})), 'TY5-A001 Q3');
  assert.equal(questionPlace(report({ kind: 'extra', label: '2' })), 'TY5-A001 Extra 2');
  assert.equal(reporterText(report({ reporter: 'student', pack_position: 4 })), 'a student (pack question 4)');
  assert.equal(reporterText(report({ reporter: 'teacher' })), 'a teacher');
});

test('a student sees their newest report on each question of one pack, in question order', () => {
  const mine: MyReport[] = [
    { pack_id: 'p1', position: 5, reason: 'unclear', status: 'open', created_at: '2026-12-09T12:00:00Z' },
    { pack_id: 'p1', position: 2, reason: 'wrong_answer', status: 'fixed', created_at: '2026-12-09T11:00:00Z' },
    { pack_id: 'p2', position: 1, reason: 'unclear', status: 'open', created_at: '2026-12-09T10:30:00Z' },
    { pack_id: 'p1', position: 2, reason: 'unclear', status: 'dismissed', created_at: '2026-12-08T09:00:00Z' },
  ];
  assert.deepEqual(myReportsForPack(mine, 'p1').map((r) => `${r.position}:${r.status}`), ['2:fixed', '5:open']);
  assert.deepEqual(myReportsForPack(mine, 'p3'), []);
});
