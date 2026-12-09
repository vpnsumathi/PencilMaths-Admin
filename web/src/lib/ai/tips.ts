// Tips for each area of a revision pack (Help/AI/08-revision-packs.md, section 10): the prompt, the answer shape, and
// the checks on what comes back. No server-only code, so the tests can import it (tips.test.ts).
//
// What goes to the AI: the subject, year, area names and the pack's question texts. Never the student's name, marks
// or work, and never the answers (so a tip can't copy one). Every tip is a draft until staff approve it.

export const TIPS_PROMPT_VERSION = 'area-tips-v1'; // change this whenever tipsPrompt changes (kept with each tip)
export const MAX_TIP = 300;                         // characters (the database refuses longer)

export type TipArea = { area_no: number; name: string; questions: string[]; answers: string[] };
export type AiTip = { area_no: number; tip: string };

export const TIPS_SCHEMA = {
  type: 'object',
  properties: {
    tips: {
      type: 'array',
      items: {
        type: 'object',
        properties: { area_no: { type: 'integer' }, tip: { type: 'string' } },
        required: ['area_no', 'tip'],
      },
    },
  },
  required: ['tips'],
} as const;

export function tipsPrompt(subject: string, year: string, areas: TipArea[]) {
  const list = areas.map((a) => [
    `Area ${a.area_no}: ${a.name}`,
    ...a.questions.slice(0, 6).map((q) => `  - ${q.replace(/\s+/g, ' ').slice(0, 300)}`),
  ].join('\n')).join('\n\n');
  return `You help a UK tutoring centre. A ${year} ${subject} student is doing a revision pack with the areas below
(some of the questions are listed under each area).

Write ONE short tip for each area, for the student to read before starting that area:
- Explain HOW to go about these questions: the method, what to look for, or a common mistake to avoid.
- Never give or hint at the answer to any listed question, and never work one out.
- At most 2 sentences and ${MAX_TIP - 60} characters. Plain words a ${year} student understands. UK spelling.
- Talk to the student as "you". No greeting, no emojis, no markdown.

Answer with JSON only: {"tips": [{"area_no": <number>, "tip": "<tip>"}]}, one entry per area, using the area numbers below.

${list}`;
}

// Whole numbers and words in an answer, for spotting a tip that gives one away ("400,000" and "400000" match).
const norm = (s: string) => s.toLowerCase().replace(/(\d),(?=\d{3}\b)/g, '$1').replace(/\s+/g, ' ').trim();

// True when the tip contains one of the area's answers as a whole word or number. Single characters ("5", "a") are too
// common to tell, so they are not checked.
export function givesAnswerAway(tip: string, answers: string[]) {
  const t = ` ${norm(tip).replace(/[^\p{L}\p{N}.%/ -]/gu, ' ')} `;
  return answers.map(norm).filter((a) => a.length >= 2).some((a) => {
    const escaped = a.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    return new RegExp(`(^|[^\\p{L}\\p{N}.])${escaped}(?![\\p{L}\\p{N}]|\\.\\d)`, 'u').test(t);
  });
}

// The AI's tips that can be kept: one per area in the pack, tidied, not too long, not giving an answer away.
// dropped lists the areas whose tip was refused, so the page can say so.
export function cleanTips(raw: unknown, areas: TipArea[]): { tips: AiTip[]; dropped: number[] } {
  const list = (raw as { tips?: unknown })?.tips;
  const tips: AiTip[] = [];
  const dropped: number[] = [];
  if (!Array.isArray(list)) return { tips, dropped: areas.map((a) => a.area_no) };
  for (const area of areas) {
    const item = list.find((t) => Number((t as AiTip)?.area_no) === area.area_no) as AiTip | undefined;
    const tip = typeof item?.tip === 'string' ? item.tip.replace(/\s+/g, ' ').replace(/[*_#`]/g, '').trim() : '';
    if (!tip || tip.length > MAX_TIP || givesAnswerAway(tip, area.answers)) dropped.push(area.area_no);
    else tips.push({ area_no: area.area_no, tip });
  }
  return { tips, dropped };
}
