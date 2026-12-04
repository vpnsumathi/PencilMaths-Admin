'use server';

import { redirect } from 'next/navigation';
import { createClient } from '@/lib/supabase/server';
import { signedInByEmailLink } from '@/lib/emailLink';

const back = (message: string): never => redirect(`/reset-password?error=${encodeURIComponent(message)}`);

// Choose a new password. Straight after an invite or "Forgot password" link (in the last hour) no old password
// is needed; otherwise the current password is checked first (audit R5), the same as /me/password.
export async function updatePassword(form: FormData) {
  const current = String(form.get('current') ?? '');
  const password = String(form.get('password') ?? '');
  const confirm = String(form.get('confirm') ?? '');
  if (password.length < 8) back('Use at least 8 characters.');
  if (password !== confirm) back('The passwords do not match.');

  const supabase = await createClient();
  const { data: { user } } = await supabase.auth.getUser();
  if (!user?.email) redirect('/login');

  const { data } = await supabase.auth.getClaims();
  if (!signedInByEmailLink(data?.claims?.amr)) {
    if (!current) back('Enter your current password.');
    if (current === password) back('The new password must be different from the current one.');
    const { error: wrong } = await supabase.auth.signInWithPassword({ email: user.email, password: current });
    if (wrong) back('Your current password is not right. Forgotten it? Sign out below and use Forgot password.');
  }

  const { error } = await supabase.auth.updateUser({ password });
  if (error) {
    console.error('updatePassword failed:', error.message);
    back('Could not save the password. Request a new link.');
  }
  redirect('/');
}
