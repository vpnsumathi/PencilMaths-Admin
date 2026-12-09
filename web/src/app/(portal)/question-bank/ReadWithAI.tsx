'use client';

import { useFormStatus } from 'react-dom';
import ui from '@/components/ui.module.css';
import { readWithAI } from './actions';

function Button({ label }: { label: string }) {
  const { pending } = useFormStatus();
  return <button className={ui.highlightButton} disabled={pending}>{pending ? 'Reading the PDF… (up to 2 minutes)' : label}</button>;
}

// The "Read with AI" button. When the draft already has questions, the reviewer must tick "Replace the draft",
// because the AI's list replaces the whole draft (questions edited by hand would be lost).
export function ReadWithAI({ homeworkId, draftQuestions }: { homeworkId: string; draftQuestions: number }) {
  return (
    <form action={readWithAI} className={ui.formActions}>
      <input type="hidden" name="homework_id" value={homeworkId} />
      {draftQuestions > 0 && (
        <label className={ui.check}>
          <input type="checkbox" name="replace" value="yes" required /> Replace the draft&apos;s {draftQuestions} questions
        </label>
      )}
      <Button label={draftQuestions > 0 ? 'Read with AI again' : 'Read with AI'} />
    </form>
  );
}
