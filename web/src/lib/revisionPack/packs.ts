import 'server-only';
import type { SupabaseClient } from '@supabase/supabase-js';
import { formatDay } from '@/lib/format';
import { findOrCreateFolder, trashFile, uploadFile } from '@/lib/google/drive';
import { yearLabel } from '@/lib/options';
import { ensureStudentDriveFolder } from '@/lib/students/driveFolder';
import { createAdminClient } from '@/lib/supabase/admin';
import { buildRevisionPackPdf, type PackArea, type PackInfo } from './pdf.ts';

// Loading a saved revision pack and saving its PDF to the student's Drive folder (Help/AI/08-revision-packs.md).

export type Pack = {
  id: string; student_id: string; subject_id: string; year_group: number; title: string; lesson_ids: string[];
  drive_file_id: string | null; drive_url: string | null; created_at: string;
  answers_shown_at?: string | null; done_at?: string | null; // from AI/20261211000001_student_revision_packs.sql
};
// A tip for one area (AI/20261212000001_revision_pack_tips.sql). Only approved ones are printed.
export type PackTip = { area_no: number; tip: string; approved: boolean; source: 'ai' | 'staff' };
export type PackQuestionRow = {
  position: number; area_no: number; area_name: string; source: string; text: string; answer_type: string;
  answer: { value?: string; units?: string; choices?: string[] }; accepted_forms: string[]; marks: number;
  marking_notes: string | null; skill: string | null; difficulty: number | null;
  question_id: string | null; // the bank question it was copied from (null if since deleted); for "Report a problem"
};

// The pack with its questions grouped by area, or null when this person can't see it (database rules decide).
export async function loadPack(supabase: SupabaseClient, packId: string, studentId: string) {
  // '*' so the page also works before the student packs script has added answers_shown_at and done_at.
  const { data: pack } = await supabase.from('revision_packs').select('*')
    .eq('id', packId).eq('student_id', studentId).maybeSingle();
  if (!pack) return null;
  const [{ data: rows }, { data: student }, { data: subject }, { data: tipRows, error: tipsError }] = await Promise.all([
    supabase.from('revision_pack_questions')
      .select('position, area_no, area_name, source, text, answer_type, answer, accepted_forms, marks, marking_notes, skill, difficulty, question_id')
      .eq('pack_id', packId).order('position'),
    supabase.from('students').select('first_name, last_name, code').eq('id', studentId).maybeSingle(),
    supabase.from('subjects').select('name').eq('id', pack.subject_id).maybeSingle(),
    // Fails (and is ignored) before the tips script has run: then there are no tips.
    supabase.from('revision_pack_tips').select('area_no, tip, approved, source').eq('pack_id', packId).order('area_no'),
  ]);
  const tips = (tipsError ? [] : tipRows ?? []) as PackTip[];
  const areas: (PackArea & { no: number; rows: PackQuestionRow[] })[] = [];
  for (const r of (rows ?? []) as PackQuestionRow[]) {
    let area = areas.find((a) => a.no === r.area_no);
    if (!area) {
      const tip = tips.find((t) => t.area_no === r.area_no && t.approved)?.tip ?? null;
      areas.push(area = { no: r.area_no, name: r.area_name, tip, questions: [], rows: [] });
    }
    area.rows.push(r);
    area.questions.push({ text: r.text, answer_type: r.answer_type, answer: r.answer ?? {}, accepted_forms: r.accepted_forms ?? [],
      marks: r.marks, marking_notes: r.marking_notes, source: r.source });
  }
  const p = pack as Pack;
  const info: PackInfo = {
    title: p.title,
    forName: student?.first_name ?? 'Student',
    subtitle: `${subject?.name ?? p.subject_id} ${yearLabel(p.year_group)} · ${formatDay(p.created_at)}`,
    areas,
  };
  return { pack: p, areas, info, student, tips, tipsReady: !tipsError, subjectName: subject?.name ?? p.subject_id };
}

export function packFileName(info: PackInfo, pack: Pack) {
  const day = new Date(pack.created_at).toISOString().slice(0, 10);
  return `${info.title} - ${info.forName} - ${day}.pdf`.replace(/[\\/:*?"<>|]+/g, '-');
}

// Makes the PDF and puts it in PencilMaths / Students / <student> / Revision packs, then records it on the pack.
// Call only after the database has said this person may make packs for the student (save_revision_pack or loadPack):
// teachers can't read student folders themselves, so the folder is found with the server's own connection.
// replace: make a new PDF even if one is in Drive (after the tips change), then bin the old one.
export async function savePackToDrive(supabase: SupabaseClient, packId: string, studentId: string, { replace = false } = {}) {
  const loaded = await loadPack(supabase, packId, studentId);
  if (!loaded) throw new Error('Revision pack not found.');
  if (loaded.pack.drive_url && !replace) return loaded.pack.drive_url;
  const old = loaded.pack.drive_file_id;
  const admin = createAdminClient();
  await ensureStudentDriveFolder(studentId, admin);
  const { data: folder } = await admin.from('file_links').select('external_id')
    .eq('student_id', studentId).eq('owner_type', 'student_folder').eq('provider', 'google_drive').maybeSingle();
  if (!folder?.external_id) throw new Error('The student has no Google Drive folder.');
  const packsFolder = await findOrCreateFolder('Revision packs', folder.external_id);
  const bytes = await buildRevisionPackPdf(loaded.info);
  const file = await uploadFile(packsFolder.id, packFileName(loaded.info, loaded.pack), 'application/pdf',
    bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer);
  const { error } = await supabase.rpc('set_revision_pack_file', { p_pack: packId, p_file_id: file.id, p_url: file.webViewLink });
  if (error) throw new Error(`Saved in Drive but not recorded: ${error.message}`);
  if (old && old !== file.id) {
    try { await trashFile(old); } catch (e) { console.error('old revision pack PDF not binned:', e); }
  }
  return file.webViewLink;
}

// What my_revision_pack (AI/20261211000001) sends the signed-in student: their pack, answers only once staff show them.
export type MyPack = {
  id: string; title: string; subject: string; year_group: number; created_at: string; answers_shown: boolean;
  done_at: string | null; first_name: string;
  questions: { area_no: number; area_name: string; text: string; answer_type: string; marks: number;
    answer: PackQuestionRow['answer'] | null; accepted_forms: string[] | null; marking_notes: string | null }[];
};

// The student's PDF: questions only, or answers only (never both, so the questions can be done first), and no
// "From TY5-A003 Q2" line, which means nothing to a student.
// tips: the approved tips (my_revision_pack_tips), printed on the question pages.
export function myPackInfo(p: MyPack, part: 'questions' | 'answers', tips: { area_no: number; tip: string }[] = []): PackInfo {
  const areas: PackArea[] = [];
  let last: number | null = null;
  for (const q of p.questions) {
    if (q.area_no !== last) {
      areas.push({ name: q.area_name, tip: tips.find((t) => t.area_no === q.area_no)?.tip ?? null, questions: [] });
      last = q.area_no;
    }
    areas[areas.length - 1].questions.push({ text: q.text, answer_type: q.answer_type, answer: q.answer ?? {},
      accepted_forms: q.accepted_forms ?? [], marks: q.marks, marking_notes: q.marking_notes, source: '' });
  }
  return {
    title: p.title, forName: p.first_name, areas,
    subtitle: `${p.subject} ${yearLabel(p.year_group)} · ${formatDay(p.created_at)}`,
    parts: { questions: part === 'questions', answers: part === 'answers' },
  };
}
