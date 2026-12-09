import type { AnswerType, DraftQuestion } from '@/lib/ai/worksheetQuestions';
import type { createClient } from '@/lib/supabase/server';

type Supabase = Awaited<ReturnType<typeof createClient>>;
type Row = {
  worksheet_version_id: string; position: number; label: string;
  question_versions: {
    question_id: string; text: string; answer_type: AnswerType; answer: DraftQuestion['answer']; accepted_forms: string[];
    marks: number; marking_notes: string | null; skill: string | null; extra_skills: string[] | null; difficulty: number | null;
  } | null;
};

// The questions of some worksheet versions, in order, in the shape the editor uses, by version id.
export async function versionQuestions(supabase: Supabase, versionIds: (string | null)[]): Promise<Map<string, DraftQuestion[]>> {
  const ids = versionIds.filter((v): v is string => !!v);
  const out = new Map<string, DraftQuestion[]>(ids.map((id) => [id, []]));
  if (!ids.length) return out;
  const { data, error } = await supabase.from('worksheet_version_questions')
    .select('worksheet_version_id, position, label, question_versions(question_id, text, answer_type, answer, accepted_forms, marks, marking_notes, skill, extra_skills, difficulty)')
    .in('worksheet_version_id', ids).order('position');
  if (error) console.error('worksheet questions failed:', error.message);
  for (const r of (data ?? []) as unknown as Row[]) {
    const q = r.question_versions;
    if (!q) continue;
    out.get(r.worksheet_version_id)?.push({
      question_id: q.question_id, label: r.label, text: q.text, answer_type: q.answer_type, answer: q.answer ?? {},
      accepted_forms: q.accepted_forms ?? [], marks: q.marks, marking_notes: q.marking_notes, skill: q.skill,
      extra_skills: q.extra_skills ?? [], difficulty: q.difficulty,
    });
  }
  return out;
}
