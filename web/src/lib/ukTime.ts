// Every "what is the time in the UK" helper, in one place (summer BST and winter GMT alike).
// Showing a time uses the 12-hour clock (ukClock, "4:30 PM"); comparing and sorting use 24-hour (ukTime24, "16:30").
import { clock12 } from './format.ts';

const UK = 'Europe/London';

// Now in UK time: date "2026-11-16", ISO weekday (1 = Monday) and minutes since midnight.
export function ukNow(now = new Date()) {
  const parts = Object.fromEntries(new Intl.DateTimeFormat('en-GB', {
    timeZone: UK, year: 'numeric', month: '2-digit', day: '2-digit', weekday: 'short', hour: '2-digit', minute: '2-digit', hourCycle: 'h23',
  }).formatToParts(now).map((p) => [p.type, p.value]));
  return {
    date: `${parts.year}-${parts.month}-${parts.day}`,
    weekday: ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'].indexOf(parts.weekday) + 1,
    minute: Number(parts.hour) * 60 + Number(parts.minute),
  };
}

// The UK date of a moment, "2026-11-17" (today when no moment is given).
export const ukDate = (value: string | Date = new Date()) => ukNow(new Date(value)).date;

// The UK clock time of a moment, 24-hour "16:30", for sorting and comparing (not for showing).
export const ukTime24 = (value: string | Date) => {
  const m = ukNow(new Date(value)).minute;
  return `${String(Math.floor(m / 60)).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`;
};

// The UK clock time of a moment, "4:30 PM", for showing.
export const ukClock = (value: string | Date | null | undefined) => (value ? clock12(ukTime24(value)) : '');

// A UK date and time ("2026-11-16", "16:00") as a moment.
export function ukMoment(date: string, time: string) {
  const [y, m, d] = date.split('-').map(Number);
  const guess = Date.UTC(y, m - 1, d, Number(time.slice(0, 2)), Number(time.slice(3, 5)));
  // How far UK time is ahead of UTC at a moment, in minutes (0 or 60).
  const ahead = (at: number) => {
    const n = ukNow(new Date(at));
    const [ny, nm, nd] = n.date.split('-').map(Number);
    return (Date.UTC(ny, nm - 1, nd, Math.floor(n.minute / 60), n.minute % 60) - Math.floor(at / 60_000) * 60_000) / 60_000;
  };
  const first = guess - ahead(guess) * 60_000;
  return new Date(guess - ahead(first) * 60_000);
}
