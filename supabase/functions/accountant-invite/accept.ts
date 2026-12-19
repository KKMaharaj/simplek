// What opening an invite link may do (owner's request, 19 Dec 2026).
//
// The link alone never signs anyone in: the business owner holds every link
// they make, so the link isn't proof of the accountant's email. Only someone
// signed in as the invited email (after a sign-in link sent to that inbox)
// can take a new or password-less account.

export type AcceptStep =
  // The email's account has a password: log in as usual.
  | 'existing'
  // Signed in as the invited email: the invite is used now.
  | 'ok'
  // Anyone else: first prove the email with a sign-in link sent to it.
  | 'verify';

export function acceptStep(input: {
  inviteEmail: string;
  hasPassword: boolean;
  callerEmail?: string | null;
}): AcceptStep {
  if (input.hasPassword) return 'existing';
  const invited = input.inviteEmail.trim().toLowerCase();
  const caller = (input.callerEmail ?? '').trim().toLowerCase();
  return invited !== '' && caller === invited ? 'ok' : 'verify';
}

// The token's SHA-256 in hex, as business_access.invite_token_hash stores it.
export async function tokenHash(token: string): Promise<string> {
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(token));
  return [...new Uint8Array(digest)].map((byte) => byte.toString(16).padStart(2, '0')).join('');
}
