# Simplek: instructions for Claude Code

Follow `BUILD-STANDARDS.md` (in this folder) in everything you build, unless the project's own
requirements say otherwise. The project's own requirements are:
- the owner's change requests in `docs/` (for example `CHANGE_REQUEST_2026-11-25.md` and
  `UI_REDESIGN_2026-11-25.md`);
- the owner's instructions in chat.

Where they differ from `BUILD-STANDARDS.md`, they win. Everything they don't mention follows
`BUILD-STANDARDS.md`.

## Work queue, in this order

**From 20 Dec 2026: next, do `docs/CHANGE_REQUEST_2026-12-20_ROUND2.md`** (R1–R21: bugs first,
then screens, reports and GSTR-1 JSON, the live demo and website, and simple stock). The 13 Dec file is done
(see `WEEKLY_SUMMARY_2026-12-13_TO_20.md`). Every change applies to the phone app and the web app.

**From 13 Dec 2026: work from `docs/CHANGE_REQUEST_2026-12-13_ALL.md`.** It's the owner's single
list of all remaining work, in order: commit the 11–13 Dec work, prices, 16 new changes (C1–C16),
website parts 2 and 3, switch to GST and offline, and the iOS app. It replaces the order of items
7–10 below. Items 1–6 are done.

**Urgent, do next:** `docs/CHANGE_REQUEST_2026-11-26_LOGIN_FIXES.md`. Finish the change you're on,
then fix log-out, sign-up, the stuck "Set your password" screen, set-up overwriting a saved business
profile, and the fingerprint asked after a password login. Then carry on with the queue below.

1. `docs/CHANGE_REQUEST_2026-11-25.md`: sign-up, customers, the business GST rule, the item
   picker, removing SKU, the description, the compact PDF, and the address with State/District.
   11 changes.
2. `docs/UI_REDESIGN_2026-11-25.md`: the new light, three-colour look for phone and web. Screen
   images are in `docs/design/`.
3. `docs/CHANGE_REQUEST_2026-11-25_STANDARDS.md`: deleting invoices with a GST warning, totals
   from all data, paisa-exact GST, privacy (DPDP), and nightly backups. 5 changes.
4. `docs/CHANGE_REQUEST_2026-11-26_SUPER_ADMIN.md`: the super admin panel (web only), plans with
   250 free invoices (deleted ones still count), usage tracking, one email = one account,
   temporary-password reset, and the email, WhatsApp and Razorpay settings. Design:
   `docs/design/AdminDashboard.png`.
5. `docs/CHANGE_REQUEST_2026-11-26_TALLY.md`: replace the stub Tally export with the owner's proven
   kit (`docs/reference/tally-integration-kit/`), adapted for many items, GST rates, services,
   non-GST businesses and partial payments. The kit already imports correctly into real
   TallyPrime, so keep its XML structure exactly.
6. `docs/CHANGE_REQUEST_2026-11-26_INVOICE_FOOTER.md`: small. The PDF footer line becomes "This is a
   computer-generated invoice, made with Simplek.", where the word "Simplek" links to
   https://simplek.in. It can be done at any time, as its own commit.
7. `docs/CHANGE_REQUEST_2026-11-29_PRICING.md`: website part 1. Free plan = the first 50 invoices
   in total (deleted ones count), paid plan ₹99 a month or ₹999 a year, "Coming soon on Google
   Play", and support.simplek@gmail.com on the website. Changes the plans in the database too.
   More website parts will follow one by one.
8. `docs/WEBSITE_CHANGE_REQUEST_2026-11-29_DEMO.md`: website part 2. New hero pictures from the
   current app, a "See how it works" button, and a "See it in action" section with a Mobile app |
   Web app toggle that steps through the real screens. Mock-up in `docs/design/website-demo/`.
9. `docs/WEBSITE_CHANGE_REQUEST_2026-11-29_CONTENT.md`: website part 3. All-new website text,
   section by section: GST and non-GST, who it's for, worked GST examples, every feature, the
   invoice explained, a comparison table, safety, and about 20 questions. Check every claim
   against the app first.
10. `docs/CHANGE_REQUEST_2026-11-29_OFFLINE_AND_GST_SWITCH.md`: Part G, switch to GST later (a
   note, GSTIN verify, and each invoice remembers whether it's a tax invoice). Part O, the Android
   app works fully offline with a phone database, its own invoice series on each device (P1, P2…), local totals
   and automatic upload. Push Part O in steps.

Finish and test each file before the next. After each file, update `CHANGE-STATUS.md`.

**Owner's decision, 26 Nov 2026: no screenshot approval before pushing.** Once a file's work is
finished and `flutter analyze`, `flutter test` and the SQL tests pass, push it to `master` yourself
and check that the deploy passed. The owner checks on the live app. Back up the database before
every migration. If a push breaks the live app, revert it at once and note it in
`CHANGE-STATUS.md`.

**Keep this file and the owner's `docs/` files when you switch branches.** Commit changes the
owner makes to them on `master` before branching, so a checkout never puts back an older copy.

## Before you start
- Read `docs/PROJECT_SUMMARY.md`: how the project is built and released, and its ground rules.
- Read `docs/STANDARDS_GAP_REVIEW.md`: where the app does not yet meet the standard. Only fix those
  items when a change request asks for them.

How to work (from `BUILD-STANDARDS.md` section 18):
- Pushing to `master` deploys the web app to real users. Push only finished, tested work.
- Commit each change separately, with a clear message (for example `change 25.07: select a new
  product after adding it`).
- After each change request, write `CHANGE-STATUS.md`: a table of number, change, status (Done /
  In progress / Not started / Needs hand test) and where to check it.
- Keep `NOTES.md` for decisions, placeholders ("Replace before launch") and anything that needs
  the owner's confirmation.
- Never mark something done that wasn't tested. Never delete data or history to make a change
  easier; deactivate or hide instead.
- Don't edit the owner's change-request files in `docs/` unless asked. Read them fresh before each
  piece of work. Don't restore old copies of them from git.
