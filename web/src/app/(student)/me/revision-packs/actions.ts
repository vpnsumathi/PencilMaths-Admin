'use server';

import { redirect } from 'next/navigation';
import { UUID } from '@/lib/options';
import { isReason } from '@/lib/questionReports';
import { createClient } from '@/lib/supabase/server';

// The student (or a family login, for the child picked) ticks a revision pack as done, or not done
// (Help/AI/08-revision-packs.md, section 9). The database checks the pack is theirs.
export async function setMyPackDone(formData: FormData) {
  const packId = String(formData.get('pack') ?? '');
  if (!UUID.test(packId)) redirect('/me/revision-packs');
  const { error } = await (await createClient()).rpc('set_my_revision_pack_done', { p_pack: packId, p_done: formData.get('done') === '1' });
  if (error) {
    console.error('set_my_revision_pack_done failed:', error.message);
    redirect(`/me/revision-packs?error=${encodeURIComponent('Sorry, that did not save. Please try again.')}`);
  }
  redirect('/me/revision-packs');
}

// "Problem with a question?" on a pack (Help/AI/11-report-a-problem.md): the student says which question number and
// what is wrong. The database checks the pack is theirs; staff see the report in the Question bank.
export async function reportMyPackQuestion(formData: FormData) {
  const packId = String(formData.get('pack') ?? '');
  const position = Number(formData.get('position'));
  const reason = String(formData.get('reason') ?? '');
  const back = (message: string) => redirect(`/me/revision-packs?error=${encodeURIComponent(message)}`);
  if (!UUID.test(packId) || !Number.isInteger(position) || position < 1) back('Choose the question number.');
  if (!isReason(reason)) back('Choose what is wrong with the question.');
  const note = String(formData.get('note') ?? '').trim().slice(0, 300) || null;
  const { error } = await (await createClient()).rpc('report_my_pack_question', {
    p_pack: packId, p_position: position, p_reason: reason, p_note: note,
  });
  if (error) {
    console.error('report_my_pack_question failed:', error.message);
    // Our own messages ("Say what is wrong with the question.") are safe to show; anything else gets a general one.
    back(error.code === 'P0001' ? error.message : 'Sorry, that did not send. Please try again.');
  }
  redirect('/me/revision-packs?reported=1');
}
