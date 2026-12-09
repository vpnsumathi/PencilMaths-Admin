// My homework: the Module and Lesson filters above the Assigned, Submitted and Corrected lists (guide 12 §3.3).
// Modules and lessons come from the Lesson library (my_homework_lessons). Homework that is not from the Lesson
// library is "Other homework". Pure functions, so they can be unit tested (filters.test.ts).

export type HomeworkLesson = {
  sheet_id: string; subject: string; module: string; lesson_code: string; lesson: string; term: number; position: number;
};
export type Choice = { value: string; label: string };
export type LessonChoice = Choice & { module: string };
export type FilterOptions = { modules: Choice[]; lessons: LessonChoice[]; other: boolean };
export type Picked = { module: string | null; lesson: string | null };

export const OTHER = 'other';

// The module a lesson belongs to. With homework in more than one subject the subject is part of it
// ("Maths · Number"), so two subjects' modules with the same name stay apart.
function moduleOf(l: HomeworkLesson, subjects: number) {
  return subjects > 1 ? `${l.subject} · ${l.module}` : l.module;
}

// What the two dropdowns offer, from the homework on the page (all three tabs, so the choices do not change with
// the tab). Lessons are in Lesson library order; modules in the order of their first lesson.
export function makeFilter(sheetIds: string[], lessons: HomeworkLesson[], asked: { module?: string; lesson?: string }) {
  const bySheet = new Map(lessons.map((l) => [l.sheet_id, l]));
  const used = sheetIds.map((id) => bySheet.get(id)).filter((l): l is HomeworkLesson => !!l)
    .sort((a, b) => a.subject.localeCompare(b.subject) || a.term - b.term || a.position - b.position);
  const subjects = new Set(used.map((l) => l.subject)).size;

  const modules: Choice[] = [];
  const lessonChoices: LessonChoice[] = [];
  for (const l of used) {
    const key = moduleOf(l, subjects);
    if (!modules.some((m) => m.value === key)) modules.push({ value: key, label: key });
    if (!lessonChoices.some((c) => c.value === l.lesson_code)) lessonChoices.push({ value: l.lesson_code, label: l.lesson, module: key });
  }
  // Two lessons with the same name (different year groups) show their codes too.
  const names = new Map<string, number>();
  for (const c of lessonChoices) names.set(c.label, (names.get(c.label) ?? 0) + 1);
  for (const c of lessonChoices) if (names.get(c.label)! > 1) c.label = `${c.label} (${c.value})`;
  const options: FilterOptions = { modules, lessons: lessonChoices, other: sheetIds.some((id) => !bySheet.has(id)) };

  // Only choices on offer count (a link from another child's page, or an old link, shows everything instead).
  const lesson = lessonChoices.find((c) => c.value === asked.lesson);
  let chosen = asked.module === OTHER && options.other ? OTHER
    : modules.some((m) => m.value === asked.module) ? asked.module! : null;
  if (chosen === OTHER && lesson) chosen = null;
  const picked: Picked = lesson && (!chosen || lesson.module === chosen)
    ? { module: lesson.module, lesson: lesson.value }
    : { module: chosen, lesson: null };

  const keep = (sheetId: string) => {
    const l = bySheet.get(sheetId);
    if (picked.lesson) return l?.lesson_code === picked.lesson;
    if (picked.module === OTHER) return !l;
    if (picked.module) return !!l && moduleOf(l, subjects) === picked.module;
    return true;
  };
  return { options, picked, keep };
}

// The page's address for a tab and filter, leaving out what is the default.
export function homeworkHref(tab: string, picked: Picked) {
  const q = new URLSearchParams();
  if (tab !== 'todo') q.set('tab', tab);
  if (picked.module) q.set('module', picked.module);
  if (picked.lesson) q.set('lesson', picked.lesson);
  const s = q.toString();
  return s ? `/me/homework?${s}` : '/me/homework';
}
