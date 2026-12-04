'use client';

import { useRouter } from 'next/navigation';
import { useEffect } from 'react';

// The one poller: reloads the page's data every `seconds` while `active` and the page is on screen (never in a
// hidden tab), and straight away when the person comes back to the tab. It never refreshes while a text box has
// something typed in it. `refresh` lets a caller wrap the reload (the Class Schedule shows "Updating…").
export function useAutoRefresh({ active = true, seconds = 30, refresh }: { active?: boolean; seconds?: number; refresh?: () => void } = {}) {
  const router = useRouter();
  useEffect(() => {
    if (!active) return;
    const tick = () => {
      const typing = document.activeElement instanceof HTMLTextAreaElement && document.activeElement.value !== '';
      if (document.visibilityState === 'visible' && !typing) { if (refresh) refresh(); else router.refresh(); }
    };
    const timer = setInterval(tick, seconds * 1000);
    const onShow = () => { if (document.visibilityState === 'visible') tick(); };
    document.addEventListener('visibilitychange', onShow);
    return () => { clearInterval(timer); document.removeEventListener('visibilitychange', onShow); };
  }, [active, seconds, refresh, router]);
}

// For pages that only need the reload (Messages).
export function AutoRefresh({ seconds = 30 }: { seconds?: number }) {
  useAutoRefresh({ seconds });
  return null;
}
