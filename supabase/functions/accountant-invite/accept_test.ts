/**
 * Opening an invite link (owner's request, 19 Dec 2026): the link alone
 * never signs anyone in.
 *
 * Runs with Node 22+ (`node --test supabase/functions/accountant-invite/`)
 * and with Deno (`deno test`).
 */
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { acceptStep, tokenHash } from './accept.ts';

test('an account with a password logs in as usual', () => {
  assert.equal(acceptStep({ inviteEmail: 'ca@example.com', hasPassword: true }), 'existing');
  assert.equal(
    acceptStep({ inviteEmail: 'ca@example.com', hasPassword: true, callerEmail: 'owner@example.com' }),
    'existing',
  );
});

test('nobody signed in: prove the email first', () => {
  assert.equal(acceptStep({ inviteEmail: 'ca@example.com', hasPassword: false }), 'verify');
  assert.equal(acceptStep({ inviteEmail: 'ca@example.com', hasPassword: false, callerEmail: null }), 'verify');
});

test('the business owner opening their own link is not let in', () => {
  assert.equal(
    acceptStep({ inviteEmail: 'ca@example.com', hasPassword: false, callerEmail: 'owner@example.com' }),
    'verify',
  );
});

test('signed in as the invited email: the invite is used', () => {
  assert.equal(
    acceptStep({ inviteEmail: ' CA@Example.com ', hasPassword: false, callerEmail: 'ca@example.com' }),
    'ok',
  );
});

test('an empty invite email never matches', () => {
  assert.equal(acceptStep({ inviteEmail: '', hasPassword: false, callerEmail: '' }), 'verify');
});

test('the token hash matches the database (sha256, hex)', async () => {
  const token = 'a'.repeat(64);
  assert.equal(await tokenHash(token), createHash('sha256').update(token).digest('hex'));
});
