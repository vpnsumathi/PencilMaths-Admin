'use client';

import { useFormStatus } from 'react-dom';
import ui from '@/components/ui.module.css';
import { buildWithAI } from './actions';

function Button() {
  const { pending } = useFormStatus();
  return <button className={ui.highlightButton} disabled={pending}>{pending ? 'Writing questions… (up to 2 minutes)' : 'Build with AI'}</button>;
}

// "Build with AI" (Help/AI/09-build-with-ai.md): the AI writes new practice questions like this worksheet's, into the
// Extra practice (AI) draft. Nothing is approved until a person checks them.
export function BuildWithAI({ homeworkId, options }: { homeworkId: string; options: number[] }) {
  return (
    <form action={buildWithAI} className={ui.formActions}>
      <input type="hidden" name="homework_id" value={homeworkId} />
      <label>
        New questions{' '}
        <select name="count" defaultValue={String(options.includes(5) ? 5 : options[0])} className={ui.select}>
          {options.map((n) => <option key={n} value={n}>{n}</option>)}
        </select>
      </label>
      <Button />
    </form>
  );
}
