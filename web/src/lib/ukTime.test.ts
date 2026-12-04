// The UK time helpers (lib/ukTime.ts) and the class window, which must match the database's class_window()
// (Automation Testing/database/65-class-link-attendance.test.sql checks the same 15, 60, 10).
import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { CLASS_WINDOW } from './classLink.ts';
import { ukClock, ukDate, ukMoment, ukNow, ukTime24 } from './ukTime.ts';

describe('UK time', () => {
  it('reads winter (GMT) and summer (BST) moments as UK time', () => {
    assert.equal(ukTime24('2026-01-15T16:30:00Z'), '16:30');
    assert.equal(ukTime24('2026-07-15T15:30:00Z'), '16:30');
    assert.equal(ukClock('2026-07-15T15:30:00Z'), '4:30 PM');
    assert.equal(ukClock(null), '');
  });
  it('gives the UK date, which can differ from the UTC date in summer', () => {
    assert.equal(ukDate('2026-07-15T23:30:00Z'), '2026-07-16');
    assert.equal(ukDate('2026-01-15T23:30:00Z'), '2026-01-15');
    assert.match(ukDate(), /^\d{4}-\d{2}-\d{2}$/);
  });
  it('turns a UK date and time back into the same moment', () => {
    assert.equal(ukMoment('2026-07-15', '16:30').toISOString(), '2026-07-15T15:30:00.000Z');
    assert.equal(ukMoment('2026-01-15', '16:30').toISOString(), '2026-01-15T16:30:00.000Z');
    assert.deepEqual(ukNow(new Date('2026-11-16T16:02:00Z')), { date: '2026-11-16', weekday: 1, minute: 16 * 60 + 2 });
  });
});

describe('class window', () => {
  it('matches the database (15 minutes before, 60 after, late after 10)', () => {
    assert.deepEqual(CLASS_WINDOW, { before_minutes: 15, after_minutes: 60, late_minutes: 10 });
  });
});
