# Simplek security (CR-25B B4.7)

How Simplek protects personal data, as required by the DPDP Rules 2025
("reasonable security safeguards"). Keep this file current when anything
here changes.

## In transit and at rest

- **HTTPS everywhere.** The website and web app are served by Cloudflare
  Pages over HTTPS only; the app talks to Supabase (database, login,
  storage, edge functions) over HTTPS only. Lookups (GSTIN, PIN, IFSC) go
  over HTTPS.
- **Encryption at rest.** The Supabase project (`vvzaoxhygzhentywnlwr`,
  region `ap-south-1`, Mumbai) stores the database and Storage files
  encrypted at rest (AES-256, managed by Supabase).
- **Backups** are encrypted before they leave GitHub Actions (B5:
  `.github/workflows/nightly-backup.yml`, `age` with a passphrase kept only
  in a GitHub secret and offline), and kept in a private Cloudflare R2
  bucket. Local copies (`backups/`) are never committed (`.gitignore`).

## Who can see what

- **Row-level security on every table.** Each business sees only its own
  rows (`user_id = viewing_business()`); an invited accountant sees a shared
  business read-only, checked on the server. Tables the app must not read or
  change (`audit_log`, `account_deletions`, `payments` directly) have RLS
  with no app policy; they are reached only through `security definer`
  functions that check the caller.
- **Storage.** `business-media` (logos, signatures, QR images) and
  `data-exports` ("Download my data" ZIPs) are private; each user's files sit
  in a folder named after their user id and only they can reach it. Export
  links are signed and expire after 24 hours; the files are removed after 7
  days.
- **Service-role key** is used only inside Supabase (edge functions) and,
  for backups, in a GitHub secret. It is never in the app or the repository.
- **Passwords** are handled by Supabase Auth (hashed, never visible to us).
  The app never logs passwords or tokens.

## Logs, kept at least 1 year

- **Audit log** (`audit_log`): every invoice delete, restore and edit, with
  who, when and the old values (B1). Entries of a deleted account are kept a
  year after deletion and then anonymised (`privacy_cleanup`).
- **Accountant access**: invitations live in `business_access` (who was
  given access, by whom, when) and switches in `business_viewing`; the
  Supabase Auth logs record each login of the accountant.
- **Supabase platform logs** (API, Auth, Postgres) as kept by the Supabase
  plan. *The Free plan keeps them for a short time only; moving to a paid
  plan, or exporting them, is needed to keep access logs for a full year.*
  (Listed in `NOTES.md`.)
- **Consents** (`consents`): each acceptance of the Privacy Notice, with the
  time, notice version, web/Android, IP and device.

## Super admin login (C8, owner's decision 9 Dec 2026)

- **Email and password only.** The admin area (`/app/#/admin`) no longer asks
  for a two-step (authenticator) code. **This is weaker than before:** anyone
  who learns the admin's password can open the admin area, which can see
  every business, reset passwords and change plans. Use a long password used
  nowhere else, and change it at once if the alert below shows a login that
  wasn't you.
- **What is kept:**
  - the strong password rule (Supabase Auth);
  - the admin area asks for the password again, checked on the server
    (`admin_sign_in`); after **5 wrong passwords it locks for 15 minutes**
    (`admin_login_failures`). The lock is per admin account and only covers
    the admin area; the normal app login has Supabase's own rate limits;
  - the admin area is open only for the login that passed that step, for 12
    hours at most (`admin_sessions`); "Back to Simplek" or logging out closes
    it. A login with the old two-step code still counts;
  - every admin action is in the audit log, and so is every admin login and
    every wrong admin password (`admin_login`, `admin_login_failed`), with the
    web/phone and time zone, never the password;
  - **an email alert to the admin's own address on every admin login**, with
    the time, the browser and an approximate place (network address, the
    country when the host gives it, and the device's time zone). No outside
    location service is asked. Sent by the `admin-login-alert` Edge Function
    through Admin → Integrations → Email; until that email is set up, no
    alert is sent.

## Accountant invites (C5, 13 Dec 2026)

- Invite links work **once** and for **7 days**; Resend makes a new link and
  the old one stops working. Only the owner's own functions reach the token;
  it is never readable by the app, never in "Download my data", and removed
  once used.
- Opening the link of an email with no Simplek account yet signs in and asks
  for a password: **whoever opens it first chooses the password**. The real
  owner of that email can always take the account back with Forgot password.
  An email that already has an account is only asked to log in.
- Removing an accountant ends access at once (checked on every request by
  `viewing_business()`).

## PAN (C10, 13 Dec 2026)

- One PAN = one account (a unique index on the server). After an account is
  deleted only a one-way SHA-256 code made from the PAN is kept with its
  invoice count (`pan_invoice_usage`), never the PAN. Admin screens show PANs
  masked (ABCDE****F).

## Changes and reviews

- Database changes are migrations in `supabase/migrations/` with a dry run,
  a rolled-back rehearsal and regression tests in `supabase/tests/`.
- Pushing to `master` deploys the website and web app only after
  `flutter analyze` and `flutter test` pass.
- If a breach happens, follow `docs/BREACH-RESPONSE.md`.
