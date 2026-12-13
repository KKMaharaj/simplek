// Supabase Edge Function: accountant invites (change request 13 Dec 2026, C5).
//
// POST { action: 'send', access_id, resend? }  (owner)  emails the invite.
//   A new email gets Supabase's own invite (the "Invite user" template, sent
//   through the project's SMTP); an existing account gets a plain notice
//   through Admin → Integrations → Email. Returns the link too.
// POST { action: 'link', access_id }  (owner)  the current link, for WhatsApp
//   and SMS; makes one if there is none still valid.
// POST { action: 'remove', access_id }  (owner)  ends access at once and
//   emails "{Business} has removed your access on Simplek".
// POST { action: 'accept', token }  (anyone with the link)  works once, within
//   7 days. A new accountant is signed in (a one-time sign-in code comes back
//   for the app) and asked to set a password; an existing account is sent to
//   log in.
//
// Owner checks run in the database with the caller's own token; the service
// role is used only for the account steps.
import { createClient } from 'jsr:@supabase/supabase-js@2';
import nodemailer from 'npm:nodemailer@6.9.16';

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Content-Type': 'application/json',
};
const reply = (body: unknown, status = 200) => Response.json(body, { status, headers: cors });
type Config = Record<string, string | number | boolean | null | undefined>;

const appUrl = (Deno.env.get('SIMPLEK_APP_URL') ?? 'https://simplek.pages.dev/app/').replace(/\/?$/, '/');
const inviteLink = (token: string) => `${appUrl}?accept=${token}`;

const escapeHtml = (text: string) =>
  text.replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]!);

// A plain email through Admin → Integrations → Email. False when it isn't set up.
async function sendEmail(config: Config, to: string, subject: string, text: string, html: string) {
  if (!config.from_address || !(config.provider === 'brevo' ? config.password : config.host)) return false;
  if (config.provider === 'brevo') {
    const response = await fetch('https://api.brevo.com/v3/smtp/email', {
      method: 'POST',
      headers: { 'api-key': String(config.password ?? ''), 'Content-Type': 'application/json' },
      body: JSON.stringify({
        sender: { name: config.from_name || 'Simplek', email: config.from_address },
        to: [{ email: to }],
        replyTo: config.reply_to ? { email: config.reply_to } : undefined,
        subject,
        textContent: text,
        htmlContent: html,
      }),
    });
    if (!response.ok) throw new Error(`Brevo: HTTP ${response.status}`);
    return true;
  }
  const transport = nodemailer.createTransport({
    host: String(config.host ?? ''),
    port: Number(config.port || 465),
    secure: config.security !== 'starttls',
    auth: { user: String(config.username ?? ''), pass: String(config.password ?? '') },
  });
  await transport.sendMail({
    from: `${config.from_name || 'Simplek'} <${config.from_address}>`,
    to,
    replyTo: config.reply_to ? String(config.reply_to) : undefined,
    subject,
    text,
    html,
  });
  return true;
}

function button(label: string, url: string) {
  return `<p><a href="${escapeHtml(url)}" style="display:inline-block;padding:12px 20px;` +
    `background:#1E3A5F;color:#ffffff;border-radius:8px;text-decoration:none;font-weight:600">` +
    `${escapeHtml(label)}</a></p>`;
}

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (request.method !== 'POST') return reply({ error: 'Method not allowed' }, 405);
  const url = Deno.env.get('SUPABASE_URL')!;
  const admin = createClient(url, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
    auth: { persistSession: false },
  });
  let body: Record<string, unknown> = {};
  try {
    body = await request.json();
  } catch {
    return reply({ error: 'Send an action.' }, 400);
  }
  const action = String(body.action ?? '');
  const emailConfig = async () => ((await admin.rpc('integration_config', { p_kind: 'email' })).data ?? {}) as Config;

  if (action === 'accept') {
    const token = String(body.token ?? '');
    if (!/^[0-9a-f]{64}$/.test(token)) return reply({ status: 'unknown' });
    const accepted = await admin.rpc('accept_accountant_invite', { p_token: token });
    if (accepted.error) return reply({ error: accepted.error.message }, 500);
    const result = accepted.data as Record<string, string>;
    if (result.status !== 'ok') return reply(result);
    const email = result.email;
    const found = await admin.rpc('auth_user_for_email', { p_email: email });
    const user = (found.data ?? null) as { id: string; has_password: boolean } | null;
    if (user?.has_password) {
      // An existing account logs in as usual; the company is in My clients.
      return reply({ status: 'existing', email, business_name: result.business_name });
    }
    const metadata = { must_change_password: true, accountant_invite: true };
    if (user) {
      const updated = await admin.auth.admin.updateUserById(user.id, {
        email_confirm: true,
        user_metadata: metadata,
      });
      if (updated.error) return reply({ error: updated.error.message }, 500);
    } else {
      const created = await admin.auth.admin.createUser({ email, email_confirm: true, user_metadata: metadata });
      if (created.error) return reply({ error: created.error.message }, 500);
    }
    // Opening the emailed or shared link is the proof: sign in straight away.
    const link = await admin.auth.admin.generateLink({ type: 'magiclink', email });
    if (link.error) return reply({ error: link.error.message }, 500);
    return reply({
      status: 'ok',
      email,
      business_name: result.business_name,
      token_hash: link.data.properties.hashed_token,
    });
  }

  // The rest is for the business owner.
  const caller = createClient(url, Deno.env.get('SUPABASE_ANON_KEY')!, {
    global: { headers: { Authorization: request.headers.get('Authorization') ?? '' } },
    auth: { persistSession: false },
  });
  const accessId = String(body.access_id ?? '');
  if (!/^[0-9a-f-]{36}$/i.test(accessId)) return reply({ error: 'Send access_id.' }, 400);

  if (action === 'remove') {
    const removed = await caller.rpc('remove_accountant', { p_access_id: accessId });
    if (removed.error) return reply({ error: removed.error.message }, 400);
    const info = removed.data as { email: string; business_name: string };
    let emailed = false;
    try {
      emailed = await sendEmail(
        await emailConfig(),
        info.email,
        `${info.business_name} has removed your access on Simplek`,
        `${info.business_name} has removed your access on Simplek. You can no longer view ` +
          `its invoices and reports. If this is a mistake, please contact them.`,
        `<p>${escapeHtml(info.business_name)} has removed your access on Simplek. You can no ` +
          `longer view its invoices and reports.</p><p>If this is a mistake, please contact them.</p>`,
      );
    } catch (error) {
      console.error('Removal email failed', (error as Error).message);
    }
    return reply({ removed: true, emailed });
  }

  if (action !== 'send' && action !== 'link') return reply({ error: 'Unknown action.' }, 400);
  const made = await caller.rpc('accountant_invite_link', {
    p_access_id: accessId,
    p_new: action === 'send' && body.resend === true,
  });
  if (made.error) return reply({ error: made.error.message }, 400);
  const invite = made.data as {
    token: string; email: string; mobile: string; business_name: string; has_account: boolean;
  };
  const link = inviteLink(invite.token);
  if (action === 'link') return reply({ link, business_name: invite.business_name, existing: invite.has_account });

  const subject = `You've been added as the accountant for ${invite.business_name} on Simplek`;
  let emailed = false;
  let message = '';
  try {
    if (!invite.has_account) {
      // Supabase's invite: "Invite user" template, the project's SMTP. The
      // template's button goes to {{ .RedirectTo }} (this link); see NOTES.md.
      const sent = await admin.auth.admin.inviteUserByEmail(invite.email, {
        redirectTo: link,
        // If the link in the email is Supabase's own (the template not yet
        // changed), the accountant is still asked to choose a password.
        data: { business_name: invite.business_name, accountant_invite: true, must_change_password: true },
      });
      if (!sent.error) {
        emailed = true;
      } else {
        message = sent.error.message;
      }
    }
    if (!emailed) {
      emailed = await sendEmail(
        await emailConfig(),
        invite.email,
        subject,
        `${invite.business_name} has added you as their accountant on Simplek, so you can ` +
          `view their invoices, GST reports and Tally export.\n\nOpen Simplek: ${link}\n\n` +
          (invite.has_account
            ? 'Log in with your Simplek account; the company is in My clients.'
            : 'The link works once and expires in 7 days.'),
        `<p>${escapeHtml(invite.business_name)} has added you as their accountant on Simplek, ` +
          `so you can view their invoices, GST reports and Tally export.</p>` +
          button('Open Simplek', link) +
          `<p>${invite.has_account
            ? 'Log in with your Simplek account; the company is in My clients.'
            : 'The link works once and expires in 7 days.'}</p>`,
      );
    }
  } catch (error) {
    message = (error as Error).message;
  }
  if (!emailed && message) console.error('Invite email failed', message);
  return reply({ link, emailed, existing: invite.has_account, business_name: invite.business_name });
});
