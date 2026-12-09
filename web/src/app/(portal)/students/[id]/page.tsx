import Link from 'next/link';
import { notFound } from 'next/navigation';
import { Suspense } from 'react';
import { Alerts } from '@/components/Alerts';
import { Section } from '@/components/Section';
import { SectionNav, type SectionLink } from '@/components/SectionNav';
import { StatusBadge } from '@/components/StatusBadge';
import ui from '@/components/ui.module.css';
import { isTeacher } from '@/lib/auth';
import { rangeDates, type StudentAttendance } from '@/lib/attendanceReport';
import { formatPercent } from '@/lib/format';
import { STUDENT_STATUSES, UUID, yearLabel } from '@/lib/options';
import { createClient } from '@/lib/supabase/server';
import { createDriveFolder } from '../actions';
import { AttendanceCard, cardPeriod, type CardPeriod } from '../AttendanceCard';
import { ExtraClassesCard } from '../ExtraClassesCard';
import { HandInLink } from '../HandInLink';
import { MessagesCard } from '../MessagesCard';
import { PortalAccess } from '../PortalAccess';
import { PracticeAreasCard } from '../PracticeAreasCard';
import { StudentNotesCard } from '../StudentNotesCard';
import { loadStudentFormOptions, StudentForm, type Enrolment, type Guardian, type Student } from '../StudentForm';

export const metadata = { title: 'Student' };

type Props = {
  params: Promise<{ id: string }>;
  searchParams: Promise<{ ok?: string; error?: string; att?: string }>;
};

export default async function StudentPage({ params, searchParams }: Props) {
  const { id } = await params;
  const { ok, error: problem, att } = await searchParams;
  const period = cardPeriod(att);
  if (!UUID.test(id)) notFound();

  const supabase = await createClient();
  // Teachers only get students in their own batches back (database rules), so anyone else is "not found".
  const { data: found } = await supabase
    .from('students')
    .select('id, code, family_id, first_name, last_name, year_group, school, status, start_date, auth_user_id')
    .eq('id', id)
    .maybeSingle();
  if (!found) notFound();
  if (await isTeacher()) return <TeacherView student={found} period={period} />;

  // Date of birth and the secret hand-in code are only readable by staff, through student_private.
  const { data: extra } = await supabase.rpc('student_private', { p_student: id });
  const student = { ...found, date_of_birth: extra?.date_of_birth ?? null, handin_code: extra?.handin_code ?? '' };

  const [{ data: guardian }, { data: enrolments }, { data: folder }, { data: stats }, options, attendance] = await Promise.all([
    student.family_id
      ? supabase
          .from('guardians')
          .select('full_name, relationship, phone, email')
          .eq('family_id', student.family_id)
          .eq('is_primary', true)
          .maybeSingle()
      : Promise.resolve({ data: null }),
    supabase.from('enrolments').select('id, subject_id, teacher_id, batch_id').eq('student_id', id).is('ended_on', null),
    supabase.from('file_links').select('url, provider').eq('student_id', id).eq('owner_type', 'student_folder').maybeSingle(),
    supabase.from('student_stats').select('attendance_pct, homework_pct').eq('student_id', id).maybeSingle(),
    loadStudentFormOptions(),
    // The Attendance card, over the chosen period (12 weeks unless the card's buttons chose another).
    loadAttendance(id, period),
  ]);

  // The student's own details come first and start open (since 9 Dec 2026); every other section starts closed, so the
  // page opens short: press a section, use the bar under the title, or Expand all. Each section remembers being opened
  // or closed for the rest of the visit.
  const sections: SectionLink[] = [
    { id: 'details', label: 'Student' },
    { id: 'guardian', label: 'Parent or guardian' },
    { id: 'subjects', label: 'Subjects' },
    { id: 'folder', label: 'Folder' },
    ...(student.status !== 'left' ? [{ id: 'homework-link', label: 'Homework link' }] : []),
    ...(student.status !== 'left' || student.auth_user_id ? [{ id: 'login', label: 'Login' }] : []),
    { id: 'attendance', label: 'Attendance' },
    { id: 'extra-classes', label: 'Extra classes' },
    { id: 'notes', label: 'Notes' },
    { id: 'practice', label: 'Areas to practise' },
    { id: 'messages', label: 'Messages' },
  ];

  return (
    <>
      <Link href="/students" className={ui.back}>← All students</Link>
      <div className={ui.header}>
        <div>
          <h1 className={ui.title}>{student.first_name} {student.last_name}</h1>
          <p className={ui.subtitle}>
            {student.code} · {yearLabel(student.year_group)} · Attendance {formatPercent(stats?.attendance_pct)} · Homework{' '}
            {formatPercent(stats?.homework_pct)} (last 28 days)
          </p>
        </div>
        <div className={ui.formActions}>
          <Link href={`/homework-tracker?student=${student.id}`} className={ui.secondaryButton}>Homework Tracker</Link>
          <StatusBadge status={student.status} label={STUDENT_STATUSES[student.status] ?? student.status} />
        </div>
      </div>
      <Alerts ok={ok} problem={problem} />
      <SectionNav links={sections} />
      <div style={{ maxWidth: 900 }}>
      {/* Kept open: it asks for something to be done. */}
      {folder?.provider !== 'google_drive' && (
        <form action={createDriveFolder} className={ui.card} style={{ marginBottom: 16, maxWidth: 900 }}>
          <input type="hidden" name="id" value={student.id} />
          <p style={{ margin: '0 0 12px' }}>This student has no Google Drive folder yet.</p>
          <button className={ui.primaryButton}>Create Drive folder</button>
        </form>
      )}
      {/* The student's details, parent, subjects and folder (one form, Save changes under it): first, Student open. */}
      <StudentForm
        student={student as Student}
        guardian={guardian as Guardian | null}
        enrolments={(enrolments ?? []) as Enrolment[]}
        folder={folder}
        options={options}
      />
      {student.status !== 'left' && (
        <HandInLink
          studentId={student.id}
          firstName={student.first_name}
          url={`${process.env.NEXT_PUBLIC_SITE_URL}/h/${student.handin_code}`}
          hasFolder={folder?.provider === 'google_drive'}
        />
      )}
      {(student.status !== 'left' || student.auth_user_id) && (
        <PortalAccess studentId={student.id} authUserId={student.auth_user_id} suggestedEmail={guardian?.email ?? null} />
      )}
      <AttendanceCard studentId={student.id} period={period} {...attendance} />
      {/* Extra classes (guide 24): loads on its own, so the rest of the page never waits for it. */}
      <Suspense fallback={null}>
        <ExtraClassesCard studentId={student.id} staff />
      </Suspense>
      {/* Class notes and documents for this student (guide 22 §9): loads on its own too. */}
      <Suspense fallback={null}>
        <StudentNotesCard studentId={student.id} firstName={student.first_name} teacher={false} />
      </Suspense>
      {/* Possible areas to practise (AI plan Part 3, Help/AI/07): loads on its own too. */}
      <Suspense fallback={null}>
        <PracticeAreasCard studentId={student.id} firstName={student.first_name} />
      </Suspense>
      {/* Messages with this student (guide 29), staff only: loads on its own too. */}
      <Suspense fallback={null}>
        <MessagesCard studentId={student.id} firstName={student.first_name} />
      </Suspense>
      </div>
    </>
  );
}

// The Attendance card's numbers (student_attendance). notReady until 20261113000001_attendance_report.sql has run.
async function loadAttendance(studentId: string, period: CardPeriod) {
  const supabase = await createClient();
  const p_from = period === 'all' ? null : rangeDates(period).from;
  const { data, error } = await supabase.rpc('student_attendance', { p_student: studentId, p_from });
  if (error) console.error('student_attendance:', error.message);
  return { data: (data as StudentAttendance | null) ?? null, notReady: error?.code === 'PGRST202' };
}

type Basic = { id: string; code: string; first_name: string; last_name: string; year_group: number; school: string | null; status: string };

// What a teacher sees: the student and their classes with this teacher. No parent details, logins,
// hand-in link or Drive folder, and nothing to edit.
async function TeacherView({ student, period }: { student: Basic; period: CardPeriod }) {
  const supabase = await createClient();
  const [{ data: enrolments }, { data: stats }, attendance] = await Promise.all([
    // Only enrolments in the teacher's own batches come back.
    supabase.from('enrolments').select('id, batch_id, subjects(name), batches(code, year_group)').eq('student_id', student.id).is('ended_on', null),
    supabase.from('student_stats').select('attendance_pct, homework_pct').eq('student_id', student.id).maybeSingle(),
    // Only attendance in the teacher's own classes comes back (the database decides).
    loadAttendance(student.id, period),
  ]);
  type Row = { id: string; batch_id: string; subjects: { name: string } | null; batches: { code: string; year_group: number } | null };
  const classes = (enrolments ?? []) as unknown as Row[];
  // Every section starts closed, as on the staff view.
  const sections: SectionLink[] = [
    { id: 'attendance', label: 'Attendance' },
    { id: 'extra-classes', label: 'Extra classes' },
    { id: 'notes', label: 'Notes' },
    { id: 'practice', label: 'Areas to practise' },
    { id: 'classes', label: 'Classes with you' },
  ];

  return (
    <>
      <Link href="/students" className={ui.back}>← My students</Link>
      <div className={ui.header}>
        <div>
          <h1 className={ui.title}>{student.first_name} {student.last_name}</h1>
          <p className={ui.subtitle}>
            {student.code} · {yearLabel(student.year_group)}{student.school ? ` · ${student.school}` : ''} · Attendance{' '}
            {formatPercent(stats?.attendance_pct)} · Homework {formatPercent(stats?.homework_pct)} (last 28 days, your classes)
          </p>
        </div>
        <div className={ui.formActions}>
          {/* Their homework in your batches only (the database decides). */}
          <Link href={`/homework-tracker?student=${student.id}`} className={ui.secondaryButton}>Homework Tracker</Link>
          <StatusBadge status={student.status} label={STUDENT_STATUSES[student.status] ?? student.status} />
        </div>
      </div>
      <SectionNav links={sections} />
      <div style={{ maxWidth: 900 }}>
      <AttendanceCard studentId={student.id} period={period} {...attendance} note="your classes" />
      <Suspense fallback={null}>
        <ExtraClassesCard studentId={student.id} staff={false} />
      </Suspense>
      <Suspense fallback={null}>
        <StudentNotesCard studentId={student.id} firstName={student.first_name} teacher />
      </Suspense>
      {/* Possible areas to practise (AI plan Part 3, Help/AI/07): only homework in the teacher's own batches counts. */}
      <Suspense fallback={null}>
        <PracticeAreasCard studentId={student.id} firstName={student.first_name} />
      </Suspense>
      <Section id="classes" title="Classes with you" summary={classes.map((e) => e.batches?.code ?? 'Batch').join(', ') || 'None'}>
        <ul className={ui.list}>
          {classes.map((e) => (
            <li key={e.id}>
              <Link href={`/batches/${e.batch_id}`} className={ui.link}>{e.batches?.code ?? 'Batch'}</Link>
              <span className={ui.muted}>{e.subjects?.name} · {yearLabel(e.batches?.year_group)}</span>
            </li>
          ))}
        </ul>
        <p className={ui.hint}>Homework, submissions and corrections are on the batch page.</p>
      </Section>
      </div>
    </>
  );
}
