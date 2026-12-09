// The search test (AI plan stage 1 step 3b; Help/AI/06-accuracy-and-search.md): runs every search in a test file
// against the question bank on Supabase and says how many found a right question in the top 5.
// The plan's target is 18 of 20 with plain keyword search. Only if keyword search misses that do we try embeddings,
// and then the same file is run against both, so they are compared fairly.
//
//   cd web
//   npm run search:test                         (uses scripts/search-tests/maths-year5.json)
//   npm run search:test -- scripts/search-tests/maths-year5.json
//
// Reads NEXT_PUBLIC_SUPABASE_URL and SUPABASE_SECRET_KEY from web/.env.local (the Supabase it searches is the one
// your .env.local points at, normally Staging). Only reads; changes nothing.

import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createClient } from '@supabase/supabase-js';

type Test = { search: string; skill?: string | null; expect: string[] };
type TestFile = { subject: string; year: number; top?: number; tests: Test[] };
type Hit = { label: string; homework_code: string; text: string; rank: number };

const here = dirname(fileURLToPath(import.meta.url));
const file = process.argv[2] ?? join(here, 'search-tests', 'maths-year5.json');
const spec = JSON.parse(readFileSync(file, 'utf8')) as TestFile;
const top = spec.top ?? 5;

const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
const key = process.env.SUPABASE_SECRET_KEY;
if (!url || !key) {
  console.error('NEXT_PUBLIC_SUPABASE_URL and SUPABASE_SECRET_KEY must be in web/.env.local.');
  process.exit(1);
}
const supabase = createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } });

// "Y5-A001 8b" -> "y5-a001|8b" (spaces in the code don't matter)
const id = (code: string, label: string) => `${code.replace(/\s+/g, '').toLowerCase()}|${label.trim().toLowerCase()}`;
const expectId = (e: string) => {
  const at = e.trim().lastIndexOf(' ');
  return id(e.trim().slice(0, at), e.trim().slice(at + 1));
};

console.log(`Search test: ${spec.tests.length} searches in ${spec.subject} Year ${spec.year}, top ${top}, keyword search\n`);
let passed = 0;
for (const [i, t] of spec.tests.entries()) {
  const { data, error } = await supabase.rpc('search_questions_keyword', {
    p_query: t.search, p_subject: spec.subject, p_year: spec.year, p_skill: t.skill ?? null, p_difficulty: null, p_limit: top,
  });
  if (error) { console.error(`${i + 1}. "${t.search}": the search failed: ${error.message}`); continue; }
  const hits = (data ?? []) as Hit[];
  const wanted = new Set(t.expect.map(expectId));
  const at = hits.findIndex((h) => wanted.has(id(h.homework_code, h.label)));
  if (at >= 0) passed++;
  console.log(`${String(i + 1).padStart(2)}. ${at >= 0 ? `PASS (#${at + 1})` : 'MISS     '}  "${t.search}"${t.skill ? ` [skill: ${t.skill}]` : ''}`);
  if (at < 0) {
    console.log(`      wanted: ${t.expect.join(', ') || '(nothing listed yet)'}`);
    console.log(`      got:    ${hits.map((h) => `${h.homework_code} ${h.label}`).join(', ') || '(nothing found)'}`);
  }
}
const target = Math.ceil(spec.tests.length * 0.9);
console.log(`\n${passed} of ${spec.tests.length} found a right question in the top ${top}. ` +
  (passed >= target ? `That meets the target (${target}): keyword search is good enough for now.` : `Target is ${target}: look at the misses.`));
