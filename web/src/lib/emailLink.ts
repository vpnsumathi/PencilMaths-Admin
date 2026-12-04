// Did this sign-in come from an email link (invite or "Forgot password") in the last hour? (audit R5, guide 32)
// Supabase lists how the session was signed in, with the time, in the token's `amr` claim. A link sign-in
// may choose a password without the old one (an invited person has none; a reset is for a forgotten one).
// A normal password sign-in must type the current password first, so a phone or laptop left signed in
// can't be used to take the account over.

export const LINK_METHODS = ['recovery', 'invite', 'otp', 'magiclink', 'email/signup'] as const;
export const LINK_MINUTES = 60;

type Amr = { method?: unknown; timestamp?: unknown };

export function signedInByEmailLink(amr: unknown, nowSeconds: number = Math.floor(Date.now() / 1000)): boolean {
  if (!Array.isArray(amr)) return false;
  return amr.some((entry: Amr) =>
    typeof entry?.method === 'string'
    && (LINK_METHODS as readonly string[]).includes(entry.method)
    && typeof entry.timestamp === 'number'
    && entry.timestamp <= nowSeconds + 60
    && nowSeconds - entry.timestamp <= LINK_MINUTES * 60);
}
