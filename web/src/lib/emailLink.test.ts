// Unit tests for the "signed in from an email link" check used by /reset-password (audit R5). Run: npm test
import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { signedInByEmailLink } from './emailLink.ts';

const now = 1_800_000_000;

describe('signedInByEmailLink', () => {
  it('accepts an invite or reset link used in the last hour', () => {
    assert.equal(signedInByEmailLink([{ method: 'invite', timestamp: now - 60 }], now), true);
    assert.equal(signedInByEmailLink([{ method: 'recovery', timestamp: now - 59 * 60 }], now), true);
    assert.equal(signedInByEmailLink([{ method: 'otp', timestamp: now }], now), true);
  });
  it('refuses a link used more than an hour ago', () => {
    assert.equal(signedInByEmailLink([{ method: 'recovery', timestamp: now - 61 * 60 }], now), false);
  });
  it('refuses a normal password sign-in or a refreshed session', () => {
    assert.equal(signedInByEmailLink([{ method: 'password', timestamp: now - 10 }], now), false);
    assert.equal(signedInByEmailLink([{ method: 'token_refresh', timestamp: now - 10 }], now), false);
  });
  it('finds the link among other entries', () => {
    assert.equal(signedInByEmailLink([{ method: 'password', timestamp: now - 10 }, { method: 'recovery', timestamp: now - 30 }], now), true);
  });
  it('refuses missing or odd data', () => {
    assert.equal(signedInByEmailLink(undefined, now), false);
    assert.equal(signedInByEmailLink('recovery', now), false);
    assert.equal(signedInByEmailLink([{ method: 'recovery' }], now), false);
    assert.equal(signedInByEmailLink([{ method: 'recovery', timestamp: String(now) }], now), false);
    assert.equal(signedInByEmailLink([{ method: 'recovery', timestamp: now + 3600 }], now), false);
  });
});
