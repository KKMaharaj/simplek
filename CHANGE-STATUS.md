# Change status

## Change request of 25 Nov 2026: sign-up, customers and the business GST rule

File: `docs/CHANGE_REQUEST_2026-11-25.md`. Branch `cr-2026-11-25`, version
1.3.0 (build 20261126). **Not on `master` yet: waiting for the owner's
approval of the screenshots.** Screenshots and sample PDFs:
`docs/screenshots/2026-11-25/`.

Database: backed up first (`backups/20261126_*`, 33 invoices, 30 customers,
30 products, 4 businesses), then migrations `20261126000000` and
`20261126000001` and `20261126000002` (790 districts) applied on 26 Nov after a rolled-back rehearsal and a dry
run. All five SQL regression scripts in `supabase/tests/` pass on the live
database. Edge function `pincode-lookup` deployed.

| # | Change | Status | Where to check |
|---|---|---|---|
| 0 | Version line under the login form and at the bottom of Business Settings | Done | Login screen; Settings, bottom. `test/app_version_test.dart` |
| 0 | Raise version, build APK | Done (APK built, not installed) | Install `build/app/outputs/flutter-apk/app-release.apk` over the old app; look for 1.3.0 (build 20261126) |
| 5 | `flutter analyze` and `flutter test` before the automatic deploy | Done. Checked 26 Nov: run #5 on branch `ci-check-failing-test` (a deliberately failing test) stopped at Test; Build and Deploy were skipped | `.github/workflows/deploy-site.yml` (deploy steps run only on `master`); GitHub Actions run #5 |
| 1 | GST question as Yes / No buttons, no default, "Select Yes or No"; forms at most 640 px wide | Done | Onboarding step 1; Settings → Tax and numbering. Screenshots `onboarding-*`, `settings-*` |
| 2 | PAN, IFSC, GSTIN in capitals, letters and digits only, 10 / 11 / 15 characters | Done | Onboarding, Settings, customer form, invoice. `test/cr25_test.dart` |
| 3 | State picker: label above, no "Select state" overlap; form dialogs scroll with fixed buttons | Done | All state pickers; New customer dialog at 360×640. `test/cr25_test.dart` |
| 4 | Not registered: no place of supply; registered: state from the GSTIN, read-only; GSTIN checksum; real lookup status; CGST/SGST v IGST by state code | Done; **Needs hand test** with a real GSTIN lookup | New invoice / quotation for each account type |
| 6 | The business's GST status decides everything (customer form, invoices, PDF, reports, exports) | Done; **Needs hand test** in the logged-in web app and phone | Screenshots `new-customer-*`, `new-invoice-*`; Reports for an unregistered business |
| 7 | Item and customer picker: Add selects the new record (rate, GST %, HSN/SAC, link), Restore for archived names | Done in code; **Needs hand test** (the picker needs a live login) | New invoice → Product or service → type a new name → Add |
| 8 | SKU removed from the app and PDFs (database column kept) | Done | `grep -ri sku lib/` finds nothing |
| 9 | Optional Description (300 characters) on invoices and quotations; PDF box; copied on duplicate and conversion; searchable | Done (database tested); **Needs hand test** in the app | New invoice → Description; PDF `pdf-gst-8-items-description.pdf` |
| 10 | Compact, aligned payment box; 8 items + 300-character description on one page; 12 items on two | Done | `pdf-gst-8-items-description.pdf`; `test/cr25_test.dart` |
| 11 | Business address with PIN lookup, State and District; no "State (code)" line on the PDF | Done (36 states and 790 districts from the owner's LGD download of 26 Nov, in the app and the database); **Needs hand test** of the PIN lookup in the app | Onboarding / Settings address: Karnataka → Shivamogga; `supabase/imports/README.md` |

Pushed to `master` on 26 Nov after the owner's approval; the deploy run
passed and https://simplek.pages.dev/app/version.json showed 1.3.0 (build
20261126). Still open: hand tests on web and the phone.

## UI redesign of 25 Nov 2026 (`docs/UI_REDESIGN_2026-11-25.md`)

Branch `ui-redesign-2026-11-25`, version 1.4.0 (build 20261127). The owner
approved the screenshots in `docs/screenshots/2026-11-26-redesign/` on 26 Nov
and it was pushed to `master` the same day. Deploy run #6 stopped at Test (the
layout test could not find the Material icon font on GitHub's Linux runner;
nothing was deployed). Fixed in `6b22c0e`; run #7 passed and
https://simplek.pages.dev/app/version.json showed 1.4.0 (build 20261127).
Still open: the hand tests below, signed in, on web and the phone. Look only: no screen's data or rules
changed, except that Record payment now has the payment date the design
shows (today by default).

| Part | Change | Status | Where to check |
|---|---|---|---|
| 1 | Navy / orange / sky tokens; no gradients or violet; status chips with a dot and the word; light theme by default (set once for anyone on Auto or Dark); navy dark theme | Done | `lib/app_theme.dart`, `lib/ui_kit.dart`; Settings → App preferences |
| 2 | Fraunces titles, Inter text, bundled TTFs with OFL licences; dates on screens as DD MMM YYYY | Done | `assets/fonts/`; every list and form |
| 3 | Buttons (orange primary with navy text, navy secondary, sky outline, orange text; 48 px tall, 12 px corners); press feedback (98% scale, deeper colour, sky flash on rows, haptic on phones); 2 px orange focus outline; skeleton loading; empty states with the next action | Done; **Needs hand test** of haptics on the phone | All screens |
| 3 | Labels above every field; no floating labels left | Done | `test/layout_overflow_test.dart` fails if `labelText:` comes back |
| 3 | White sidebar from 1024 px; full-width ☰ slide-in menu from 600 to 1023 px (closes with ✕, a link or Escape); bottom bar with an orange-tint pill on phones | Done; **Needs hand test** in the signed-in web app | Web at 1440, 900 and 390 px |
| 4 | Login, Onboarding (step bar, fixed Back/Continue), Home (phone and web), Invoices, Invoice view, New invoice and quotation, picker, Quotations, Customers, New customer (bottom sheet on phones), Items, Record payment, Reports (period, tiles, weekly chart, GSTR-1 card, exports), More, Settings | Done; the lists **Need hand test** with real data | `docs/design/*.png` beside the app |
| 5 | No overlapping text: every screen that runs without a login, 320–1920 px, text scale 1.0 and 1.3, light and dark, GST and not | Done (passes); lists that need the server are a hand test | `test/layout_overflow_test.dart` |
| — | Version 1.4.0 (build 20261127) | Done (APK built, not installed) | Login screen; Settings; install `build/app/outputs/flutter-apk/app-release.apk` over the old app |

## Change request of 25 Nov 2026, part B (`docs/CHANGE_REQUEST_2026-11-25_STANDARDS.md`)

Branch `cr-2026-11-25-standards`, version 1.5.0 (build 20261128). **Not on
`master` yet: waiting for the owner's check with real data and approval of
the screenshots.**

Database, 26 Nov: backed up first (`backups/20261127_*`, 37 invoices, 31
customers, 32 items, 4 businesses; again as `backups/20261127b_*` before B4),
each migration dry-run and rehearsed in a rolled-back transaction, then
applied: `20261127000000` (B1), `…0001` (B3), `…0002` (B2), `…0003` (B4),
`…0004` (B4 schedule). All nine SQL test files in `supabase/tests/` pass on
the live database. The live 1.4.0 app keeps working (older versions are
recalculated by the server; nothing they use was removed). Edge function
`privacy-daily` deployed; its first run removed nothing (0 accounts, 0
sign-ups, 0 exports).

| # | Change | Status | Where to check |
|---|---|---|---|
| B1 | Delete invoice (soft delete, `deleted_at`/`deleted_by`, owner-checked server function; hidden from every list, total, report, GSTR-1, export and balance; payments go with it; number never reused; Undo for 10 s; accountants can't) | Done (database tested live); **Needs hand test** in the app | Invoice view ⋯ and list ⋮ → Delete invoice. `supabase/tests/20261127_cr25b_b1_regressions.sql`, `test/cr25b_b1_test.dart` |
| B1 | One warning dialog; GST line only for GST businesses; "Edit anyway" once for invoices dated before today (GST only); note after changing name, address, GSTIN, bank, UPI, or a product's HSN/SAC or GST rate | Done; **Needs hand test** | Test plan INV-026…030, SET-009 |
| B1 | Audit log of every delete, restore and edit, with old values (not shown in the app) | Done (tested live) | `audit_log` in Supabase |
| B2 | Totals on the server over all matching invoices (no deleted, draft or cancelled): Home, invoice and customer tiles, customer history, Reports (summary, customer-wise, item-wise, GSTR-1 checks) | Done (650-invoice SQL test equals direct sums, live); **Needs hand test** | `supabase/tests/20261127_cr25b_b2_regressions.sql` |
| B2 | Invoices, Quotations, Customers, Items and the Record payment picker page on the server: "Showing 26–50 of 287", ‹ Prev 1 2 3 … Next ›, 10/25/50/100 remembered per user from 600 px; pages of 25 with "Page 2 of 12" on phones; search, filters and sort on the server, back to page 1 on change | Done; **Needs hand test** with real data | `test/cr25b_b2_test.dart`; NAV-012, NAV-013, SRCH-005 |
| B2 | Web address keeps tab, page, search, filters, sort and dates | Done; **Needs hand test** | NAV-014 |
| B2 | Date presets on Invoices and Reports (Today … This year = financial year, Custom) | Done | RPT-013 |
| B2 | Exports (PDF, Excel, CSV, Tally) include every matching invoice, with the business, dates, count and time at the top | Done; **Needs hand test** | RPT-014 |
| B2 | Status badges always have words | Done (since the redesign) | `StatusChip` |
| B3 | All money maths in integer paise (`Paise`, `LineMoney`, `DocumentMoney` in `lib/money.dart`); one rounding rule written in `money.dart` and `NOTES.md` (CGST = tax ÷ 2 half-up, SGST = tax − CGST); PDF rate-wise lines are sums of lines | Done | `test/money_test.dart` (5% on ₹101, 3 × ₹33.33 @ 18%, 0%, mixed rates, ₹1.25 crore) |
| B3 | `save_invoice` repeats the maths and refuses a mismatch from this app; older versions are recalculated; saved invoices keep their amounts | Done (tested live) | `supabase/tests/20261127_cr25b_b3_regressions.sql` |
| B4 | Privacy Notice `/privacy` and Terms `/terms`, linked from the website footer, sign-up, login and Settings | Done as **drafts: a lawyer must review them before launch**; the owner's details are placeholders (`NOTES.md`) | `website/privacy.html`, `website/terms.html` |
| B4 | Unticked consent box at sign-up; `consents` table (time, version, web/Android, IP, device); one-time "We've updated our Privacy Notice" screen | Done (tested live in SQL); **Needs hand test** of a real sign-up | AUTH-017, AUTH-018 |
| B4 | Settings → Your data and privacy: Download my data (ZIP: JSON, Excel, every invoice PDF; 24-hour link), Correct my data, Nominate a person, Raise a concern (30-day due date, status), grievance contact, Delete my account (30 days' grace, a login cancels it, day 31 deletes everything) | Done (deletion tested live with made-up logins and a moved clock); **Needs hand test** of the download | SEC-008…010; `supabase/tests/20261127_cr25b_b4_regressions.sql` |
| B4 | Daily clean-up (sign-ups never completed after 30 days, deletions on day 31, audit entries anonymised after a year, exports after 7 days) | Done: `privacy-daily` deployed and scheduled at 03:00 IST | `cron.job` in Supabase |
| B4 | `docs/SECURITY.md`, `docs/BREACH-RESPONSE.md`, web storage notice, optional fields marked "(optional)" | Done (breach-plan names are placeholders) | SEC-011 |
| B4 | Raise a concern emails the grievance contact | **Not started**: needs an email service (super admin change request) | `NOTES.md` |
| B5 | Nightly encrypted backup workflow (02:30 IST, database and every Storage file, gpg AES-256, R2 daily + monthly, keep 30 + 12, size check) and `docs/RESTORE.md` | **Done**: the first real backup passed on 16 Dec 2026 (run 49753817964, started by hand): dumped, encrypted, uploaded to R2 and the uploaded size matched. Two faults fixed on the way: the Supabase tool version is now pinned (f9f32ce) and the helper scripts start through bash (70cd43b). A run started by the schedule hasn't passed yet; the restore test is the next row | `.github/workflows/nightly-backup.yml`, `tool/backup/` |
| B5 | One tested restore into a test Supabase project | **Not started**: needs the owner's test project. B5 is not Done until this passes | `docs/RESTORE.md` |
| B5 | Download my backup on More → Sync and backup, with the last download date on this device | Done; **Needs hand test** | SYNC-008 |
| — | Test plan: 27 new cases; Known Issues KI-01/KI-02 marked fixed | Done | `docs/Simplek_Test_Plan.xlsx` |
| — | Version 1.5.0 (build 20261128) | Done; APK not built yet | Login screen; Settings |

## Change request of 26 Nov 2026: login, sign-up, log-out and fingerprint fixes (`docs/CHANGE_REQUEST_2026-11-26_LOGIN_FIXES.md`)

In version 1.5.0 (build 20261128), with part B. No database change.

| # | Change | Status | Where to check |
|---|---|---|---|
| L1 | Fingerprint only when the app opens with a saved login or after 45 s in the background; never after a password or email-link login; per account; offer once per account; no "Log in with password instead" loop | Done (widget tests); **Needs hand test** on the phone (test 4 below) | `lib/app_lock.dart`; `test/login_fixes_test.dart` |
| L2 | Pending sign-up kept with email and time; used only for that email, < 24 h, no password yet, from the email link; otherwise deleted; "Cancel and log out" on Set your password | Done (tests); **Needs hand test** (tests 3, 5) | `PendingSignup`, `pendingSignupApplies` |
| L3 | `password_set` in metadata; an existing account gets "You already have a Simplek account. You're now logged in." and Home; set-up whenever an owner has no profile (not accountants with shared businesses); set-up never overwrites a saved profile; Log out on set-up; straight to Home after set-up | Done (tests for the rules); **Needs hand test** (tests 2, 5) | `isExistingAccount`, `needsBusinessSetup`, `_finish` |
| L4 | One log-out for every button: warns about unsynced items (kept), logs out even offline, clears the old business profile, files, terms, view, choices and pending sign-up, closes every screen; a different account signing in clears the previous one first | Done (test: the next account sees a blank profile); **Needs hand test** (test 1) | `lib/session.dart` |
| L5 | Plain sign-up email errors (rate limit, other); "Open the link on this phone…" | Done | Sign-up, Check your email |
| L5 | Custom SMTP and redirect URLs in Supabase | **Owner's step** | `NOTES.md` |

Hand tests on the phone (Android), from the change request:
1. Log in as account A, log out → login screen; log in as B → none of A's business details.
2. Start sign-up on the phone for an email that already has an account, tap the link on the phone → "You already have a Simplek account", Home; no password or set-up page; the profile is unchanged.
3. Start sign-up on the phone, then log in as another account → normal Home, no "Set your password".
4. Quick unlock on: password login → no fingerprint; close and reopen the app → fingerprint once.
5. On "Set your password" and "Set up your business", Cancel and Log out work.

## Change request of 26 Nov 2026: super admin panel (`docs/CHANGE_REQUEST_2026-11-26_SUPER_ADMIN.md`)

In version 1.5.0. Database migrations `20261127000005`–`20261127000007` and
the edge functions `admin-reset-password` and `admin-integration-test` are
committed and pass the rolled-back rehearsal on the live database, but are
**not applied yet** (the owner runs `supabase db push` and the function
deploy; see the final report). Until then the app hides everything that
needs them.

| # | Change | Status | Where to check |
|---|---|---|---|
| S0 | Web only at `#/admin`; "page not found" for everyone else; super admins in `super_admins`; two-step login (TOTP) required; ADMIN badge and sidebar | Done (SQL test: a non-admin or an admin without two-step can call no admin function and read no admin table); **Needs hand test** after the owner adds himself | `lib/admin_pages.dart`; `supabase/tests/20261127_super_admin_regressions.sql` |
| S1 | Dashboard: businesses, sign-ups, invoices, usage, needs attention | Done; **Needs hand test** | Admin → Dashboard |
| S2 | Businesses: search, filters, paging, detail, change plan, notes, suspend/reactivate, support view (read-only, logged, banner), start deletion, download business data | Done; **Needs hand test** | Admin → Businesses |
| S3 | One email = one account ("This email already has an account"); Reset password gives a temporary password once and forces "Set a new password" at the next login | Done (SQL test, widget test for the forced page); **Needs hand test** | Admin → Users; `ForcedPasswordPage` |
| S4 | Plans: Free 250 invoices (deleted ones count, drafts don't), usage on Settings and Home at 80%, limit dialog, enforcement only when the platform switch is on | Done (SQL test both ways); **Owner to confirm** "250 in total or per month" | Settings → Your plan; Admin → Plans |
| S5 | Integrations: email (SMTP/Brevo), WhatsApp, Razorpay; secrets in Vault, shown masked; Test buttons | Done; **Owner's step**: create the accounts and enter the keys | Admin → Integrations |
| S6 | Platform settings (sign-ups open, notice banner, support contact, enforce limits) and the audit log with filters | Done; **Needs hand test** | Admin → Settings, Audit log |
| S7 | Privacy Notice line about authorised staff; support view logged | Done | `website/privacy.html` |

Screenshots of the admin pages: not taken against live data (the migrations
aren't applied yet). Take them after the `db push`.

## Change request of 26 Nov 2026: Tally (`docs/CHANGE_REQUEST_2026-11-26_TALLY.md`)

In version 1.5.0. Migration `20261127000008_tally_export.sql` and the edge
function `tally-export` are committed and tested, **not applied or deployed
yet** (same owner step as the super admin migrations). Until then "Export
for Tally" says "Tally export is not available yet".

| # | Change | Status | Where to check |
|---|---|---|---|
| T0 | The old one-line `_exportTallyXml` and "Export TallyPrime XML" removed | Done (test) | `test/tally_test.dart` |
| T1 | The kit's exporter as the `tally-export` edge function; owner or accountant with view access; returns the XML and the check summary | Done (19 exporter tests) | `supabase/functions/tally-export/` |
| T2 | Many items, GST rates, services, non-GST, partial payments, ledger-lines switch; the kit's XML structure kept exactly | Done (tests compare with the kit's samples) | `tally_test.ts`; `NOTES.md` (differences) |
| T3 | `tally_exports`, `tally_settings`, export data, renames in `audit_log` | Done (SQL test, rolled-back rehearsal on the live database) | `supabase/tests/20261127_tally_regressions.sql` |
| T4.1 | Reports → Export for Tally: dates, Sales/Receipts, check summary, matches Reports, voucher list with "already exported", red deleted-after-export warnings, Download for Tally | Done; **Needs hand test** after deploy | Reports → Tally |
| T4.2 | Settings → Tally settings: company, per-rate names, units, ledger-lines switch, "Standard: …", Save and Reset top and bottom, rename log | Done; **Needs hand test** after deploy | Settings → Tally settings |
| T4.3 | "How to import into TallyPrime" help panel | Done (widget test) | Both Tally screens |
| T5 | Sample files from a test business | Done; **Owner to import one into TallyPrime** | `docs/tally-samples/` |

Tests: `node --test supabase/functions/tally-export/tally_test.ts` (19 pass),
`flutter test` (183 pass), the SQL rehearsal of all migrations and tests.

## Change request of 26 Nov 2026: "made with Simplek" in the PDF footer (`docs/CHANGE_REQUEST_2026-11-26_INVOICE_FOOTER.md`)

In version 1.5.0.

| # | Change | Status | Where to check |
|---|---|---|---|
| F1 | Footer: "This is a computer-generated invoice, made with **Simplek**." ("quotation" on quotations); only "Simplek" links to https://simplek.in (`kSimplekWebsite` in `document_text.dart`); 8 pt muted, "Simplek" bold ink, no underline, one line; tagline above and "Page x of y" below kept | Done (tests: one link on GST, non-GST and quotation PDFs, one per page on a multi-page invoice; checked on screen) | `lib/document_pdf.dart` footer; `test/invoice_footer_test.dart` |
| F2 | Tapping "Simplek" opens the website in a phone and a computer PDF viewer | **Needs hand test** | Any invoice PDF |

## Change request of 19 Nov 2026, change 2: "Forgot password?" (`docs/CHANGE_REQUEST_2026-11-19.md`)

Postponed until Simplek could send its own email; built on 27 Nov 2026 after the owner set up Gmail SMTP. In version 1.5.1 (build 20261129). No database change.

| # | Change | Status | Where to check |
|---|---|---|---|
| P1 | "Forgot password?" under the password box on the login screen (phone and web), and on the fingerprint lock screen (logs out, then opens the reset page with the account's email) | Done (widget and source tests) | Login screen; lock screen |
| P2 | Screen A "Reset your password": email filled in from the login screen, checked, **Send code**; always "If an account exists for this email, we've sent a code" | Done (widget test); **Needs hand test** (real email) | Login → Forgot password? |
| P3 | Screen B "Enter the code": digits only, paste, one-time-code autofill; 6–10 digits (live codes are 8); **Resend code** after a 60 s countdown; **Change email**; 5 wrong codes, then a new code is needed | Done in code; **Needs hand test** (needs a real code) | The email from P2 |
| P4 | Screen C "Set a new password": rules shown first (8+ characters, a letter and a number), eye button, Confirm; then "Password changed" and Home, logged in; the old password stops working. A reset link lands on the same screen | Done (widget tests); **Needs hand test** | After P3 |
| P5 | Plain messages: wrong or expired code (Supabase can't tell them apart), "Please wait a minute and try again", no internet; never the raw error | Done (unit tests) | `test/password_reset_test.dart` |
| P6 | Settings → Login → **Change password** (same screen C) | Done (widget test); **Needs hand test** | Settings |
| P7 | Owner's step: the "Reset password" email template must contain `{{ .Token }}` (text in `NOTES.md`) | **Not started** (owner, Supabase dashboard) | Supabase → Authentication → Emails → Templates |

Tests: `flutter analyze` clean; `flutter test` (see the commit); `test/password_reset_test.dart`; the layout test now covers the three new screens at every width.

## 13 Dec 2026 work list (`docs/CHANGE_REQUEST_2026-12-13_ALL.md`)

### Part 0: the 11–13 Dec work on disk, committed

Live in version 1.5.2 (build 20261213), pushed 13 Dec; deploy passed. Before committing: `flutter analyze` clean, `flutter test` 206 pass.

| # | Change | Status | Where to check |
|---|---|---|---|
| D1 | Motion: ease-out timing, 40 ms list stagger, 96% press, menus open under their button; same on the website | Done; **Needs hand test** (feel) | Any list or menu; the website |
| D2 | More: "Your business" and "Account" groups, one sky icon tone; Delete my account last and in red | Done; **Needs hand test** | More; Your data and privacy |
| D3 | Buttons: spinner then check on Save business profile, shake on a wrong reset code, "Copied" | Done; **Needs hand test** | Settings; Forgot password; Admin → Users |
| D4 | App feel: firmer buzz when a task finishes; search and reports say what to try next | Done; **Needs hand test** (phone) | Save an invoice; Search |

Note: another tool committed the first motion piece (`afbd909`) in this folder at the same time, and `lib/motion.dart` and `lib/app_theme.dart` landed in the docs commit `cff3c6e`. The code is the tested code; only those two commit labels are mixed.

### Part 1: prices and plans (`docs/CHANGE_REQUEST_2026-11-29_PRICING.md`)

| # | Change | Status | Where to check |
|---|---|---|---|
| P1 | Free = first 50 invoices in total (deleted count, drafts don't); Unlimited = ₹99 a month or ₹999 a year; limit message from the plan; enforcement stays off | Done (migration `20261213000000` applied live after a backup; SQL test `20261213_pricing_regressions.sql` and all 12 SQL files pass; Flutter plan tests at 50) | Settings → Your plan; Admin → Plans |
| P2 | Website pricing words | Done 13 Dec (checked: meta, hero line, cards, "₹999 a year: just ₹83 a month · Save 16%") | simplek.pages.dev → Pricing |
| P3 | "Coming soon on Google Play" pill (hero and footer), not a link; "Android app coming soon" | Done (checked at 1440, 900, 390 px) | Website hero and footer |
| P4 | support.simplek@gmail.com: footer, "How do I get help?", Privacy Notice and Terms; Admin support contact | Done | Website footer and FAQ; legal pages |
| P5 | Terms section 5: plan facts, billing rules still a placeholder | Done | `/terms` |

### Part 2: sixteen changes C1–C16 (`docs/CHANGE_REQUEST_2026-12-13_ALL.md`)

**Live in version 1.5.4 (build 20261215), pushed 13 Dec 2026; deploy passed** (version.json checked; the web login shows the tour points). The first two deploy runs stopped at Test because the C15 test could not find the icon font on the Linux build machine; fixed in the test only, and nothing broke for users (1.5.3 stayed live until then). APK: `build/app/outputs/flutter-apk/app-release.apk` (72 MB). Before the push: `flutter analyze` clean, `flutter test` 282 pass (25 skipped: screenshot and opt-in tests), and all SQL tests pass in a rolled-back rehearsal. Each migration was applied live after a backup (`backups/20261213d`–`j`), and its own SQL test was run on the live database.

| # | Change | Status | Where to check |
|---|---|---|---|
| C15 | New invoice screen tidy-up: item cards with badge and type, one Qty \| Rate \| GST row, Rate with 2 decimals, small customer pencil, dates in full, no helper lines | Done (tests at 360 px); **Needs hand test** | New invoice; New quotation |
| C13 | The invoice and quotation number is filled in on a new document; a number taken meanwhile is explained, never changed silently | Done (SQL and widget tests); **Needs hand test** | New invoice |
| C14 b | Draft invoices | Done; **Needs hand test** | Save as draft; Invoices → Drafts |
| C14 a | "Leave without saving?" before losing what was typed | Done; **Needs hand test** | Back from a half-filled form |
| C14 c, d | A new invoice is kept on the device; "Unfinished invoice" offered next time; log-out counts it | Done (tests); **Needs hand test** | Start an invoice, close the app, open it again |
| C1 | After recording a payment: "Payment of ₹… recorded for INV/…", then back | Done; **Needs hand test** | Record payment |
| C2 | A clear WhatsApp and email message for invoices (balance due or paid in full) | Done (tests) | Invoice → Share |
| C3 | Quotation message; quotations valid for 6 days by default (Settings) | Done (migration `20261215000000`) | Settings → Quotations valid for; quotation share |
| C4 | Shorter PDF names that start with the customer (`Ravi_Invoice_INV-2026-27-28.pdf`) | Done (tests) | Download or share a PDF |
| C9 | Ten invoice colour themes on white paper; old themes moved to the nearest | Done (contrast tests; migration `20261215000001`); **Needs hand test** (look in the PDF) | Settings → Invoice colours; a PDF |
| C11 | View invoices (and quotations) for an item, with totals, period, customer and status filters | Done (migration `20261215000002`, SQL test) | Items → ⋮ → View invoices for this item |
| C12 | Home greeting by the time of day | Done (tests) | Home |
| C7 | Fingerprint lock only after 30 minutes away (Immediately / 5 / 30 / 60 minutes) | Done (tests); **Needs hand test** (phone) | Settings → App lock |
| C10 | One PAN = one account: PAN required, from the GSTIN for GST businesses, refused if used; asked before the next invoice when missing; Admin lists shared PANs; Privacy Notice 1.1 | Done (migration `20261215000003`, SQL and widget tests); **Needs hand test** | Settings → Business profile; set-up; Admin → Businesses |
| C6 | Set up later for the business set-up; Home banner; the minimum before a first invoice or quotation | Done (migration `20261215000004`, tests); **Needs hand test** | Sign up → Set up later |
| C5 | Accountant invite (email, WhatsApp, SMS), single-use 7-day link, status, Resend, Remove with email; My clients for accountants | Server done (migration `20261215000005`, SQL test); app done (tests). Function deployed by the owner 19 Dec. **Still needed:** the invite email template (NOTES.md). **Needs hand test** | More → Accountant access; My clients |
| C8 | Super admin with email and password only: password step with a 15-minute lock after 5 wrong passwords, every try logged, login alert email; SECURITY.md | Server done (migration `20261215000006`, SQL test); app done. Alert function deployed by the owner 19 Dec; **the email needs** Admin → Integrations → Email | `/app/#/admin` |
| C16 | Welcome tour: four screens before login the first time on a phone; More → Help → Take the tour; the four points beside the web login on wide screens | Done (tests at 360 and 390 px; screenshots); **Needs hand test** (phone, first install) | Fresh install; More → Help |

### Part 3: website part 2, new pictures and "See it in action" (`docs/WEBSITE_CHANGE_REQUEST_2026-11-29_DEMO.md`)

Website only; the app is unchanged (still 1.5.4). Checked locally in Chrome at 1440, 1024, 768 and 390 px: no sideways scrolling, no overlapping text, no console errors. Tested: the toggle, step clicks, arrow keys, Previous/Play/Pause/Next, auto-play every 4.5 s, pause on hover, only the current and next pictures loading, full-size view and the sample PDF. Before the push: `flutter analyze` clean, `flutter test` 282 pass (24 skipped).

| # | Change | Status | Where to check |
|---|---|---|---|
| D1 | One command makes every picture from the real app: `dart run tool/website_screens/make.dart` (in `website/README.md`). Malnad Kitchen sample data only, made-up customers, masked account number, a UPI ID that can't take money. 12 screens + invoice page 1, WebP (each ≤ 120 KB, about 1 MB in all) and PNG; `website/sample-invoice.pdf` (56 KB) | Done | `website/screens/`; run the command again after a UI change |
| D2 | Hero: the new phone home screen and the new Malnad Kitchen invoice; "▶ See how it works" scrolls to the section and focuses its heading; "How it works" in the top menu | Done | simplek.pages.dev, top of the page |
| D3 | "See it in action": Mobile app / Web app toggle, six steps each, auto-play, controls, keyboard, swipe, pause on hover, focus and off screen, reduced motion, lazy pictures, printed-invoice strip with full-size view and the PDF download | Done; **Needs hand test** on an Android phone (swipe) and a Lighthouse run (not available on this PC) | simplek.pages.dev → How it works |
| D4 | Old `app-home.*` and `invoice-sample.*` removed, and the old Malabar Traders sample generator (`test/website_sample_test.dart`) | Done | — |
| — | Optional 25–30 s MP4 for WhatsApp/Instagram | Not started (optional; no video tools on this PC) | — |

### Part 4: website part 3, all-new website text (`docs/WEBSITE_CHANGE_REQUEST_2026-11-29_CONTENT.md`)

Website only; the app is unchanged (still 1.5.4). Every claim was checked against the app; the lines changed or left out are in `NOTES.md` → "Website claims". Checked locally in Chrome at 1440, 1024, 768 and 390 px: no sideways scrolling, no overlapping text, no console errors; the comparison table scrolls sideways on phones with its first column fixed, and the invoice markers stay in place at every width. Before the push: `flutter analyze` clean, `flutter test` 287 pass (24 skipped).

| # | Section | Status | Where to check |
|---|---|---|---|
| 0 | Page title and Google description | Done | Browser tab title |
| 1–3 | Menu (How it works, Features, Who it's for, Pricing, Questions), new hero text, quick-facts strip | Done | Top of the page |
| 4 | "See it in action" now at `#how-it-works`; `#demo` still works | Done | simplek.pages.dev/#demo |
| 5–6 | Who it's for (6 cards); GST or not (2 cards). The "switch to GST later" line is left out until Part G is live | Done | #who, #gst |
| 7 | GST worked out for you: two worked examples, checked against `lib/money.dart` by `test/website_gst_examples_test.dart` | Done | #gst-example |
| 8 | Nine feature groups. The offline line is left out until Part O and the Play Store app are live | Done | #features |
| 9 | Your invoice, explained: 8 markers on the sample invoice and the list. The sample now shows terms and a description (pictures and PDF made again) | Done | #invoice |
| 10–11 | Comparison table; Start billing in three steps | Done | #compare, #start |
| 12–14 | Pricing line about deleted invoices and drafts (already there); Safe and private; Why the name Simplek (kept) | Done | #pricing, #safe, #name |
| 15 | 19 questions in four groups, and FAQ data for Google (`test/website_content_test.dart` keeps the two the same). The offline and GST-switch questions are left out until those features are live | Done; **Needs hand test:** Google Rich Results test on the live page | #faq |
| 16–17 | Final call to action; four-column footer | Done | Bottom of the page |
| — | Lighthouse on mobile (Performance, Accessibility, SEO ≥ 90) | **Needs hand test**: Lighthouse isn't available on this PC; run PageSpeed Insights on simplek.pages.dev | — |

### Part 5: switch to GST later and the offline phone app (`docs/CHANGE_REQUEST_2026-11-29_OFFLINE_AND_GST_SWITCH.md`)

#### Part G: "My business is now registered under GST"

For version 1.6.0 (build 20261216). Before the push: `flutter analyze` clean, `flutter test` 297 pass (24 skipped), the Tally function's tests pass (20, with Node), and all 21 SQL tests pass in a rolled-back rehearsal. Migration `20261216000000_gst_switch` was applied live after a backup (`backups/20261214_before_gst_switch_*`), and its SQL test was run on the live database. Existing documents were filled in: 34 tax invoices, 10 plain invoices, 3 quotations.

| # | Change | Status | Where to check |
|---|---|---|---|
| G1 | Settings → Tax and numbering: "Registered under GST now?" → "Switch to GST invoices": the note (must be ticked), GSTIN with check digit as you type, Verify (must be Active; legal name, status, state shown), type, date of registration (from the lookup or chosen), state from the GSTIN; then "Done. Your next invoice will be a tax invoice." with the items that have no HSN/SAC or GST rate. Owner only; logged | Done (widget and SQL tests); **Needs hand test** with a real GSTIN on a plain test business | Settings → Tax and numbering |
| G2 | Each invoice and quotation remembers whether it's a GST one; PDF, invoice view, Edit ("stays a plain invoice"), delete/edit warnings, Download my data, GSTR-1 and Tally use the invoice's own flag; numbering carries on | Done (SQL test: 3 plain + 1 tax invoice, GSTR-1 lists only the tax one); **Tally: the owner deploys `tally-export` again** (`NOTES.md`) | Invoices; Reports → GSTR-1; Tally |
| G3 | No switching back in the app: "Need to turn GST off? Email support.simplek@gmail.com". Admin → business → "Switch back to plain invoices" (reason, logged; invoice flags unchanged) | Done (SQL test) | Settings; Admin → Businesses |
| G4 | Tests: switch with 3 invoices, invoice 4 is a tax invoice, GSTR-1 and Tally; no switch without the tick, a valid GSTIN and an Active lookup | Done | `supabase/tests/20261216_gst_switch_regressions.sql`, `test/gst_switch_test.dart`, `tally_test.ts` |
| G5 | Website: the line on the "Not registered under GST" card and the question "I registered for GST after I started. What happens?" | Done | simplek.pages.dev → #gst, #faq |

#### Part O: the phone app works fully offline (pushed in steps)

Version 1.7.0 (build 20261217) carries O1–O6. Before each push: `flutter analyze` clean and `flutter test` passing (325 pass, 24 skipped, at O5); the web build works. The APK is `build/app/outputs/flutter-apk/app-release.apk`. **Not done:** uploading while the app is closed (Android `workmanager`); see `NOTES.md`. **Needs hand test** on a real Android phone (change request O7): airplane mode on a fresh day, 3 invoices, a customer, a payment and a shared PDF, then back online; and two devices (the phone offline makes `P1-01` to `P1-03` while the web app makes `/24` and `/25`).

O4: migration `20261216000003_offline_convert` applied live after a backup (`backups/20261214_145411_before_offline_convert_*`); all 25 SQL tests pass in a rolled-back rehearsal, and its SQL test was run on the live database.

O2: migration `20261216000002_device_series` applied live after a backup (`backups/20261214_143201_before_device_series_*`); its SQL test was run on the live database.

O1: `flutter analyze` clean, `flutter test` 303 pass (24 skipped), the web build passes, and all 23 SQL tests pass in a rolled-back rehearsal. Migration `20261216000001_offline_copy` was applied live after a backup (`backups/20261214_142603_before_offline_copy_*`), and its SQL test was run on the live database.

| # | Change | Status | Where to check |
|---|---|---|---|
| O6 | Website: the question "Does Simplek work without internet?" (on the page and in the FAQ data for Google), and the line "Works offline on Android. Bill anywhere. It uploads by itself when you're back online." under "Phone and computer, in step". The GSTIN line already says what the app does (format and check digit as you type, verify online), so it is marked checked with no change. There was no "Keeps working on a weak connection" line to replace. | Done (`test/website_content_test.dart` now requires both lines) | simplek.in: Features and Questions |
| O5 | Showing the state on the phone: a small banner "Offline · 3 invoices, 1 payment waiting to upload" above the bottom bar (tap → Sync and backup); a cloud icon with the word "Waiting" on each invoice or quotation not uploaded yet; "All changes uploaded" for 2 seconds after an upload; Sync and backup lists what waits ("Upload now") and what the server refused, with the reason and **Edit and retry**, or "Keep theirs / Use mine" for an invoice changed on another device; sharing a PDF offline says once "You're offline. WhatsApp and email will send it when you're back online." | Done (`test/offline_status_test.dart`); **Needs hand test** on a real phone in airplane mode (the banner, the Waiting mark, then back online → "All changes uploaded") | Android app: bottom of every screen; Invoices; More → Sync and backup |
| O4 | Saves work offline on the phone and upload by themselves: new and edited invoices (with the phone's number), drafts, deletes, quotations, converting a quotation (to the phone's series, online too), customers and items (add, edit, archive) and payments are kept in the phone's copy and queued; the queue uploads in order (customers and items, invoices, conversions, payments, edits, deletes) when the app opens, comes back to the screen, the phone comes back online, and every 15 minutes while the app is open; an upload sent twice never makes two; the phone counts its own invoices for the plan limit (only while limits are enforced) and checks before a phone-series invoice online; an edit over a newer server copy waits for "Keep theirs / Use mine", with both copies in the audit log | Done (`test/offline_writes_test.dart`, `test/offline_upload_test.dart`, `supabase/tests/20261216_offline_convert_regressions.sql`, and the edit check in `20261216_device_series_regressions.sql`); **Not done: uploads while the app is closed (`workmanager`)**, see `NOTES.md`; **Needs hand test** in airplane mode: 3 invoices, a customer and a payment, share a PDF, then back online → all upload in order with the same numbers | Android app |
| O3 | Reads work offline on the phone: the invoice and quotation lists (filters, search, order), opening an invoice or quotation (PDF, share), a customer's history, Home totals and Reports (summary, weeks, customer-wise, item-wise, B2B/B2C) are worked out from the phone's copy with the server's rules, with "Offline · as of 29 Nov, 10:15 pm". Customers and Items lists already read the full copy (O1). The GSTR-1 checks, documents issued and the exports need internet | Done (`test/local_totals_test.dart` and its twin `supabase/tests/20261216_local_totals_regressions.sql`: the same invoices give the same Home totals, summary, customer and item reports on the phone and the server); **Needs hand test** in airplane mode | Android app: Home, Invoices, Quotations, Reports |
| O2 | Each phone has its own invoice series: the server gives each install a code (P1, P2…); the phone numbers invoices INV/2026-27/P1-01… and quotations QTN/2026-27/P1-01… itself, online or offline, starting again at 01 on 1 April; shown once: "This phone has its own invoice series, P1"; the web keeps the main series; the server refuses unknown series and duplicates; phone invoices are never refused for the plan limit; Settings → Tax and numbering and Admin → Businesses list each series with device, last number and last seen; Reports → Documents issued (and its Excel sheet) lists each series from first to last with counts | Done (`test/device_series_test.dart`, `supabase/tests/20261216_device_series_regressions.sql`: two phones P1 and P2, web /01–/03 beside P1-01–P1-02, unknown series, duplicate, plan limit, edit conflict, documents issued); **Needs hand test** on two Android phones and the web | New invoice on the phone; Settings; Admin; Reports |
| O1 | A real database on the phone: one SQLite database per account with every customer, item, invoice (with items), quotation (with items) and payment; full download after login with a progress bar "Getting your data ready for offline use…", then only what changed (on open, on return to the app, on a change from the server); offline lists and search read the full copy; log-out forgets the copy but keeps what waits to upload | Done (`test/offline_copy_test.dart`, `supabase/tests/20261216_offline_copy_regressions.sql`); **Needs hand test** on an Android phone: first login shows the progress, then airplane mode → Customers and Items still list everything | Android app |

### Part 6: the iPhone app (`docs/CHANGE_REQUEST_2026-12-13_ALL.md`, Part 6)

iOS apps can only be built on a Mac, and publishing needs the owner's Apple Developer account, so this Part is checked by GitHub's macOS machines (`.github/workflows/ios.yml`) and finished by the owner (`NOTES.md`, "Owner's to-dos: iOS").

| # | Change | Status | Where to check |
|---|---|---|---|
| I1 | iOS project ready: bundle ID `in.simplek.app`, name Simplek; icons at every size from the Simplek icon (without its own rounded corners, as iOS rounds them); a navy launch screen; Info.plist texts for Face ID ("Unlock Simplek with Face ID"), camera, photos and saving to Files; the `simplek://login-callback/` link; WhatsApp, SMS, email and UPI link queries; Sync and backup says uploads run while the app is open | Done, checked by the simulator tests in `ios/RunnerTests`. **Not done:** background app refresh (as on Android), and the back swipe on the invoice and quotation screens (the back arrow works and asks; see `NOTES.md`). **Needs hand test** on a real iPhone via TestFlight: Face ID, sharing, printing, Files, the picture picker, airplane mode | `ios/`, GitHub Actions → iOS app |
| I2 | `.github/workflows/ios.yml` on a macOS machine: build without signing, tests on an iPhone simulator, the unsigned build kept as an artifact; on pushes to `master` and by hand. Signing and upload to TestFlight switch on when the owner adds the six secrets | Unsigned build and simulator tests: **Done**, green on 14 Dec 2026 (run 49270161049, macOS 26 with the newest stable Xcode; macOS 15's Xcode was too old for the iOS 26 SDK that `connectivity_plus` and the App Store need). A failed build now prints its last 60 lines on the run's page. TestFlight: **Not started**, needs the owner's Apple account and secrets | GitHub → Actions → iOS app |
| I3 | The iPhone app doesn't sell the plan: one `sellsPlanInApp` switch; no Upgrade button on the plan card, and at the limit only "You've used your 50 free invoices." with Close. Delete my account is reachable on the iPhone (More → Settings → Your data and privacy). App Review notes, the Privacy Notice URL and the App Privacy draft are in `NOTES.md`. Note for Google Play's billing rules added | Done (`test/ios_rules_test.dart`); **Needs hand test** on an iPhone at the limit | iPhone app: Settings → Your plan |
| I4 | The owner's iOS to-do list (Apple Developer Program, App Store Connect app, API key and certificate as GitHub secrets, demo login for the reviewer, App Privacy and screenshots, TestFlight then review) | Done in `NOTES.md`; the steps themselves are the owner's | `NOTES.md` → "Owner's to-dos: iOS" |

### Owner's answers of 14 Dec 2026 (chat; `NOTES.md` → "Owner's answers to the open questions")

Migrations `20261217000000_gst_off_no_invoices`, `20261217000001_pan_allowed_shares` and `20261217000002_quotation_customer_gstin` were rehearsed in a rolled-back transaction, applied live after a backup (`backups/20261214_225308_before_gst_off_pan_quote_gstin_*`), and their SQL tests were run on the live database. Version **1.8.0 (build 20261218)**. A1, A4, A5, A9 and A10 were pushed first (`flutter analyze` clean, `flutter test` 336 pass, 24 skipped); A7 and A8 follow with the version.

| # | Change | Status | Where to check |
|---|---|---|---|
| A1 | A GST business with no invoice yet (drafts and deleted ones count, and none waiting on the phone) turns GST off itself: Settings → Tax and numbering → "Turn GST off", with a confirmation; logged. After the first invoice, support does it as before | Done (SQL test live, widget tests); **Needs hand test** | Settings → Tax and numbering on a new GST account |
| A2 | Default invoice colours stay Royal & Sky | Decision only | — |
| A3 | Paid PAN check: not now (no affordable service) | Decision only | — |
| A4 | Admin → Businesses: PANs used by more than one account get **Allow** / **Stop allowing**; allowed PANs are listed apart, and new accounts with them are accepted (only a one-way code of the PAN is stored) | Done (SQL test live); **Needs hand test** in Admin (allow the Malnad Kitchen PAN) | Admin → Businesses |
| A5 | Admin → a business → Plan: **Unlimited, free** (from today, no end date, with a reason, logged as a plan change) | Done; **Needs hand test** | Admin → Businesses → a business |
| A6 | Login and reset codes: 6 digits, valid 10 minutes | **Owner's step** in the Supabase dashboard (`NOTES.md`); the app already accepts 6 digits | Supabase → Authentication → Sign In / Providers → Email |
| A7 | Website pictures use the real Malnad Kitchen logo (UPI ID and signature stay made-up) | Done | simplek.pages.dev → How it works; the sample invoice |
| A8 | Android: changes kept on the phone upload in the background as soon as it is online, even when Simplek is closed (WorkManager; every 15 minutes as a safety net); the task stays out of the way while the app runs | Done; **Needs hand test** on a real phone | Airplane mode → make an invoice → close Simplek → airplane mode off → check the web app |
| A9 | iPhone: a swipe from the left edge goes back on the invoice and quotation screens, asking "Leave without saving?" when something was typed | Done (widget tests); **Needs hand test** on a real iPhone | New invoice on iPhone |
| A10 | Quotations keep the customer's GSTIN; the converted invoice keeps it (also offline); existing GST quotations filled from their customer when the name matches one customer | Done (SQL test live, unit test) | Quotation for a GST customer → Convert to invoice |
| A11 | iOS build started again | Done (pushes of 14 Dec) | GitHub Actions → iOS app |

### Prices with or without GST (owner's chat request, 14 Dec 2026)

Migration `20261217000003_prices_include_gst` was rehearsed with all 29 SQL test files (rolled back), applied live after a backup (`backups/20261214_232110_before_prices_include_gst_*`), and its test was run on the live database. Version **1.9.0 (build 20261219)**.

| # | Change | Status | Where to check |
|---|---|---|---|
| P1 | Each line on an invoice or quotation has **Rate is: Excl. GST / Incl. GST** (GST businesses only). Incl. GST: ₹3,000 at 18% = taxable ₹2,542.37 + GST ₹457.63 = ₹3,000; the card shows the split. The server works out the same paise and refuses a mismatch | Done (`test/prices_include_gst_test.dart`, `supabase/tests/20261217_prices_include_gst_regressions.sql` live); **Needs hand test** | New invoice → an item card |
| P2 | Settings → **Prices you enter: Exclusive of GST / Inclusive of GST** (default Exclusive). It sets the start for new lines and new items, saved for the business, so every device uses it | Done (unit test); **Needs hand test** | Settings, under "Quotations valid for" |
| P3 | Adding or editing an item asks **Price is: Exclusive / Inclusive of GST**, starting from the Settings choice; the item list shows "incl. GST"; picking the item sets the line's switch (an item saved before this follows Settings; the last price charged keeps its own choice) | Done (unit test); **Needs hand test** | Items → Add item; New invoice → pick it |
| P4 | PDFs (invoice, quotation, data export) show the rate before GST for an inclusive line (₹2,542.37), so Rate × Qty = Taxable value; amounts unchanged. Converting a quotation, duplicating and editing keep each line's choice (also offline) | Done (unit test, SQL test) | A PDF with an inclusive line |
| P5 | Tally export: an inclusive line's RATE is the rate before GST (amounts were already right) | Done in code and tests (`tally_test.ts`, 21 pass); Function deployed by the owner 19 Dec. **Needs hand test:** an import into TallyPrime | Reports → Tally export |

### The website on simplek.in (owner's chat request, 16 Dec 2026)

Version **1.9.1 (build 20261220)**. No database change. `flutter analyze` clean, `flutter test` 350 pass, 24 skipped.

| # | Change | Status | Where to check |
|---|---|---|---|
| W1 | The website and web app are published to the company's Cloudflare account, and simplek.in and www.simplek.in open them over https | Done (checked 16 Dec; every page the same as simplek.pages.dev) | https://simplek.in, https://simplek.in/app/ |
| W2 | Links in the app, the accountant invite and the Privacy Notice use simplek.in; the website's pages name simplek.in as their main address for search engines | Done in code and tests; the `accountant-invite` function deployed by the owner 19 Dec | Settings → Your data and privacy; invite an accountant by WhatsApp |
| W3 | Supabase allows sign-in links back to simplek.in/app | Done by the owner 16 Dec (redirect URLs and Site URL). **Needs hand test:** sign up and reset a password on simplek.in/app | Supabase → Authentication → URL Configuration |
| W4 | simplek.pages.dev sends every page to the same page on simplek.in, invite links included; the normal deploy goes only to the company account | Done (checked live 16 Dec) | https://simplek.pages.dev |
| W5 | www.simplek.in sends people to simplek.in (it opens the same site now) | Not started | Cloudflare → simplek.in → Rules |

### Accountant invite: prove the email first (owner's chat request, 19 Dec 2026)

Version **1.9.2 (build 20261221)**. No database change. `flutter analyze` clean, `flutter test` 351 pass, 24 skipped; function tests 27 pass.

| # | Change | Status | Where to check |
|---|---|---|---|
| V1 | Opening an invite link no longer signs anyone in by itself: for an email without a password, Simplek emails a sign-in link to the invited address first, and the invite is used only by someone signed in as that email. The business owner opening their own link is not let in | Done in code and tests (`supabase/functions/accountant-invite/accept_test.ts`, `test/c5_accountant_invites_test.dart`); **Owner's step:** deploy `accountant-invite` again. **Needs hand test:** invite a second email of your own, open the link, confirm by email | More → Accountant access → Give access |
| V2 | Accountant access → an accountant's menu → **Copy invite link** (owner's request, 19 Dec): copies the current link, and says Resend makes a new one | Done (1.9.3); **Needs hand test** | More → Accountant access → ⋮ |
| V3 | "This invite link is not valid" now says an older link stops when the invite is resent; a link with a full stop or other text stuck to its end still opens | Done (1.9.3, `test/c5_accountant_invites_test.dart`) | Open an old invite link |
| V4 | Resend invite emails again an accountant who never finished joining (Supabase's own invite); before, it sent nothing until Admin → Integrations → Email was set up | Done in code; **Owner's step:** deploy `accountant-invite` again. **Needs hand test**; if no email arrives, check Spam and Supabase → Logs → Auth | More → Accountant access → ⋮ → Resend invite |

## Change request of 20 Dec 2026, round 2 (`docs/CHANGE_REQUEST_2026-12-20_ROUND2.md`)

Every change is for the phone app and the web app. Screens are checked with
`tool/round2_check/check_test.dart` (the real app against the sample server,
Malnad Kitchen data) at 360, 390, 1024 and 1440 px, light and dark, and it
lists any overflow.

### Part A: bugs (version 1.9.4, build 20261223)

Before the push: `flutter analyze` clean, `flutter test` 382 pass (24 skipped), all 29 SQL tests pass in rolled-back runs on the live database. No database change.

| # | Change | Status | Where to check |
|---|---|---|---|
| R1 | Each invoice once in every list: rows are kept by id, so a page that repeats a row (an invoice saved between two pages, or the phone's offline copy serving the next page) adds it once, and "Show more" stops when a page only repeats rows. Rows that scroll into view no longer fade in (only the first screen animates). The owner's picture is a phone long screenshot: its 18 rows are the 10 invoices stitched twice at the seams where the orange button sits | Done (`test/round2_part_a_test.dart`: offline copy and server page together); **Needs hand test**: scroll the Invoices list on the phone | Invoices, Customers, Items, Quotations |
| R2 | Nothing drawn over rows: the floating Create / New customer / New quotation / Add item button shrinks to a round "+" once the list scrolls, and lists leave 112 px under the last row so it scrolls above the button | Done (widget test); **Needs hand test** | Any list, scroll down |
| R3 | Customer History: invoices open the invoice view (Share, Download, Record payment, Edit, Delete; drafts open to be finished), quotations open their preview, and a new Payments list opens each payment's invoice; also offline from the phone's copy | Done; **Needs hand test** | Customers → a customer |
| R4 | Dark mode: the address notice, Customer History totals and every notice, tile, chip and error use theme colours; orange and red text are lighter in dark mode and red is deeper on white, so all text is 4.5:1 or more. Locked fields (PAN, State from the GSTIN) are navy under white text in dark mode (they were pale with white text) | Done (`test/round2_contrast_test.dart`, screens checked) | Settings → Business address; Customer History; dark mode everywhere |
| R5 | A 6-digit PIN fills State, District and City/Town with no post office list. India Post's old district names map to the LGD names for every state (Shimoga → Shivamogga, Mysore → Mysuru…). City/Town is the taluk or the district HQ, editable. A PIN in two districts asks between those two only. No internet, failure or 5 seconds: the spinner stops and says "Couldn't find this PIN code. Choose the state and district yourself." | Done (tests, including the owner's 577201 and the full Karnataka list); **Needs hand test** with a live PIN. The customer form has one free-text address and no PIN field (see `NOTES.md`) | Onboarding, Settings, Business details (R8) |
| R6 | Items: the search box and All / Products / Services chips stay in full under the title (they used to scroll up under it); the same on Customers, Quotations and Invoices | Done (screens checked) | Items |
| R7 | Settings → Lock after: the label on its own line and the choice under it, full width; every Settings row checked at 360 and 390 px, light and dark | Done (widget test at 360 and 390 px, light and dark; Settings checked in `tool/round2_check`) | Settings → App lock (phone only) |

### Part B: screens (version 1.10.0, build 20261224)

Before the push: see the last line of this section. Database: `business_profiles.whatsapp` (R8), `home_summary` (R10) and `invoice_list` (R13), each applied live after a backup in `backups/`, each with its SQL test passing live.

| # | Change | Status | Where to check |
|---|---|---|---|
| R8 | More shows the business logo (or initials), the full name wrapping, GSTIN or town, and a pencil. The pencil (and the business card at the bottom of the web sidebar) opens a short Business details screen: name, phone, WhatsApp number (optional), address with the PIN fill, the login email read-only with "To change your login email, write to support.simplek@gmail.com", GSTIN and PAN read-only, one Save, and "All business settings →". Saved offline, it uploads when back online | Done (`test/round2_part_b_test.dart`, screens checked); **Needs hand test** | More → pencil; web: the business name at the bottom of the sidebar |
| R9 | Settings: invoice colours 3 per row on phones (5 on wide screens), even heights, names never cut, "Black & Grey" with "Best for printing"; a full-width "Preview sample invoice" button; one Save (top right and after the terms) that is on only after a change and covers due days, quotation days, GST pricing and terms; leaving with changes asks Save / Discard / Keep editing; App preferences apply at once with a ✓ Applied tick; offline save keeps the changes and uploads later | Done (tests at 360/390 px, light and dark, and at 130% text); **Needs hand test** | More → Settings |
| R10 | New Home: logo, greeting and name, search and refresh; navy To collect card with the Overdue / Not due yet bar (opens Reports) and New invoice; Create new (Quotation, Customer, Payment, Item); Today / Week / Month / Year / Custom with Sales ▲▼ against the period before, Collected (% of sales), Invoices (quotations); Last 7 days bars (today in orange, tap for the day, the web app switches 7 / 30 days); Needs attention (overdue invoices with Remind, quotations expiring in 2 days with Follow up, both opening WhatsApp with a ready message); Money in by method; Top customers and Best sellers; Recent invoices. Same totals as Reports, also offline | Done (`home_summary` SQL test live; `test/round2_home_test.dart` checks the phone's offline figures match it; screens checked); **Needs hand test**: Remind and Follow up on the phone | Home |
| R11 | Lists without letter boxes or icon tiles (Invoices, Customers, Items, Quotations, Customer History, Record payment picker, item history); names wrap, never "…"; second lines in full (Invoices: number · date · due date · status; Customers: mobile; Items: "Service · ₹2,500.00 · 18% GST" / "Product · NOS · ₹450.00 · 5% GST"); amounts on the right; Customers "₹… due" in orange or "All paid" in green; New invoice item cards show a small "Product" or "Service" tag | Done (screens checked at 360, 390, 1024, 1440 px, light and dark) | Every list; New invoice → choose an item |
| R12 | Invoice statuses everywhere are Unpaid · Part paid · Paid · Overdue · Draft (the Excel/CSV export, Customer History, item history, the website); small coloured text with a dot, no pill: Unpaid grey, Part paid orange, Paid green, Overdue red | Done (`test/round2_invoice_list_test.dart` checks the row and the list agree) | Invoices; Customers → a customer; Reports → export |
| R13 | Invoices list: search; chips All · Unpaid · Overdue · Part paid · Paid · Draft with counts; a date chip and a Customer chip (✕ clears); sort menu (Newest first, Oldest first, Amount high → low, low → high, Due date soonest, Customer A–Z); a strip such as "4 unpaid invoices · ₹28,100 due"; month headers; "● Overdue 12 days". Remembered while the app is open; served a page at a time by the server (`invoice_list`) and from the phone's copy offline | Done (`invoice_list` SQL test live; the phone's offline list gives the same answers); **Needs hand test** | Invoices |

### Part C: reports and GSTR-1 (version 1.11.0, build 20261225)

| # | Change | Status | Where to check |
|---|---|---|---|
| R14 | Reports: Summary card, search, and 20 reports (21 rows: Items by customer is under Customers and Items; 23 with R21's Stock group) in Sales, Customers, GST and Items, plus Exports; each with dates, search, tiles, a table with the first column and totals fixed, rows that open the invoice or customer, PDF / Excel / CSV and Send to accountant | Done (needs hand test) | Reports tab. Hand test: open Sale report, Dues with ageing and a Customer statement; share a PDF and an Excel file on the phone. Tests: `test/round2_reports_test.dart`, `supabase/tests/20261222_report_data_regressions.sql` |
| R15 | GSTR-1: month or quarter, Sale and Credit notes tabs, "Treat non-GST items as exempt", checks with Fix links, Excel / PDF / CSV and JSON (b2b, b2cl, b2cs, nil, hsn B2B and B2C, doc_issue) and IFF JSON, labelled beta; turnover setting in Business details | Done; JSON is beta until the accountant uploads a real month (steps in NOTES) | Reports → GSTR-1. Tests: `test/round2_gstr1_test.dart` |

### Part D: demo, website and help (version 1.12.0, build 20261226)

| # | Change | Status | Where to check |
|---|---|---|---|
| R16 | Live demo with no sign-up: Malnad Kitchen in memory, banner with Start free · Reset demo, outside actions say "This works after you sign up"; Try the demo on the website (hero, See it in action, final call to action), the welcome tour and the login page | Done (needs hand test) | simplek.in/app/?demo=1. Tests: `test/round2_demo_test.dart` (saves, and no request leaves the app); checked in the browser: no request to Supabase |
| R17 | Website badge row: No setup fee, Help on WhatsApp, Your data saved safely online; wraps on phones | Done; the WhatsApp badge shows once the number is set (R18) | Website hero |
| R18 | Ask on WhatsApp: website badge, Questions, pricing, footer and round button on phones; app More → Help → Chat with us on WhatsApp; all hidden until the number is set | Done; waiting for the owner's number (NOTES) | Admin → Platform settings → Support contact; `SUPPORT_WHATSAPP` in website/index.html |
| R19 | Two more website questions (plan ends, upgrade later), in the page and the FAQ data | Done | Website → Questions → Getting started. Test: `test/website_content_test.dart` |
| R20 | Website pictures remade from the current app (Home, lists, Reports, payment, new invoice, settings) and feature lines for payment reminders and reports for your accountant | Done, except the 4 pictures of the invoice PDF (they need Python, not on this PC; the invoice itself hasn't changed) and the GSTR-1 JSON line (waits for R15's test) | Website → See it in action, Features |

### Part E: simple stock (version 1.13.0, build 20261227)

| # | Change | Status | Where to check |
|---|---|---|---|
| R21 | Simple stock for products: Track stock on goods with opening stock, as-of date and low stock alert; invoices reduce it (drafts and quotations don't; deleting or editing puts it back); "Stock after this: −2" on the new invoice, with no block; Add stock (optional purchase date, supplier, bill number, value; a record only), Remove stock with a reason, Stock count; Items \| Inventory with Low / Out of stock / Below zero and search; each item's history; Stock summary, Stock movement and Low / out of stock reports; Home's Needs attention; works offline; accountants view only; demo stock | Done (needs hand test on a phone offline) | Items → Inventory; Reports → Stock. Tests: `test/round2_stock_test.dart`, `supabase/tests/20261226_stock_regressions.sql`; pictures: `tool/round2_check` (inventory, stock-history, stock-add, stock-remove, stock-count, item-stock, invoice-stock, report-stock) |
