// Unit tests for fetchAll (reading lists longer than Supabase's 1,000-row limit, audit R3). Run: npm test
import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { fetchAll, PAGE_ROWS } from './fetchAll.ts';

// A pretend table of n rows that, like Supabase, returns at most PAGE_ROWS rows per request.
const table = (n: number) => {
  const calls: [number, number][] = [];
  const page = (from: number, to: number) => {
    calls.push([from, to]);
    const rows = Array.from({ length: Math.max(0, Math.min(n, to + 1) - from) }, (_, i) => from + i).slice(0, PAGE_ROWS);
    return Promise.resolve({ data: rows, error: null });
  };
  return { page, calls };
};

describe('fetchAll', () => {
  it('reads a short list in one request', async () => {
    const t = table(12);
    const r = await fetchAll(t.page);
    assert.equal(r.data.length, 12);
    assert.deepEqual(t.calls, [[0, 999]]);
  });
  it('reads every row of a list longer than 1,000, in order', async () => {
    const t = table(2500);
    const r = await fetchAll(t.page);
    assert.equal(r.data.length, 2500);
    assert.deepEqual(r.data.slice(998, 1002), [998, 999, 1000, 1001]);
    assert.equal(r.data.at(-1), 2499);
    assert.deepEqual(t.calls, [[0, 999], [1000, 1999], [2000, 2999]]);
    assert.equal(r.truncated, false);
  });
  it('asks once more when the list is exactly 1,000 rows', async () => {
    const t = table(1000);
    const r = await fetchAll(t.page);
    assert.equal(r.data.length, 1000);
    assert.equal(t.calls.length, 2);
  });
  it('stops at the ceiling and says so', async () => {
    const t = table(5000);
    const r = await fetchAll(t.page, 3000);
    assert.equal(r.data.length, 3000);
    assert.equal(r.truncated, true);
  });
  it('passes an error back with the rows read so far', async () => {
    let n = 0;
    const r = await fetchAll((from) => Promise.resolve(n++ === 0
      ? { data: Array.from({ length: PAGE_ROWS }, (_, i) => from + i), error: null }
      : { data: null, error: { message: 'boom' } }));
    assert.equal(r.data.length, PAGE_ROWS);
    assert.equal(r.error?.message, 'boom');
  });
});
