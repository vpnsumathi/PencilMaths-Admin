'use server';

import { redirect } from 'next/navigation';
import { requireStaffOrTeacher } from '@/lib/auth';
import { writeAreaTips } from '@/lib/ai/readWorksheet';
import type { TipArea } from '@/lib/ai/tips';
import { trashFile } from '@/lib/google/drive';
import { UUID, yearLabel } from '@/lib/options';
import { canMakePacks } from '@/lib/revisionPack/access';
import { loadPack, savePackToDrive } from '@/lib/revisionPack/packs';
import { createClient } from '@/lib/supabase/server';

const withError = (path: string, message: string) => `${path}${path.includes('?') ? '&' : '?'}error=${encodeURIComponent(message)}`;
const safeBack = (value: FormDataEntryValue | null, studentId: string) =>
  typeof value === 'string' && value.startsWith(`/students/${studentId}/revision-pack`) ? value : `/students/${studentId}`;

// Make the PDF (Help/AI/08-revision-packs.md): saves the pack (the database checks who may, and that every question is
// still approved), then makes the PDF and puts it in the student's Drive folder. If Drive fails the pack is still
// saved, and its page offers Download PDF and Save to Drive again.
export async function makeRevisionPack(formData: FormData) {
  await requireStaffOrTeacher();
  const studentId = String(formData.get('student') ?? '');
  if (!UUID.test(studentId)) redirect('/students');
  if (!(await canMakePacks())) redirect(`/students/${studentId}`);
  const back = safeBack(formData.get('back'), studentId);
  const items = formData.getAll('q').map(String).map((v) => v.split(':'))
    .filter(([l, q]) => UUID.test(l ?? '') && UUID.test(q ?? ''))
    .map(([lesson_id, question_version_id]) => ({ lesson_id, question_version_id }));
  if (!items.length) redirect(withError(back, 'Tick at least one question.'));

  const supabase = await createClient();
  const { data: packId, error } = await supabase.rpc('save_revision_pack', {
    p_student: studentId, p_title: String(formData.get('title') ?? ''), p_items: items,
  });
  if (error || !packId) redirect(withError(back, error?.message ?? 'The pack could not be saved.'));

  let drive = 'ok';
  try {
    await savePackToDrive(supabase, packId as string, studentId);
  } catch (e) {
    console.error('revision pack Drive save failed:', e);
    drive = e instanceof Error ? e.message : 'failed';
  }
  redirect(`/students/${studentId}/revision-pack/${packId}${drive === 'ok' ? '?ok=1' : `?drive=${encodeURIComponent(drive)}`}`);
}

export async function saveRevisionPackToDrive(formData: FormData) {
  await requireStaffOrTeacher();
  const studentId = String(formData.get('student') ?? '');
  const packId = String(formData.get('pack') ?? '');
  if (!UUID.test(studentId) || !UUID.test(packId)) redirect('/students');
  if (!(await canMakePacks())) redirect(`/students/${studentId}`);
  let drive = 'ok';
  try {
    await savePackToDrive(await createClient(), packId, studentId);
  } catch (e) {
    console.error('revision pack Drive save failed:', e);
    drive = e instanceof Error ? e.message : 'failed';
  }
  redirect(`/students/${studentId}/revision-pack/${packId}${drive === 'ok' ? '?ok=1' : `?drive=${encodeURIComponent(drive)}`}`);
}

// Show or hide the answers to the student (Help/AI/08-revision-packs.md, section 9). Until shown, the student's
// download has no answer page and the database never sends them the answers.
export async function setPackAnswers(formData: FormData) {
  await requireStaffOrTeacher();
  const studentId = String(formData.get('student') ?? '');
  const packId = String(formData.get('pack') ?? '');
  if (!UUID.test(studentId) || !UUID.test(packId)) redirect('/students');
  if (!(await canMakePacks())) redirect(`/students/${studentId}`);
  const show = formData.get('show') === '1';
  const { error } = await (await createClient()).rpc('set_revision_pack_answers', { p_pack: packId, p_show: show });
  const page = `/students/${studentId}/revision-pack/${packId}`;
  if (error) redirect(withError(page, error.code === 'PGRST202' ? 'Run the student revision packs script first (AI/20261211000001).' : error.message));
  redirect(`${page}?answers=${show ? 'shown' : 'hidden'}`);
}

// Delete a pack made by mistake. Its questions can be picked for the student again. The PDF in Drive goes to the
// bin (best effort: the pack is already gone if Drive fails, and the file can be removed by hand).
export async function deleteRevisionPack(formData: FormData) {
  await requireStaffOrTeacher();
  const studentId = String(formData.get('student') ?? '');
  const packId = String(formData.get('pack') ?? '');
  if (!UUID.test(studentId) || !UUID.test(packId)) redirect('/students');
  if (!(await canMakePacks())) redirect(`/students/${studentId}`);
  const { data: fileId, error } = await (await createClient()).rpc('delete_revision_pack', { p_pack: packId });
  if (error) {
    redirect(withError(`/students/${studentId}/revision-pack/${packId}`,
      error.code === 'PGRST202' ? 'Run the student revision packs script first (AI/20261211000001).' : error.message));
  }
  if (fileId) {
    try { await trashFile(fileId as string); } catch (e) { console.error('revision pack Drive bin failed:', e); }
  }
  redirect(`/students/${studentId}#practice`);
}

// Tips for each area (Help/AI/08-revision-packs.md, section 10).
const tipsPage = (studentId: string, packId: string, query: string) => `/students/${studentId}/revision-pack/${packId}?${query}#tips`;

// "Write tips with AI": one tip per area that has no approved tip yet, saved as drafts for staff to check.
// The AI gets the subject, year, area names and question texts only: no student name, marks, work or answers.
export async function writeTipsWithAI(formData: FormData) {
  await requireStaffOrTeacher();
  const studentId = String(formData.get('student') ?? '');
  const packId = String(formData.get('pack') ?? '');
  if (!UUID.test(studentId) || !UUID.test(packId)) redirect('/students');
  if (!(await canMakePacks())) redirect(`/students/${studentId}`);
  const supabase = await createClient();
  const loaded = await loadPack(supabase, packId, studentId);
  if (!loaded) redirect(`/students/${studentId}`);
  const approved = new Set(loaded.tips.filter((t) => t.approved).map((t) => t.area_no));
  const areas: TipArea[] = loaded.areas.filter((a) => !approved.has(a.no)).map((a) => ({
    area_no: a.no, name: a.name, questions: a.rows.map((r) => r.text),
    answers: a.rows.flatMap((r) => [r.answer?.value ?? '', ...(r.accepted_forms ?? [])]),
  }));
  if (!areas.length) redirect(tipsPage(studentId, packId, 'tips_error=' + encodeURIComponent('Every area already has an approved tip.')));

  const result = await writeAreaTips(loaded.subjectName, yearLabel(loaded.pack.year_group), areas);
  if (result.status !== 'ok') redirect(tipsPage(studentId, packId, 'tips_error=' + encodeURIComponent(result.error)));
  const { error } = await supabase.rpc('set_revision_pack_tips', {
    p_pack: packId, p_tips: result.tips, p_ai: { model: result.model, prompt_version: result.promptVersion },
  });
  if (error) redirect(tipsPage(studentId, packId, 'tips_error=' + encodeURIComponent(error.message)));
  redirect(tipsPage(studentId, packId, `tips=written${result.dropped.length ? `&dropped=${result.dropped.join(',')}` : ''}`));
}

// "Save tips": the words staff kept or wrote, and which ones to show. When the approved tips change and the pack is
// already in Drive, the Drive PDF is made again so it matches (the old one goes to the bin).
export async function savePackTips(formData: FormData) {
  await requireStaffOrTeacher();
  const studentId = String(formData.get('student') ?? '');
  const packId = String(formData.get('pack') ?? '');
  if (!UUID.test(studentId) || !UUID.test(packId)) redirect('/students');
  if (!(await canMakePacks())) redirect(`/students/${studentId}`);
  const supabase = await createClient();
  const loaded = await loadPack(supabase, packId, studentId);
  if (!loaded) redirect(`/students/${studentId}`);
  const tips = loaded.areas.map((a) => ({
    area_no: a.no, tip: String(formData.get(`tip_${a.no}`) ?? '').trim(), approved: formData.get(`approved_${a.no}`) === 'on',
  }));
  const { error } = await supabase.rpc('set_revision_pack_tips', { p_pack: packId, p_tips: tips });
  if (error) redirect(tipsPage(studentId, packId, 'tips_error=' + encodeURIComponent(error.message)));

  const shown = (list: { area_no: number; tip: string; approved: boolean }[]) =>
    JSON.stringify(list.filter((t) => t.approved && t.tip).map((t) => [t.area_no, t.tip.replace(/\s+/g, ' ')]));
  let drive = '';
  if (loaded.pack.drive_file_id && shown(loaded.tips) !== shown(tips)) {
    try {
      await savePackToDrive(supabase, packId, studentId, { replace: true });
    } catch (e) {
      console.error('revision pack Drive update failed:', e);
      drive = `&drive=${encodeURIComponent(e instanceof Error ? e.message : 'failed')}`;
    }
  }
  redirect(tipsPage(studentId, packId, `tips=saved${drive}`));
}
