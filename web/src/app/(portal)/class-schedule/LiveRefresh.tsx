'use client';

import { useRouter } from 'next/navigation';
import { useCallback, useEffect, useState, useTransition } from 'react';
import { useAutoRefresh } from '@/components/AutoRefresh';
import ui from '@/components/ui.module.css';
import { ukClock } from '@/lib/ukTime';

// The Class Schedule's "Updated 4:02 PM" line: reloads every 30 seconds while a class is on (useAutoRefresh), and
// the Refresh button does it straight away.
export function LiveRefresh({ active, updatedAt }: { active: boolean; updatedAt: string }) {
  const router = useRouter();
  const [pending, start] = useTransition();
  const [clock, setClock] = useState('');
  const refresh = useCallback(() => start(() => router.refresh()), [router]);

  useEffect(() => {
    setClock(ukClock(updatedAt));
  }, [updatedAt]);

  useAutoRefresh({ active, refresh });

  return (
    <span className={ui.stamp} aria-live="polite">
      {pending ? 'Updating…' : clock && `Updated ${clock}`}
      {active ? ' · updates every 30 seconds' : ''}{' '}
      <button type="button" className={ui.button} onClick={refresh} disabled={pending}>Refresh</button>
    </span>
  );
}
