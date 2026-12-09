import { NextResponse } from 'next/server';
import { getViewer } from '@/lib/auth';
import { downloadFile } from '@/lib/google/drive';
import { UUID } from '@/lib/options';
import { createClient } from '@/lib/supabase/server';

// The worksheet PDF for the Worksheet review page, shown beside the questions. The server fetches it from the
// PencilMaths Google Drive (teachers have no Drive access of their own). The database rules decide who may see the
// worksheet: anyone who can't see it in worksheet_status gets "Not found".
// ?file=<drive id> asks for that exact file, so the page shows the PDF it will approve against.
export async function GET(request: Request, { params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  if (!UUID.test(id) || !(await getViewer())) return new NextResponse('Not found', { status: 404 });
  const supabase = await createClient();
  const { data: sheet } = await supabase.from('worksheet_status')
    .select('drive_file_id, file_name, homework_code').eq('lesson_homework_id', id).maybeSingle();
  if (!sheet?.drive_file_id) return new NextResponse('Not found', { status: 404 });
  const asked = new URL(request.url).searchParams.get('file');
  if (asked && asked !== sheet.drive_file_id) {
    return new NextResponse('The worksheet PDF has changed. Reload the page.', { status: 409 });
  }
  try {
    const drive = await downloadFile(sheet.drive_file_id);
    return new NextResponse(drive.body, {
      headers: {
        'Content-Type': 'application/pdf',
        'Content-Disposition': `inline; filename*=UTF-8''${encodeURIComponent(sheet.file_name ?? `${sheet.homework_code}.pdf`)}`,
        'Cache-Control': 'private, no-store',
      },
    });
  } catch (e) {
    console.error('worksheet pdf download failed:', e);
    const reason = e instanceof Error ? e.message.replace(/^Google Drive download error: /, '') : '';
    return new NextResponse(`Could not open the worksheet from Google Drive.${reason ? ` Google said: ${reason}` : ''}`, { status: 502 });
  }
}
