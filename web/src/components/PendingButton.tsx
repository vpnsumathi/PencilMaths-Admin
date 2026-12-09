'use client';

import { useFormStatus } from 'react-dom';

// A submit button that greys out while its form is being sent, so a second press can't send it twice (for slow
// actions: making a PDF, saving to Drive, asking the AI). Put it inside the <form>.
export function PendingButton({ className, pendingText, children }: { className?: string; pendingText: string; children: React.ReactNode }) {
  const { pending } = useFormStatus();
  return (
    <button type="submit" className={className} disabled={pending} aria-busy={pending}>
      {pending ? pendingText : children}
    </button>
  );
}
