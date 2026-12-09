import 'server-only';
import { getViewer } from '@/lib/auth';

// Who may make revision packs (Help/AI/08-revision-packs.md section 1).
// 8 Dec 2026: staff only for now; teachers see the Possible areas to practise card without tick boxes or packs.
// To let teachers make packs for their own students, change this to true. The database already allows it
// (can_make_revision_pack), so nothing else needs to change.
export const TEACHERS_CAN_MAKE_PACKS = false;

export async function canMakePacks() {
  const viewer = await getViewer();
  return viewer?.kind === 'staff' || (viewer?.kind === 'teacher' && TEACHERS_CAN_MAKE_PACKS);
}
