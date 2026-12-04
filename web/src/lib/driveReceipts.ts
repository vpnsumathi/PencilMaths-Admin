import 'server-only';
import { getViewer } from '@/lib/auth';
import { createAdminClient } from '@/lib/supabase/admin';

// A teacher may only record Google Drive files that the app itself uploaded or checked for them (audit R1,
// guide 32). Call this after the upload or folder check, before saving the file_links or class_notes row: it
// writes a receipt that the database looks for when a teacher saves a Drive file
// (20261126000001_teacher_files_checked.sql). studentId: for a corrected sheet, the student it is for.
// Staff need no receipt. If the receipt can't be written, the save that follows is refused by the database.
export async function allowDriveFiles(fileIds: string[], studentId: string | null = null) {
  if (fileIds.length === 0) return;
  const viewer = await getViewer();
  if (viewer?.kind !== 'teacher') return;
  const { error } = await createAdminClient().from('drive_file_receipts').insert(
    fileIds.map((file_id) => ({ file_id, user_id: viewer.userId, student_id: studentId })),
  );
  // Before the script has run there is no table and no check, so the save still works.
  if (error) console.error('allowDriveFiles: receipt not saved:', error.message);
}
