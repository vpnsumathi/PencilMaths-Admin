import { NextResponse } from 'next/server';
import { UUID } from '@/lib/options';
import { buildRevisionPackPdf } from '@/lib/revisionPack/pdf';
import { myPackInfo, type MyPack } from '@/lib/revisionPack/packs';
import { createClient } from '@/lib/supabase/server';

// The student's download of one revision pack (Help/AI/08-revision-packs.md, section 9): the questions, or with
// ?part=answers the answer page, which is refused until staff have pressed "Show answers to student".
// my_revision_pack only returns the signed-in student's own pack, and leaves the answers out until they are shown,
// so nothing here can hand out another student's pack or early answers. Made fresh from the database (no Drive).
export async function GET(request: Request, { params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const part = new URL(request.url).searchParams.get('part') === 'answers' ? 'answers' : 'questions';
  if (!UUID.test(id)) return new NextResponse('Not found', { status: 404 });
  const supabase = await createClient();
  const [{ data, error }, { data: tips }] = await Promise.all([
    supabase.rpc('my_revision_pack', { p_pack: id }),
    supabase.rpc('my_revision_pack_tips', { p_pack: id }), // approved tips only; an error (script not run) = no tips
  ]);
  if (error) console.error('my_revision_pack failed:', error.message);
  const pack = data as MyPack | null;
  if (!pack) return new NextResponse('Not found', { status: 404 });
  if (part === 'answers' && !pack.answers_shown) return new NextResponse('The answers are not ready yet.', { status: 403 });

  const bytes = await buildRevisionPackPdf(myPackInfo(pack, part, (tips ?? []) as { area_no: number; tip: string }[]));
  const name = `${pack.title}${part === 'answers' ? ' - answers' : ''}.pdf`.replace(/[\\/:*?"<>|]+/g, '-');
  return new NextResponse(bytes as BodyInit, {
    headers: {
      'Content-Type': 'application/pdf',
      'Content-Disposition': `attachment; filename*=UTF-8''${encodeURIComponent(name)}`,
      'Cache-Control': 'private, no-store',
    },
  });
}
