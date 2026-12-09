// Makes the revision pack PDF: question pages grouped by area, then an answer page (AI plan Part 3 step 2,
// Help/AI/08-revision-packs.md). No AI and no Drive here: it only lays out questions already chosen from the
// approved question bank. No server-only code, so the tests can import it (pdf.test.ts).
import { PDFDocument, StandardFonts, rgb, type PDFFont, type PDFPage } from 'pdf-lib';

export type PackQuestion = {
  text: string;
  answer_type: string;
  answer: { value?: string; units?: string; choices?: string[] };
  accepted_forms: string[];
  marks: number;
  marking_notes: string | null;
  source: string;            // where it came from, e.g. TY5-A003 Q2 ('' to leave it off, as for students)
};
// tip: a staff-approved tip printed at the top of the area's questions (Help/AI/08 section 10).
export type PackArea = { name: string; questions: PackQuestion[]; tip?: string | null };
// parts: which pages to make (both by default). Students get the questions, and the answers once staff show them.
export type PackInfo = { title: string; forName: string; subtitle: string; areas: PackArea[]; parts?: { questions: boolean; answers: boolean } };

const A4: [number, number] = [595.28, 841.89];
const MARGIN = 50;
const WIDTH = A4[0] - 2 * MARGIN;
const BRAND = rgb(0.19, 0.18, 0.51);
const GREY = rgb(0.39, 0.45, 0.55);
const LINE = rgb(0.58, 0.64, 0.72);
const BLACK = rgb(0.06, 0.09, 0.16);

// The PDF's built-in fonts can only print about 220 characters. Maths signs they lack are written out;
// anything else they can't print becomes "?", so a pack never fails to print.
const SWAPS: Record<string, string> = {
  '−': '-', '–': '-', '—': '-', '≤': '<=', '≥': '>=', '≠': 'is not equal to', '≈': 'approx.', '√': 'square root of ',
  'π': 'pi', '□': '___', '☐': '___', '∠': 'angle ', '°': '°', ' ': ' ', '\t': ' ', '⁄': '/', '∶': ':', '·': '·',
};
export function pdfSafe(text: string, printable: Set<number>): string {
  let out = '';
  for (const ch of text.normalize('NFC')) {
    const swap = SWAPS[ch] ?? ch;
    for (const c of swap) out += c === '\n' || printable.has(c.codePointAt(0)!) ? c : '?';
  }
  return out;
}

// Splits text into lines that fit `width`, keeping the writer's own line breaks. A word longer than a line is cut.
export function wrapLines(text: string, width: number, measure: (s: string) => number): string[] {
  const lines: string[] = [];
  for (const para of text.split('\n')) {
    let line = '';
    for (const word of para.split(/ +/).filter(Boolean)) {
      const next = line ? `${line} ${word}` : word;
      if (measure(next) <= width) { line = next; continue; }
      if (line) lines.push(line);
      let rest = word;
      while (measure(rest) > width && rest.length > 1) {
        let cut = rest.length - 1;
        while (cut > 1 && measure(rest.slice(0, cut)) > width) cut--;
        lines.push(rest.slice(0, cut));
        rest = rest.slice(cut);
      }
      line = rest;
    }
    lines.push(line);
  }
  return lines;
}

// The answer as it goes on the answer page.
export function answerText(q: PackQuestion): string {
  if (q.answer_type === 'working') return q.marking_notes ? `Mark scheme: ${q.marking_notes}` : 'Check the working.';
  const value = [q.answer.value?.trim(), q.answer.units?.trim()].filter(Boolean).join(' ');
  const also = q.accepted_forms.filter((f) => f.trim() && f.trim() !== q.answer.value?.trim());
  return also.length ? `${value} (also accept: ${also.join(', ')})` : value;
}

// Multiple-choice options that aren't already written in the question.
export function choicesToPrint(q: PackQuestion): string[] {
  const choices = (q.answer.choices ?? []).map((c) => c.trim()).filter(Boolean);
  if (q.answer_type !== 'multiple_choice' || !choices.length) return [];
  return choices.every((c) => q.text.includes(c)) ? [] : choices;
}

export async function buildRevisionPackPdf(info: PackInfo): Promise<Uint8Array> {
  const doc = await PDFDocument.create();
  doc.setTitle(info.title);
  doc.setCreator('PencilMaths');
  const font = await doc.embedFont(StandardFonts.Helvetica);
  const bold = await doc.embedFont(StandardFonts.HelveticaBold);
  const printable = new Set(font.getCharacterSet());
  const safe = (s: string) => pdfSafe(s, printable);

  let page: PDFPage = doc.addPage(A4);
  let y = A4[1] - MARGIN;
  const newPage = () => { page = doc.addPage(A4); y = A4[1] - MARGIN; };
  const room = (h: number) => { if (y - h < MARGIN + 20) newPage(); };
  const write = (text: string, opts: { f?: PDFFont; size?: number; color?: ReturnType<typeof rgb>; x?: number; width?: number; gap?: number } = {}) => {
    const f = opts.f ?? font; const size = opts.size ?? 11; const x = opts.x ?? MARGIN; const lead = size * 1.35;
    for (const line of wrapLines(safe(text), opts.width ?? WIDTH - (x - MARGIN), (s) => f.widthOfTextAtSize(s, size))) {
      room(lead);
      page.drawText(line, { x, y: y - size, size, font: f, color: opts.color ?? BLACK });
      y -= lead;
    }
    y -= opts.gap ?? 0;
  };
  const heading = (text: string) => {
    room(40);
    y -= 10;
    write(text, { f: bold, size: 13, color: BRAND, gap: 2 });
    page.drawLine({ start: { x: MARGIN, y }, end: { x: A4[0] - MARGIN, y }, thickness: 0.6, color: LINE });
    y -= 8;
  };

  const parts = info.parts ?? { questions: true, answers: true };
  // Question numbers run through the pack, so the answer page matches the question pages.
  const numbers: number[][] = [];
  let n = 0;
  for (const area of info.areas) numbers.push(area.questions.map(() => ++n));

  // Question pages.
  if (parts.questions) {
    write(info.title, { f: bold, size: 18, gap: 2 });
    write(`${info.forName} · ${info.subtitle}`, { size: 10, color: GREY, gap: 6 });
    for (const [ai, area] of info.areas.entries()) {
      heading(`${ai + 1}. ${area.name}`);
      if (area.tip) write(`Tip: ${area.tip}`, { size: 10, color: BRAND, gap: 8 });
      for (const [qi, q] of area.questions.entries()) {
        const num = numbers[ai][qi];
        const marks = `${q.marks} mark${q.marks === 1 ? '' : 's'}`;
        const mw = font.widthOfTextAtSize(marks, 9);
        const lines = wrapLines(safe(q.text), WIDTH - 70, (s) => font.widthOfTextAtSize(s, 11)).length;
        room(lines * 15 + 50);
        page.drawText(marks, { x: A4[0] - MARGIN - mw, y: y - 10, size: 9, font, color: GREY });
        page.drawText(`${num})`, { x: MARGIN, y: y - 11, size: 11, font: bold, color: BLACK });
        write(q.text, { x: MARGIN + 24, width: WIDTH - 94 });
        for (const [ci, c] of choicesToPrint(q).entries()) write(`${String.fromCharCode(65 + ci)})  ${c}`, { x: MARGIN + 36 });
        const blank = q.answer_type === 'working' ? 4 : choicesToPrint(q).length ? 0 : 1;
        for (let i = 0; i < blank; i++) {
          room(24);
          y -= 20;
          page.drawLine({ start: { x: MARGIN + 24, y }, end: { x: MARGIN + 24 + WIDTH * 0.6, y }, thickness: 0.6, color: LINE });
        }
        y -= 4;
        if (q.source) write(`From ${q.source}`, { x: MARGIN + 24, size: 7.5, color: GREY, gap: 10 });
        else y -= 10;
      }
    }
  }

  // Answer page.
  if (parts.answers) {
    if (parts.questions) newPage();
    write('Answers', { f: bold, size: 18, gap: 2 });
    write(`${info.title} · ${parts.questions ? 'for the teacher or parent' : 'check your work'}`, { size: 10, color: GREY, gap: 6 });
    for (const [ai, area] of info.areas.entries()) {
      heading(`${ai + 1}. ${area.name}`);
      for (const [qi, q] of area.questions.entries()) write(`${numbers[ai][qi]})  ${answerText(q)}`, { gap: 3 });
    }
  }

  // Page numbers.
  const pages = doc.getPages();
  pages.forEach((p, i) => {
    const label = safe(`${info.title} · page ${i + 1} of ${pages.length}`);
    p.drawText(label, { x: MARGIN, y: MARGIN / 2, size: 8, font, color: GREY });
  });
  return doc.save();
}
