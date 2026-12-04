// Read every row of a list, 1,000 at a time (audit R3, guide 32).
// Supabase sends at most 1,000 rows per request (its "Max rows" setting) and silently drops the rest, so a
// list that can grow past that (a batch's hand-ins, all students, old enquiries) is read in pages until a page
// comes back short. PAGE_ROWS must not be more than the project's Max rows setting (1,000 is Supabase's default).
// The query must be ordered by something unique (add .order('id') last) so no row is skipped or read twice.

export const PAGE_ROWS = 1000;
export const MAX_ROWS = 20_000;

type Page<T> = PromiseLike<{ data: T[] | null; error: { message: string } | null }>;

export type AllRows<T> = { data: T[]; error: { message: string } | null; truncated: boolean };

// page(from, to) builds a fresh query each time and ends with .range(from, to).
export async function fetchAll<T>(page: (from: number, to: number) => Page<T>, maxRows: number = MAX_ROWS): Promise<AllRows<T>> {
  const rows: T[] = [];
  for (let from = 0; from < maxRows; from += PAGE_ROWS) {
    const { data, error } = await page(from, from + PAGE_ROWS - 1);
    if (error) return { data: rows, error, truncated: false };
    const got = data ?? [];
    rows.push(...got);
    if (got.length < PAGE_ROWS) return { data: rows, error: null, truncated: false };
  }
  return { data: rows, error: null, truncated: true };
}
