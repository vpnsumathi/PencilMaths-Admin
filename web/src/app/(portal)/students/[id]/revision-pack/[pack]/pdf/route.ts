import { NextResponse } from 'next/server';
import { getViewer } from '@/lib/auth';
import { UUID } from '@/lib/options';
import { canMakePacks } from '@/lib/revisionPack/access';
import { buildRevisionPackPdf } from '@/lib/revisionPack/pdf';
import { loadPack, packFileName } from '@/lib/revisionPack/packs';
import { createClient } from '@/lib/supabase/server';

// Download PDF for a saved revision pack (Help/AI/08-revision-packs.md). Made fresh from the copy of the questions
// kept with the pack, so it works without Drive. The database rules decide who may see the pack.
export async function GET(_request: Request, { params }: { params: Promise<{ id: string; pack: string }> }) {
  const { id, pack } = await params;
  if (!UUID.test(id) || !UUID.test(pack) || !(await getViewer()) || !(await canMakePacks())) return new NextResponse('Not found', { status: 404 });
  const loaded = await loadPack(await createClient(), pack, id);
  if (!loaded) return new NextResponse('Not found', { status: 404 });
  const bytes = await buildRevisionPackPdf(loaded.info);
  return new NextResponse(bytes as BodyInit, {
    headers: {
      'Content-Type': 'application/pdf',
      'Content-Disposition': `attachment; filename*=UTF-8''${encodeURIComponent(packFileName(loaded.info, loaded.pack))}`,
      'Cache-Control': 'private, no-store',
    },
  });
}
