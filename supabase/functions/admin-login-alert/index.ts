// Supabase Edge Function: the email alert on every super admin login (change
// request 13 Dec 2026, C8). The app calls it right after the admin area's
// password step; the caller must be in (require_super_admin, checked with the
// caller's own token). The alert goes to the admin's own email address
// through Admin → Integrations → Email, with the time, the browser and an
// approximate place (the network address and, when the host gives it, the
// country). No outside location service is asked.
import { createClient } from 'jsr:@supabase/supabase-js@2';
import nodemailer from 'npm:nodemailer@6.9.16';

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Content-Type': 'application/json',
};
const reply = (body: unknown, status = 200) => Response.json(body, { status, headers: cors });
type Config = Record<string, string | number | boolean | null | undefined>;

async function sendEmail(config: Config, to: string, subject: string, text: string) {
  if (!config.from_address || !(config.provider === 'brevo' ? config.password : config.host)) return false;
  if (config.provider === 'brevo') {
    const response = await fetch('https://api.brevo.com/v3/smtp/email', {
      method: 'POST',
      headers: { 'api-key': String(config.password ?? ''), 'Content-Type': 'application/json' },
      body: JSON.stringify({
        sender: { name: config.from_name || 'Simplek', email: config.from_address },
        to: [{ email: to }],
        subject,
        textContent: text,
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
  await transport.sendMail({ from: `${config.from_name || 'Simplek'} <${config.from_address}>`, to, subject, text });
  return true;
}

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (request.method !== 'POST') return reply({ error: 'Method not allowed' }, 405);
  const url = Deno.env.get('SUPABASE_URL')!;
  const caller = createClient(url, Deno.env.get('SUPABASE_ANON_KEY')!, {
    global: { headers: { Authorization: request.headers.get('Authorization') ?? '' } },
    auth: { persistSession: false },
  });
  if ((await caller.rpc('require_super_admin')).error) return reply({ error: 'Not found' }, 404);
  const { data: who } = await caller.auth.getUser();
  const email = who.user?.email;
  if (!email) return reply({ error: 'Not found' }, 404);

  let body: Record<string, unknown> = {};
  try {
    body = await request.json();
  } catch { /* nothing sent */ }
  const time = new Date().toLocaleString('en-IN', { timeZone: 'Asia/Kolkata', dateStyle: 'medium', timeStyle: 'short' });
  const browser = (request.headers.get('user-agent') ?? 'unknown').slice(0, 200);
  const address = (request.headers.get('x-forwarded-for') ?? '').split(',')[0].trim() || 'unknown';
  const country = request.headers.get('cf-ipcountry') ?? '';
  const zone = String(body.time_zone ?? '').slice(0, 60);
  const place = [country && `country ${country}`, `network address ${address}`, zone && `device time zone ${zone}`]
    .filter(Boolean).join(', ');

  const admin = createClient(url, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, { auth: { persistSession: false } });
  const config = ((await admin.rpc('integration_config', { p_kind: 'email' })).data ?? {}) as Config;
  try {
    const sent = await sendEmail(
      config,
      email,
      'Simplek admin login',
      `Someone logged in to the Simplek admin area as ${email}.\n\n` +
        `Time: ${time} IST\nBrowser: ${browser}\nApproximate place: ${place}\n\n` +
        `If this wasn't you, change your password now (Settings → Change password) ` +
        `and check Admin → Audit log.`,
    );
    return reply({ emailed: sent });
  } catch (error) {
    console.error('Admin login alert failed', (error as Error).message);
    return reply({ emailed: false });
  }
});
