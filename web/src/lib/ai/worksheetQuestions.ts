// The shape of a worksheet's questions, shared by the AI reader, the Worksheet review page and the database
// (save_worksheet_draft). No server-only code here, so the tests can import it (worksheetQuestions.test.ts).
// Guide: Help/AI/04-read-with-ai.md.

export const ANSWER_TYPES = ['number', 'fraction', 'expression', 'multiple_choice', 'short_text', 'working'] as const;
export type AnswerType = (typeof ANSWER_TYPES)[number];

export const ANSWER_TYPE_LABELS: Record<AnswerType, string> = {
  number: 'Number',
  fraction: 'Fraction',
  expression: 'Expression (algebra)',
  multiple_choice: 'Multiple choice',
  short_text: 'Word or phrase',
  working: 'Working / show that',
};

export const DIFFICULTY_LABELS: Record<number, string> = { 1: '1 · Recall', 2: '2 · Apply', 3: '3 · Reason' };
export const MAX_QUESTION_MARKS = 50; // the same limit as question_versions.marks
export const MAX_EXTRA_SKILLS = 3;    // the same limit as question_versions.extra_skills

// One question as the review page edits it and as save_worksheet_draft takes it.
export type DraftQuestion = {
  question_id?: string;        // missing for a new question
  label: string;               // as printed: 1, 2a, 2b
  text: string;
  answer_type: AnswerType;
  answer: { value?: string; units?: string; tolerance?: number; choices?: string[] };
  accepted_forms: string[];
  marks: number;
  marking_notes: string | null;
  skill: string | null;         // the main skill
  extra_skills: string[];       // up to 3 more skills the question also tests
  difficulty: number | null;
};

// What we ask the AI to send back: a flat shape (every field required, "" or [] for none), because structured
// output needs every field listed. normalizeAiQuestions turns it into DraftQuestion.
export type AiQuestion = {
  label: string;
  text: string;
  answer_type: string;
  answer: string;
  units: string;
  choices: string[];
  accepted_forms: string[];
  marks: number;
  marks_printed: boolean;
  marking_notes: string;
  skill: string;
  extra_skills: string[];
  difficulty: number;
};
export type AiReading = { readable: boolean; problem: string; questions: AiQuestion[] };

// The JSON schema the AI's answer must follow (Gemini responseJsonSchema; plain JSON Schema, so another provider can
// use it too). Every field is required, so the answer always has the same shape.
export const AI_READING_SCHEMA = {
  type: 'object',
  required: ['readable', 'problem', 'questions'],
  properties: {
    readable: { type: 'boolean', description: 'false if this is not a worksheet with questions, or the pages cannot be read' },
    problem: { type: 'string', description: 'why it could not be read, or anything the reviewer should check; "" if none' },
    questions: {
      type: 'array',
      items: {
        type: 'object',
        required: ['label', 'text', 'answer_type', 'answer', 'units', 'choices', 'accepted_forms', 'marks', 'marks_printed',
          'marking_notes', 'skill', 'extra_skills', 'difficulty'],
        properties: {
          label: { type: 'string', description: 'the question number as printed: 1, 2a, 2b' },
          text: { type: 'string', description: 'the question as printed, including any numbers it needs' },
          answer_type: { type: 'string', enum: [...ANSWER_TYPES] },
          answer: { type: 'string', description: 'the correct answer; "" for working questions' },
          units: { type: 'string', description: 'units of a number answer, e.g. cm; "" if none' },
          choices: { type: 'array', items: { type: 'string' }, description: 'multiple choice options; [] otherwise' },
          accepted_forms: { type: 'array', items: { type: 'string' }, description: 'other correct ways to write the answer' },
          marks: { type: 'integer', description: 'marks printed on the sheet, otherwise 1' },
          marks_printed: { type: 'boolean', description: 'true if the marks are printed on the sheet' },
          marking_notes: { type: 'string', description: 'mark scheme; required for working questions, otherwise ""' },
          skill: { type: 'string', description: 'the main skill, copied from the list given, or "" if none fits' },
          extra_skills: { type: 'array', items: { type: 'string' }, description: 'up to 3 more skills from the list that the question also tests; [] if none' },
          difficulty: { type: 'integer', description: '1 recall, 2 apply, 3 reason' },
        },
      },
    },
  },
} as const;

const clean = (s: unknown) => (typeof s === 'string' ? s.replace(/\s+/g, ' ').trim() : '');
export const cleanSkill = (s: unknown) => clean(s).toLowerCase();

// Turns the AI's answer into draft questions the database will accept. Never trusts it blindly:
//   - unknown answer types become "working"; a question with no answer becomes "working" with a note to check
//   - marks are 1 to 50 (1 when not printed); difficulty is 1 to 3 or empty
//   - a skill not on the list is dropped (when there is a list), so the save is not refused; extra skills too, and
//     extra skills are kept only with a main skill, without repeats, at most 3
//   - repeated or empty labels are numbered again
// Returns the questions and notes for the reviewer about anything that was changed.
export function normalizeAiQuestions(reading: AiReading, skillList: string[]): { questions: DraftQuestion[]; notes: string[] } {
  const notes: string[] = [];
  const allowed = new Set(skillList.map(cleanSkill));
  const seen = new Set<string>();
  const questions: DraftQuestion[] = [];

  for (const [i, q] of (reading.questions ?? []).entries()) {
    const text = (typeof q.text === 'string' ? q.text : '').trim();
    if (!text) continue;
    let label = clean(q.label) || String(i + 1);
    if (seen.has(label.toLowerCase())) {
      let n = 2;
      while (seen.has(`${label} (${n})`.toLowerCase())) n++;
      notes.push(`Two questions were labelled ${label}; the second is now "${label} (${n})".`);
      label = `${label} (${n})`;
    }
    seen.add(label.toLowerCase());

    let type: AnswerType = (ANSWER_TYPES as readonly string[]).includes(q.answer_type) ? (q.answer_type as AnswerType) : 'working';
    const value = clean(q.answer);
    let notesText = (typeof q.marking_notes === 'string' ? q.marking_notes : '').trim();
    if (type !== 'working' && !value) {
      type = 'working';
      notesText = notesText || 'The AI did not give an answer. Add the answer or mark scheme.';
      notes.push(`Question ${label}: no answer came back, so it is set to "working". Add the answer.`);
    }
    if (type === 'working' && !notesText) notesText = value ? `Answer: ${value}` : 'Add the mark scheme.';

    const answer: DraftQuestion['answer'] = {};
    if (type !== 'working') answer.value = value;
    if (type === 'number' && clean(q.units)) answer.units = clean(q.units);
    if (type === 'multiple_choice') {
      const choices = (q.choices ?? []).map(clean).filter(Boolean);
      if (choices.length) answer.choices = choices;
    }

    let marks = Number.isInteger(q.marks) ? q.marks : 1;
    if (!q.marks_printed) marks = 1;
    marks = Math.min(Math.max(marks, 1), MAX_QUESTION_MARKS);

    let skill: string | null = cleanSkill(q.skill) || null;
    if (skill && allowed.size && !allowed.has(skill)) {
      notes.push(`Question ${label}: the suggested skill "${skill}" is not on the skill list, so it was left empty.`);
      skill = null;
    }
    if (skill && skill.length > 80) skill = null;

    let extra = [...new Set((Array.isArray(q.extra_skills) ? q.extra_skills : []).map(cleanSkill))]
      .filter((s) => s && s !== skill && s.length <= 80);
    const notListed = allowed.size ? extra.filter((s) => !allowed.has(s)) : [];
    if (notListed.length) {
      notes.push(`Question ${label}: extra skill${notListed.length > 1 ? 's' : ''} not on the skill list left out: ${notListed.map((s) => `"${s}"`).join(', ')}.`);
      extra = extra.filter((s) => allowed.has(s));
    }
    if (!skill) extra = [];
    if (extra.length > MAX_EXTRA_SKILLS) extra = extra.slice(0, MAX_EXTRA_SKILLS);

    const difficulty = [1, 2, 3].includes(q.difficulty) ? q.difficulty : null;
    const accepted = [...new Set((q.accepted_forms ?? []).map(clean).filter((f) => f && f !== value))];

    questions.push({
      label, text, answer_type: type, answer, accepted_forms: accepted, marks,
      marking_notes: notesText || null, skill, extra_skills: extra, difficulty,
    });
  }
  return { questions, notes };
}

// Checks a question list from the review page before it goes to the database, so the teacher gets a clear message.
// Returns a problem in words, or null.
export function checkDraft(questions: DraftQuestion[]): string | null {
  const labels = new Set<string>();
  for (const [i, q] of questions.entries()) {
    const name = q.label?.trim() || `number ${i + 1}`;
    if (!q.label?.trim()) return `Question ${i + 1} needs a label (1, 2a…).`;
    if (labels.has(q.label.trim())) return `Two questions are labelled ${q.label.trim()}.`;
    labels.add(q.label.trim());
    if (!q.text?.trim()) return `Question ${name} needs its text.`;
    if (!(ANSWER_TYPES as readonly string[]).includes(q.answer_type)) return `Question ${name}: choose the answer type.`;
    if (q.answer_type !== 'working' && !q.answer?.value?.trim()) return `Question ${name} needs an answer.`;
    if (q.answer_type === 'working' && !q.marking_notes?.trim()) return `Question ${name} is a "working" question: add the mark scheme.`;
    if (!Number.isInteger(q.marks) || q.marks < 1 || q.marks > MAX_QUESTION_MARKS) return `Question ${name}: marks must be 1 to ${MAX_QUESTION_MARKS}.`;
    if (q.difficulty != null && ![1, 2, 3].includes(q.difficulty)) return `Question ${name}: difficulty must be 1, 2 or 3.`;
    const extra = q.extra_skills ?? [];
    if (extra.length && !q.skill?.trim()) return `Question ${name}: choose the main skill before adding extra skills.`;
    if (extra.length > MAX_EXTRA_SKILLS) return `Question ${name}: at most ${MAX_EXTRA_SKILLS} extra skills.`;
  }
  return null;
}

// Build with AI (Help/AI/09-build-with-ai.md): most questions an extra practice set can hold.
export const MAX_EXTRA_QUESTIONS = 60;

// Two questions are "the same" when their words match, ignoring case, spaces and punctuation.
export const sameQuestionKey = (text: string) => text.toLowerCase().replace(/[^\p{L}\p{N}]+/gu, ' ').trim();

// Adds the AI's new questions to the extra practice draft: drops any that repeat a question already in the bank
// (`avoid`: the worksheet's and the draft's own texts) or each other, numbers the rest after the draft's questions,
// and keeps the set within MAX_EXTRA_QUESTIONS.
export function mergeBuiltQuestions(current: DraftQuestion[], built: DraftQuestion[], avoid: string[]) {
  const taken = new Set([...avoid, ...current.map((q) => q.text)].map(sameQuestionKey));
  const used = new Set(current.map((q) => q.label.trim().toLowerCase()));
  let next = Math.max(0, ...current.map((q) => (/^\d+$/.test(q.label.trim()) ? Number(q.label.trim()) : 0))) + 1;
  const added: DraftQuestion[] = [];
  let repeats = 0;
  let overLimit = 0;
  for (const q of built) {
    const key = sameQuestionKey(q.text);
    if (!key || taken.has(key)) { repeats++; continue; }
    if (current.length + added.length >= MAX_EXTRA_QUESTIONS) { overLimit++; continue; }
    taken.add(key);
    while (used.has(String(next))) next++;
    used.add(String(next));
    added.push({ ...q, question_id: undefined, label: String(next++) });
  }
  return { questions: [...current, ...added], added: added.length, repeats, overLimit };
}
