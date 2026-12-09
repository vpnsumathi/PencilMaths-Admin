import Link from 'next/link';
import { Section } from '@/components/Section';
import ui from '@/components/ui.module.css';
import { termStart } from '@/lib/attendanceReport';
import { KIND_LABEL, NOT_READY, shortWhen, type ListResult } from '@/lib/extraClasses';
import { createClient } from '@/lib/supabase/server';
import { ExtraStatusPill, Result } from '../extra-classes/bits';
import styles from '../extra-classes/extra.module.css';
import { ukClock, ukDate } from '@/lib/ukTime';

// The student page's Extra classes card (guide 24), under the Attendance card. It stays the same size however many
// there are: the next 3, the last 5 taken with this student's result, and this term's counts. Staff can book from
// it; a teacher sees only the extra classes they teach (the database decides).
export async function ExtraClassesCard({ studentId, staff }: { studentId: string; staff: boolean }) {
  const supabase = await createClient();
  const { data, error } = await supabase.rpc('extra_class_list', { p: { student: studentId, page_size: 500 } });
  if (error) console.error('Extra classes card:', error.message);
  // A section that starts closed (since 8 Dec 2026). Staff's Create buttons are at the top inside it.
  const title = staff ? 'Extra classes' : 'Extra classes · yours';
  const buttons = staff && (
    <div className={ui.formActions} style={{ marginBottom: 8 }}>
      <Link href={`/extra-classes/new?student=${studentId}&recorded=1`} className={ui.button}>Record a past one</Link>
      <Link href={`/extra-classes/new?student=${studentId}`} className={ui.primaryButton}>Create extra class</Link>
    </div>
  );
  if (error) {
    return (
      <Section id="extra-classes" title={title} summary="Could not load">
        {buttons}
        <p className={ui.empty}>{error.code === 'PGRST202' ? NOT_READY : 'The extra classes could not be loaded.'}</p>
      </Section>
    );
  }

  const list = data as ListResult;
  const now = Date.now();
  const mine = (r: ListResult['rows'][number]) => r.students.find((s) => s.id === studentId);
  const upcoming = list.rows.filter((r) => r.status === 'upcoming' || r.status === 'live').slice(0, 3);
  const taken = list.rows.filter((r) => r.status !== 'cancelled' && new Date(r.ends_at).getTime() < now).slice(0, 5);
  const term = termStart(ukDate());
  const inTerm = list.rows.filter((r) => ukDate(r.starts_at) >= term);
  const termTaken = inTerm.filter((r) => r.status !== 'cancelled' && new Date(r.ends_at).getTime() < now);
  const termAbsent = termTaken.filter((r) => mine(r)?.mark === 'absent').length;
  const termCancelled = inTerm.filter((r) => r.status === 'cancelled').length;

  const summary = list.total === 0
    ? 'None yet'
    : [upcoming.length ? `${upcoming.length} coming up` : 'None coming up', `${termTaken.length} taken this term`].join(' · ');

  return (
    <Section id="extra-classes" title={title} summary={summary}>
      {buttons}
      {list.total === 0 ? (
        <p className={ui.empty} style={{ margin: 0 }}>No extra classes yet.</p>
      ) : (
        <>
          <p className={styles.miniTitle}>Upcoming</p>
          {upcoming.length === 0 ? <p className={ui.muted} style={{ margin: 0, fontSize: 14 }}>None coming up.</p> : (
            <ul className={styles.mini}>
              {upcoming.map((r) => (
                <li key={r.id}>
                  <span><Link href={`/extra-classes/${r.id}`} className={ui.link}>{shortWhen(r.starts_at)}–{ukClock(r.ends_at)}</Link> · {r.subject} · {KIND_LABEL[r.kind]}{staff ? ` · ${r.teacher}` : ''}</span>
                  <ExtraStatusPill status={r.status} />
                </li>
              ))}
            </ul>
          )}
          <p className={styles.miniTitle}>Taken</p>
          {taken.length === 0 ? <p className={ui.muted} style={{ margin: 0, fontSize: 14 }}>None yet.</p> : (
            <ul className={styles.mini}>
              {taken.map((r) => {
                const me = mine(r);
                return (
                  <li key={r.id}>
                    <span><Link href={`/extra-classes/${r.id}`} className={ui.link}>{shortWhen(r.starts_at)}</Link> · {r.subject} · {KIND_LABEL[r.kind]}{staff ? ` · ${r.teacher}` : ''}</span>
                    <Result mark={me?.mark ?? null} source={me?.mark_source ?? null} />
                  </li>
                );
              })}
            </ul>
          )}
          <div className={styles.foot}>
            <span className={ui.muted}>
              This term: {termTaken.length} taken · {termAbsent} absent · {termCancelled} cancelled. Not part of the weekly attendance figure.
            </span>
            <Link href={`/extra-classes?student=${studentId}&range=all`} className={ui.link}>See all {list.total} in Extra classes →</Link>
          </div>
        </>
      )}
    </Section>
  );
}
