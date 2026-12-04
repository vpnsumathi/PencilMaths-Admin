import Image from 'next/image';
import { redirect } from 'next/navigation';
import styles from '@/components/AuthCard.module.css';
import { FocusMessage } from '@/components/FocusMessage';
import { createClient } from '@/lib/supabase/server';
import { signedInByEmailLink } from '@/lib/emailLink';
import { signOut } from '@/app/actions';
import { updatePassword } from './actions';

export const metadata = { title: 'Choose your password' };

// Reached from an invite or reset email (via /auth/accept), so the user is already signed in here.
// Anyone who signed in another way (or used the link more than an hour ago) must also type the current password.
export default async function ResetPassword({ searchParams }: { searchParams: Promise<{ error?: string }> }) {
  const supabase = await createClient();
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) redirect('/login');
  const { data } = await supabase.auth.getClaims();
  const fromLink = signedInByEmailLink(data?.claims?.amr);
  const { error } = await searchParams;

  return (
    <main className={styles.page}>
      <section className={styles.card}>
        {/* Logo file: web/public/logo.png (a copy is kept in the Logo folder at the top of the project). */}
        <Image src="/logo.png" alt="PencilMaths" width={181} height={60} priority className={styles.logo} />
        <h1 className={styles.title}>Choose your password</h1>
        <p className={styles.subtitle}>
          For {user.email}. Use at least 8 characters. You&apos;ll sign in with your email and this password.
        </p>
        {error && <FocusMessage key={Date.now()} className={styles.error} role="alert">{error}</FocusMessage>}
        {!fromLink && (
          <p className={styles.text}>
            You signed in with your password, so type it first. Forgotten it, or used an email link more than an
            hour ago? Sign out below, then use Forgot password on the sign-in page.
          </p>
        )}
        <form action={updatePassword} className={styles.form}>
          {!fromLink && (
            <label className={styles.field}>
              Current password
              <input name="current" type="password" autoComplete="current-password" required className={styles.input} />
            </label>
          )}
          <label className={styles.field}>
            New password
            <input name="password" type="password" autoComplete="new-password" minLength={8} required className={styles.input} />
          </label>
          <label className={styles.field}>
            Confirm password
            <input name="confirm" type="password" autoComplete="new-password" minLength={8} required className={styles.input} />
          </label>
          <button className={styles.submit}>Save password</button>
        </form>
        {!fromLink && (
          <form action={signOut} className={styles.foot}>
            <button className={styles.linkButton}>Sign out</button>
          </form>
        )}
      </section>
    </main>
  );
}
