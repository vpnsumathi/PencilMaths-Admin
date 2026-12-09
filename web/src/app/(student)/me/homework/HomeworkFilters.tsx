'use client';

import { useRouter } from 'next/navigation';
import { useTransition } from 'react';
import styles from '../../student.module.css';
import { homeworkHref, OTHER, type FilterOptions, type Picked } from './filters';

// The Module and Lesson dropdowns on My homework (guide 12 §3.3). Choosing one opens the page with ?module= or
// ?lesson=, so the choice stays when the tab changes and the browser's Back button undoes it.
export function HomeworkFilters({ options, picked, tab }: { options: FilterOptions; picked: Picked; tab: string }) {
  const router = useRouter();
  const [pending, startTransition] = useTransition();
  const go = (next: Picked) => startTransition(() => router.push(homeworkHref(tab, next), { scroll: false }));

  const lessons = options.lessons.filter((c) => !picked.module || c.module === picked.module);
  // With no module chosen, the lessons are grouped under their modules.
  const groups = picked.module ? [{ module: '', lessons }]
    : options.modules.map((m) => ({ module: m.label, lessons: lessons.filter((c) => c.module === m.value) }));

  return (
    <div className={styles.filters} aria-busy={pending}>
      <label>
        Module
        <select value={picked.module ?? ''} disabled={pending} onChange={(e) => go({ module: e.target.value || null, lesson: null })}>
          <option value="">All modules</option>
          {options.modules.map((m) => <option key={m.value} value={m.value}>{m.label}</option>)}
          {options.other && <option value={OTHER}>Other homework</option>}
        </select>
      </label>
      <label>
        Lesson
        <select value={picked.lesson ?? ''} disabled={pending || picked.module === OTHER}
          onChange={(e) => go({ module: picked.module, lesson: e.target.value || null })}>
          <option value="">All lessons</option>
          {groups.map((g) => g.module
            ? <optgroup key={g.module} label={g.module}>{g.lessons.map((c) => <option key={c.value} value={c.value}>{c.label}</option>)}</optgroup>
            : g.lessons.map((c) => <option key={c.value} value={c.value}>{c.label}</option>))}
        </select>
      </label>
      {(picked.module || picked.lesson) && (
        <button type="button" className={styles.clearFilters} disabled={pending} onClick={() => go({ module: null, lesson: null })}>
          Show all
        </button>
      )}
    </div>
  );
}
