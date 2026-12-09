import 'server-only';
import { markingSwitch } from '@/lib/ai/markHandin';
import type { MarkLine, Verdict } from '@/lib/ai/marking';
import type { createClient } from '@/lib/supabase/server';

// What the marking page's AI check panel shows (Help/AI/12-ai-marking.md): the newest AI run for this student's
// homework and the lines the teacher saved before, read with the teacher's own login (the database rules decide).

export type PanelLine = {
  position: number; label: string; verdict: Verdict; marks: number | null; max_marks: number;
  comment: string; wrote: string; shown: boolean;
};
export type AiPanelData = {
  canRun: boolean;
  offReason: string | null;
  maxMark: number | null;
  check: null | {
    id: string; runNo: number; state: 'running' | 'stopped' | 'done' | 'failed'; startedAt: string; auto: boolean;
    error: string | null; problem: string; notes: string[]; lines: PanelLine[]; newFiles: boolean;
  };
  saved: null | { checkId: string | null; released: boolean; lines: PanelLine[] };
};

type Supabase = Awaited<ReturnType<typeof createClient>>;
type CheckRow = {
  id: string; run_no: number; status: string; started_at: string; locked_until: string | null; started_by: string | null;
  error: string | null; file_ids: string[];
  result: { lines?: MarkLine[]; notes?: string[]; problem?: string } | null;
};
// The AI marking script hasn't been run on this database yet: no panel.
const NOT_SET_UP = new Set(['42P01', 'PGRST205', 'PGRST200', '42703']);

export async function loadAiPanel(supabase: Supabase, sheetId: string, studentId: string, fileIds: string[], maxMark: number | null): Promise<AiPanelData | null> {
  const power = markingSwitch();
  const [checks, saved] = await Promise.all([
    supabase.from('homework_ai_checks')
      .select('id, run_no, status, started_at, locked_until, started_by, error, file_ids, result')
      .eq('sheet_id', sheetId).eq('student_id', studentId).order('run_no', { ascending: false }).limit(1),
    supabase.from('homework_question_results')
      .select('position, label, verdict, marks, max_marks, comment, shown, check_id, released_at')
      .eq('sheet_id', sheetId).eq('student_id', studentId).order('position'),
  ]);
  const error = checks.error ?? saved.error;
  if (error) {
    if (!NOT_SET_UP.has(error.code ?? '')) console.error('AI check panel failed:', error.message);
    return null;
  }
  const c = (checks.data?.[0] ?? null) as CheckRow | null;
  const rows = saved.data ?? [];
  if (!power.on && !c && rows.length === 0) return null;

  const aiLines = c?.result?.lines ?? [];
  const wrote = new Map(aiLines.map((l) => [l.position, l.wrote ?? '']));
  const running = c?.status === 'running';
  return {
    canRun: power.on,
    offReason: power.on ? null : power.reason,
    maxMark,
    check: c && {
      id: c.id,
      runNo: c.run_no,
      state: running ? (c.locked_until && Date.parse(c.locked_until) > Date.now() ? 'running' : 'stopped')
        : c.status === 'failed' ? 'failed' : 'done',
      startedAt: c.started_at,
      auto: c.started_by === null,
      error: c.error,
      problem: c.result?.problem ?? '',
      notes: c.result?.notes ?? [],
      lines: aiLines.map((l) => ({
        position: l.position, label: l.label, verdict: l.verdict, marks: l.marks, max_marks: l.max_marks,
        comment: l.comment ?? '', wrote: l.wrote ?? '', shown: true,
      })),
      newFiles: fileIds.length !== c.file_ids.length || fileIds.some((id) => !c.file_ids.includes(id)),
    },
    saved: rows.length ? {
      checkId: rows[0].check_id,
      released: rows.every((r) => r.released_at !== null),
      lines: rows.map((r) => ({
        position: r.position, label: r.label, verdict: r.verdict as Verdict, marks: r.marks === null ? null : Number(r.marks),
        max_marks: r.max_marks ?? 1, comment: r.comment ?? '', shown: r.shown,
        wrote: r.check_id === c?.id ? wrote.get(r.position) ?? '' : '',
      })),
    } : null,
  };
}
