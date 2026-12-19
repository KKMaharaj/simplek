# Simplek: what was done, 13 to 20 December 2026

A summary for handing over to another Claude chat. Simplek is a billing and
invoicing app for small Indian businesses (GST and non-GST): an Android app, a
web app and a website. Code: GitHub `KKMaharaj/simplek`, branch `master`.
Database and login: Supabase. Website and web app: Cloudflare Pages.

Full details are in the repository: `CHANGE-STATUS.md` (every change, its
status and where to check it), `NOTES.md` (decisions and the owner's to-dos)
and `docs/PROJECT_SUMMARY.md` (how the project is built and released).

## Where things stand today (20 Dec 2026)

| What | State |
|---|---|
| Website | **https://simplek.in** (company's Cloudflare account). The old address, simplek.pages.dev, forwards every page to it |
| Web app | **https://simplek.in/app/**, version **1.9.3** (build 20261222) |
| Android app | `build/app/outputs/flutter-apk/simplek-1.9.2.apk` on the owner's PC (1.9.3 changes are web-side; not on Google Play yet) |
| iPhone app | Builds and passes tests on GitHub's Macs; not on the App Store (needs the owner's Apple account) |
| Nightly backup | Running; first backup passed on 16 Dec (encrypted, in Cloudflare R2). Not yet restored as a test |
| Checks at the last push | `flutter analyze` clean; `flutter test` 352 pass (24 skipped); server function tests 27 pass |

## Versions released this week

| Version | Date | What it brought |
|---|---|---|
| 1.5.2 | 13 Dec | Smoother motion, tidier More/Settings, button feedback (Part 0) |
| 1.5.3 | 13 Dec | New prices and plans (Part 1) |
| 1.5.4 | 13 Dec | Sixteen changes C1 to C16 (Part 2) |
| 1.6.0 | 14 Dec | Switch to GST later (Part G) |
| 1.7.0 | 14 Dec | The Android app works fully offline (Part O) |
| 1.8.0 | 14 Dec | Owner's answers to open questions; background upload on Android |
| 1.9.0 | 14 Dec | Prices with or without GST |
| 1.9.1 | 16 Dec | Everything moved to the simplek.in address |
| 1.9.2 | 19 Dec | Accountant invite: the link alone no longer lets anyone in |
| 1.9.3 | 20 Dec | Accountant invite: Copy invite link, clearer messages, Resend emails again |

## The changes, in plain words

### 13 Dec: look and feel, prices, sixteen changes
- **Look and feel:** smoother animations; More and Settings in two clear groups,
  with "Delete my account" last and in red; buttons show a spinner then a tick.
- **Prices and plans:** free for the first 50 invoices in total (deleted ones
  count, drafts don't); then ₹99 a month or ₹999 a year. Shown on the website
  and in the Terms. The limit is **not switched on yet** (owner's decision).
  Website shows "Coming soon on Google Play" and the support email.
- **The sixteen changes (C1 to C16):**
  - New invoice screen tidied up; the invoice number is filled in for you.
  - Draft invoices; "Leave without saving?"; an unfinished invoice is kept on
    the device.
  - After recording a payment, a confirmation and back to the invoice.
  - Clearer WhatsApp messages for invoices and quotations; quotations valid
    for 6 days by default.
  - Shorter PDF names that start with the customer's name.
  - Ten invoice colour themes.
  - "View invoices for this item".
  - Home greeting by time of day.
  - Fingerprint lock only after 30 minutes away (choice of 0, 5, 30, 60).
  - One PAN = one account.
  - "Set up later" for the business details.
  - **Accountant invite** (by email, WhatsApp or SMS) and "My clients" for
    accountants.
  - Super admin logs in with email and password only, with a lock after five
    wrong tries and a login alert email.
  - A welcome tour the first time the phone app opens.

### 14 Dec: website, GST switch, offline phone app, iPhone
- **Website:** new pictures made from the real app, a "See it in action"
  section, and all-new website text (checked against the app).
- **Switch to GST later:** a business that registers for GST later can switch
  in Settings; each invoice remembers whether it was a tax invoice, so old
  invoices stay as they were. Only support can switch back.
- **The Android app works offline:** a full copy of the business on the
  phone; each phone has its own invoice series (P1, P2...); lists, totals and
  reports work offline; saved work uploads by itself, also in the background
  with the app closed.
- **iPhone app:** the project is ready and builds on GitHub's Macs; it doesn't
  sell the plan inside the app (Apple's rules).
- **Owner's answers:** a GST business with no invoices yet can turn GST off
  itself; admin can allow a shared PAN and give "Unlimited, free"; quotations
  keep the customer's GSTIN; iPhone swipe-back; the real Malnad Kitchen logo
  on the website.
- **Prices with or without GST:** each invoice line, each item and a Settings
  default can say "Incl. GST" or "Excl. GST" (exclusive is the default). PDFs
  and the Tally export show the rate before GST.

### 15 and 16 Dec: nightly backup and the simplek.in address
- **Nightly backup** fixed and switched on; first run passed on 16 Dec.
- **Website moved** to the company's Cloudflare account (the old personal email
  is going away). simplek.in and www.simplek.in open the website; the old
  simplek.pages.dev forwards to simplek.in, keeping the rest of the link.
- **App links changed** to simplek.in (invites, privacy and terms pages);
  Supabase's sign-in addresses updated by the owner.

### 19 and 20 Dec: accountant invite fixed and made safer
- The owner deployed three server functions that had been waiting since
  13 Dec: accountant invite, admin login alert, and the newer Tally export.
- **Safety gap closed:** before, whoever opened an invite link was signed in
  straight away, and the business owner holds every link. Now, for an email
  without a password, Simplek first emails a sign-in link to the invited
  address ("Confirm your email"). Accounts with a password just log in.
- **Copy invite link** added to each accountant's ⋮ menu.
- "This invite link is not valid" now explains that **Resend makes a new link
  and the old one stops working** (this caused the owner's test to fail).
- A pasted link with a full stop stuck to its end still works.
- **Resend invite** now emails again an accountant who never finished joining
  (before, it sent nothing).

## Still to do

### Owner's steps (only the owner can do these)
1. **Deploy the invite function once more** (for the 1.9.3 Resend fix). In the
   project folder:
   `C:\Users\HP\bin\supabase.exe functions deploy accountant-invite --use-api`
   then choose **Yes**.
2. **Test the accountant invite:** invite a second email of your own, use
   ⋮ → Copy invite link, open it in a private window, click "Send link", and
   open the email in the same window. If no email arrives (check Spam), say
   so: Supabase's email sending through Gmail may need checking (Supabase →
   Logs → Auth).
3. **Malnad Kitchen login and the admin login:** check whether either uses the
   old personal email that is going away. Simplek can't change a login email
   yet (the owner said "not now" on 19 Dec).
4. **Email settings:** fill in Admin → Integrations → Email (needed for the
   admin login alert, invite notices to existing accounts and removal emails),
   and the Supabase invite email template (text in `NOTES.md`).
5. **Supabase:** 6-digit login codes valid for 10 minutes; the email
   templates.
6. **Admin:** allow the Malnad Kitchen PAN; set own businesses to
   "Unlimited, free".
7. **Test restoring a backup** into a free Supabase project (the owner types
   the backup passphrase).
8. **Later:** legal name, address and grievance contact for the Privacy
   Notice; a lawyer's review; Google Play and Apple accounts; Razorpay and
   WhatsApp; switching on the plan limit.

### Hand tests not done yet
Install the 1.9.2 APK on a phone; log in at simplek.in/app/; an accountant
invite end to end; the admin login alert email; a Tally import into
TallyPrime; the offline phone app (airplane mode, then back online); the new
invoice screen, drafts and colour themes on a real phone.

### Smaller jobs for Claude
- Make www.simplek.in forward to simplek.in (a Cloudflare redirect rule, needs
  the owner's yes). Until then, share simplek.in without "www".
- Optional: a "Change login email" option (owner said "not now").
