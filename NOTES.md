# Notes: decisions, placeholders and open questions

## Round 2 (change request of 20 Dec 2026): open questions and decisions

- **R1, the doubled Invoices list:** the owner's picture
  (`34-invoices-list.jpg`) is a phone "long screenshot", which the phone
  stitches from several screens. Its 18 rows are the 10 real invoices, with
  some repeated at the stitch seams (the orange half-pills are the Create
  button cut at those seams). No data was doubled. The list now keeps one row
  per invoice anyway (a page could repeat a row when an invoice is saved
  between two pages), rows no longer fade in while scrolling, and the button
  shrinks while scrolling (R2). **Hand test:** scroll the Invoices list by
  hand (not a long screenshot) and check each invoice shows once.
- **R5, the customer address:** customers have one free-text address box and
  no PIN code, State or District fields, so there's nothing for a PIN to
  fill there. The PIN fill works in onboarding, Settings and Business details.
  **Question:** should customers get the same split address (PIN, City,
  District, State)? It needs a database change and changes the PDF's "Bill
  to" block.
- **R5, a PIN in another state than the GSTIN:** a GST business's state comes
  from its GSTIN, so such a PIN fills nothing and says "This PIN code is in
  …, but your GSTIN is from …".
- **The GSTR-1 recording** (`docs/design/2026-12-20/30-gstr1-other-app.mp4`,
  10 MB, another app's screens) stays on this PC and isn't in the public
  repository; its frames (`30-gstr1-frames.jpg`) are.
- **R8, the WhatsApp number:** Business details stores the business's
  WhatsApp number (`business_profiles.whatsapp`, empty = same as the phone).
  It isn't printed on invoices or used in messages yet. **Question:** should
  invoices and shared messages show it when it differs from the phone?
- **R9, one Save in Settings:** due days, quotation validity, "prices include
  GST" and the terms now wait for Save (they used to save as you typed); the
  theme, app lock and lock time still apply at once, with a ✓ Applied tick.
  The bottom Save sits after the terms card. Leaving Settings (back, the
  bottom bar or any sidebar link) with changes asks Save / Discard / Keep
  editing.
- **R10, Home:** "To collect", the overdue split and Needs attention are as of
  today, whatever period chip is chosen; Sales, Collected, Invoices, Money in,
  Top customers and Best sellers follow the chip. Month compares the 1st to
  today with the same days of last month (31 March against 28 February); Year
  is the financial year to date against the same days a year before. Remind
  sends to the customer's saved mobile (matched by name); with no mobile,
  WhatsApp asks whom to send it to. The tiles on Home and the dues split open
  Reports for now; R14 gives them their own reports.
- **R13, the status chips are separate:** Unpaid means not yet due, Overdue
  means due date passed with money still owed (part-paid ones included), Part
  paid means part paid and not yet due. Each invoice is under exactly one
  chip, the same word its row shows. The list's old "To collect" and "Paid
  this month" tiles gave way to the summary strip ("4 unpaid invoices ·
  ₹28,100 due"); Home has To collect. The date chip starts on All dates, so no
  old unpaid invoice is hidden; choose This month from it.
- **R11, Items:** the price moved into the second line ("Service · ₹2,500.00 ·
  18% GST"), as the change request writes it, so it isn't repeated on the
  right; the HSN/SAC code is on the item's edit screen and still searchable.
- **R14, Reports:** every report is worked out on the phone from one server
  call (`report_data`: the business's invoices with items, payments,
  quotations, customers and items), so the maths is the same online and
  offline and is tested in `test/round2_reports_test.dart`. The totals follow
  the usual rule (no drafts, cancelled or deleted invoices). Offline, "Deleted
  invoices" is empty (the phone keeps no deleted invoices).
- **R14, Send to accountant:** it shares the report as a PDF, puts the
  accountant's email (from More → Accountant access) on the clipboard and
  says to paste it in "To". Emailing it straight from Simplek needs a server
  email function with an attachment; not built. **Question:** is sharing
  enough, or should Simplek send the email itself?
- **R14, GSTR-3B:** only the sales part (3.1 and 3.2). Simplek keeps no
  purchases, so input tax credit (table 4) is not there; the report says so.
- **R14, Dues with ageing:** by days past the due date, as of today (or the
  end of the chosen dates), per customer.
- **R15, GSTR-1 sources** (read 21 Dec 2026): the JSON keys from the GST
  Developer Portal's "GSTR1 - Save GSTR1 data" v4.1 (4 Feb 2025) sample and
  error list; B2CL above ₹1 lakh from the August 2024 period (₹2.5 lakh
  before), HSN at least 6 digits above ₹5 crore turnover and 4 up to it, and
  Table 13 required, from the GSTR-1 user manual and FAQ on
  tutorial.gst.gov.in. Offline Tool V3.2.4 is the current version
  (gst.gov.in/download/returns).
- **R15, not confirmed (part of the beta test):** the file's `"version":
  "GST3.2.4"` and `"hash": "hash"` lines (the tool's own exported files carry
  them; the API sample doesn't); services in the HSN summary with UQC "NA"
  and quantity 0; the 30-character HSN description; `gt`/`cur_gt` (last
  year's turnover) left out. The tool was not downloaded (a 3rd-party
  download needs the owner's yes, and it runs on Windows only).
- **R15, "Treat non-GST items as exempt":** 0% lines go to Table 8 as
  non-GST supplies by default, and as exempt with the switch on. Simplek has
  no separate "nil-rated" kind of item. **Question for the accountant:**
  which column should 0% items go in for this business?
- **R15, the turnover setting:** Business details → "Turnover above ₹5 crore
  last year" (off by default) decides the HSN digit check. It's saved at once
  for every device (`business_profiles.turnover_above_5_crore`).
- **R15, QRMP quarters:** the quarter's file covers all three months; the
  switch "B2B of the first two months sent in IFF" leaves those B2B invoices
  out. IFF JSON (B2B only) is offered for the first two months of a quarter.
- **R15, credit notes:** Simplek makes none yet, so that tab is empty.
- **R15 test steps for the accountant (before the JSON loses "beta"):**
  1. In Simplek: Reports → GSTR-1 → choose last month → fix every item under
     "things to check" → Download (⤓) → "JSON for the GST portal (beta)".
  2. On a Windows PC, open the GST Offline Tool V3.2.4, start GSTR-1 for
     the GSTIN and month, and open Simplek's JSON file with the tool's
     "open JSON" option. Every table (B2B, B2CL, B2CS, Nil, HSN B2B, HSN
     B2C, Documents) should show with no error.
  3. Compare the totals with Simplek's GSTR-1 screen and the Excel download.
  4. On gst.gov.in: Returns → GSTR-1 → Prepare Offline → Upload → choose the
     file → wait for "Processed" → check the summary, then file as usual.
  5. Tell us any error text word for word. Only after one real month passes
     may the app and website say "upload straight to the GST portal".
- **R16, the live demo:** `simplek.in/app/?demo=1` opens the real web app as
  Malnad Kitchen, with no login. It runs against an in-memory stand-in
  (`lib/demo/`), started in place of Supabase with a server name that can't
  be reached (`demo.simplek.invalid`), so no request can reach Supabase or
  anyone else; nothing is kept in the browser (settings live in memory), and
  the phone's offline copy and live updates never start. Saves (invoices,
  payments, quotations, customers, items, settings) work until the page is
  closed or "Reset demo" is tapped. The dates move with today: 12 invoices
  in the last 30 days (Unpaid, Part paid, Paid, Overdue and a Draft), older
  paid ones across the year, 3 quotations and 7 items with HSN/SAC. Sharing,
  WhatsApp reminders, accountant invites, Tally, GSTR-1 downloads, Download
  my data, Send to accountant and GSTIN/PIN lookups say "This works after
  you sign up" with a Start free button; the invoice PDF can be downloaded
  and printed, and report files can be downloaded. In the phone apps, "Try
  the demo" opens the web demo in the browser (the demo is a web page).
  Log out in the demo goes to the login page.
- **R17/R18, WhatsApp:** the support WhatsApp number isn't given yet, so
  every WhatsApp link stays hidden: the website's "Help on WhatsApp" badge
  (the other two badges show), the Questions and pricing lines, the footer
  link and the round chat button on phones, and the app's More → Help →
  "Chat with us on WhatsApp". **Owner to-do:** send us the number. To turn
  them on: (1) Admin → Platform settings → Support contact → WhatsApp
  number → Save contact (the app); (2) `SUPPORT_WHATSAPP` near the end of
  `website/index.html` (the website), then push.
- **R20, pictures:** the welcome tour has no pictures (icons and text), so
  only the website's pictures are remade, with the same script
  (`tool/website_screens/screens_test.dart`; the sample business now moves
  with the date it runs on). Python isn't installed on this PC, so the WebP
  files were made in the browser (at most 120 KB each, as before) and the
  four pictures that show the invoice PDF (invoice-page-1, m-invoice-view,
  w-invoice-view, m-share) stay as they were; the invoice hasn't changed.
  The GSTR-1 JSON feature line waits for the accountant's test (R15).
- **Round 2, two "…" fixed on the way:** the item and customer pickers' title
  shrinks to fit instead of "Choose a product or ser…", and Record payment
  shows the whole customer name and date.
- **R21, how stock is worked out:** stock is never stored as one number. It
  is the opening stock + stock added − stock removed ± stock count
  adjustments − what the invoices sold. An invoice sells when it isn't a
  draft, cancelled or deleted, and is dated on or after the item's "opening
  stock as of" date (so turning on Track stock never counts older
  invoices). The app works sales out from the invoices themselves, so a
  phone offline sees its own sales at once and two phones never overwrite
  each other; the server also books each sale as a `sale` /
  `sale_reversal` row in `stock_movements` (a record, and what Home's
  `stock_alerts` adds up). Both follow the same rule, and both are tested
  with opening 200, sell 30, add 100, sample 2, count 262.
- **R21, decisions (owner confirmed all three, 22 Dec 2026: "your assumption is right"):**
  - Only the opening stock can be changed (Edit item). A wrong Add stock or
    Remove stock isn't deleted; it is put right with the opposite entry
    (for example Remove stock, reason Other, with a note), so the history
    never loses anything. No Undo (owner, 22 Dec).
  - The invoice warning shows only when the invoice takes an item below
    zero ("Stock after this: −4"), not when it only goes low.
  - Stock count compares with the stock expected on the count date, and
    only items with a counted quantity are adjusted.
  - The demo's coffee powder is the low item (8 left, alert at 10).
- **R21, website:** the question "Does Simplek do purchases, stock or
  expenses?" now says yes to simple stock and no to purchase accounting
  and expenses; the Customers and items card says so too; Reports now say
  23 reports (the 3 Stock reports added).
- **Follow-up (not round 2):** the app's main file is kept by browsers for
  up to 4 hours (`Cache-Control: max-age=14400` on `/app/main.dart.js`), so
  someone who opened the app shortly before a release can run the old
  version until then (seen on 21 Dec: `?demo=1` opened the login page in a
  browser that had the 1.11.0 file). It needs a Cloudflare `_headers`
  rule (no-cache for `/app/main.dart.js`) or versioned file names.

## Replace before launch

- (CR-25) The LGD district list was imported on 26 Nov 2026; to refresh it
  later, see `supabase/imports/README.md`.
- **Privacy Notice and Terms** (`website/privacy.html`, `website/terms.html`,
  CR-25B B4): the legal name of the business that runs Simplek, its postal
  address and contact email; the Terms' plans and prices and the courts that
  have jurisdiction. Shown as "[… to be added]" on the pages.
- **Grievance contact** (B4.5): a named person and email, on the Privacy
  Notice (section 7) and in the app (`PrivacyInfo.grievanceName` and
  `grievanceEmail` in `lib/privacy_pages.dart`).
- **Breach plan roles** (`docs/BREACH-RESPONSE.md`): who is the breach lead,
  the technical lead and the grievance contact.
- **"Raise a concern" emails the grievance contact**: not yet. Requests are
  stored (`privacy_requests`, due in 30 days, status shown to the user), but
  Simplek has no email service until the super admin change request adds the
  email settings. Until then, check new requests in the Supabase table
  editor.

- **Nightly backup (CR-25B B5): owner's steps** (Claude Code walks you
  through them; it never creates keys or enters secrets):
  1. Cloudflare → R2: create the private bucket `simplek-backups` and an R2
     API token with *Object Read & Write* on that bucket only (reading and
     deleting are needed to keep 30 daily and 12 monthly copies).
  2. GitHub → Settings → Secrets and variables → Actions: add
     `SUPABASE_DB_URL` (Supabase → Project Settings → Database → *session*
     connection string, with the database password), `SUPABASE_URL`,
     `SUPABASE_SERVICE_ROLE_KEY`, `R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`,
     `R2_SECRET_ACCESS_KEY` and `BACKUP_PASSPHRASE` (names in
     `.env.example`).
  3. **Store `BACKUP_PASSPHRASE` safely offline** (on paper or in a password
     manager). Without it the backups can't be opened.
  4. Create a free **test** Supabase project for the restore test
     (`docs/RESTORE.md`). B5 is not Done until one restore has passed.
  Steps 1 and 2 are done: the first backup passed on 16 Dec 2026 (GitHub run
  49753817964, started by hand). Step 3 is the owner's to confirm; step 4 is
  still open. The schedule is 02:30 IST, but GitHub often starts it many hours
  late, so a backup later in the day is normal. A failed run emails the owner.
- **`simplek.in` is live** (16 Dec 2026): it and `www.simplek.in` open the
  website from the company's Cloudflare account (Pages project `simplek`,
  simplek-1sg.pages.dev). Bought at BigRock, expires 15 Dec 2027, auto-renew
  is off there.
- **Owner's decision, 16 Dec 2026: the website moves to the company's
  Cloudflare account.** The old personal email account it was published from
  won't stay accessible. `simplek.in` goes into the company account, never
  the old one. Order: add the domain, publish the site there, check it, then
  make simplek.pages.dev send people to simplek.in while the old account's key
  still works. The R2 backups are in a separate account and stay there.
  Done so far: simplek.in added to the company account and its nameservers
  changed at BigRock; the company key saved in GitHub as
  CLOUDFLARE_COMPANY_API_TOKEN (16 Dec); the site published there and
  simplek.in connected; app and website links changed (1.9.1). simplek.pages.dev
  forwards every page to simplek.in (`tool/old-site/`, published once by
  `old-site-redirect.yml`), and the normal deploy goes only to the company
  account. Keep the old Cloudflare project: deleting it ends the forwarding.
  **Still to do:** send www.simplek.in to simplek.in (it opens the same site
  now, but Supabase's list has only simplek.in).
- **Owner's answers, 22 Dec 2026:**
  - `accountant-invite` was deployed again by the owner: version 3, live
    since 20 Dec 00:05 IST, after the 1.9.3 change (Resend emails again).
  - GSTR-1 JSON (R15): the owner will test it with a client. It stays "beta"
    until then.
  - Support WhatsApp number (R18): the owner will send it; Admin →
    Platform settings → Support contact is still empty (checked 22 Dec).
  - www.simplek.in → simplek.in: owner said yes. Needs a Cloudflare
    Redirect Rule in the company account (the owner signs in).
  - Parent company line (owner, 22 Dec): the website footer says "Designed,
    developed and owned by Ekathva Innovations Pvt Ltd", linking to
    https://ekathvainnovations.com; the Privacy Notice and Terms footers say
    "by Ekathva Innovations Pvt Ltd". The owner said "Hackathon Innovations"
    in chat (voice typing); the company site and email say Ekathva. **Owner
    to confirm:** is Ekathva Innovations Pvt Ltd also the legal name for the
    Privacy Notice and Terms (still placeholders)? The app doesn't show the
    line yet.
- **Changing a login email: not built** (owner, 19 Dec 2026: "Not now").
  Simplek has no way to change an account's login email. The owner is checking
  whether the Malnad Kitchen login or the admin login uses the old personal
  email, which goes away soon; if so, a password login still works, but
  reset codes and emails would stop. Changing it may need the old inbox too.
- **Encryption uses gpg (AES-256)**, the change request's second choice:
  `age` only reads a passphrase from a keyboard, so it can't run unattended.

- **Sign-up email needs custom SMTP (login fixes, cause F): owner's step.**
  Supabase → Authentication → Emails → SMTP Settings. Without it Supabase
  sends sign-up emails only to the project's team members, at most 2 an hour,
  so customers can't sign up. Gmail SMTP with an app password, or a free
  Brevo account, is enough to start.
  *Done by the owner on 26 Nov 2026; checked read-only on 27 Nov: Gmail SMTP
  (smtp.gmail.com:587) as "Simplek" <support.simplek@gmail.com>, 30 emails an
  hour, one per address a minute.*
- **Forgot password: the reset email must show the code (owner's step).**
  Supabase → Authentication → Emails → Templates → **Reset password**. The
  standard template has only a link; the app asks for the code. Replace the
  message body with:

  ```html
  <h2>Reset your Simplek password</h2>
  <p>Your code is:</p>
  <p style="font-size:28px;font-weight:bold;letter-spacing:6px">{{ .Token }}</p>
  <p>Type it in Simplek to choose a new password. If you didn't ask for this,
  ignore this email; your password stays the same.</p>
  ```

  Subject: `Your Simplek password reset code`. Until this is done the email
  has only the link; the link still works on the device that asked for it
  (it opens "Set a new password"), but not on another device.
- **Code length and expiry: owner chose 6 digits, 10 minutes (14 Dec 2026); owner's step in the dashboard.** Live until changed: 8-digit codes valid
  for 1 hour. BUILD-STANDARDS §3 asks for 6 digits valid 5–10 minutes:
  Authentication → Sign In / Providers → Email → "Email OTP Length" 6 and
  "Email OTP Expiration" 600 seconds. The app accepts 6 to 10 digits, so
  either setting works. It also applies to sign-up links and codes.
- **Redirect URLs (login fixes L5): owner to check.** The app sends sign-up
  links back to `simplek://login-callback/` (Android; the app's manifest
  handles it) and to the web app's own address,
  `https://simplek.in/app/`. Both must be listed in Supabase →
  Authentication → URL Configuration → Redirect URLs, and the Site URL should
  be `https://simplek.in/app/` (both set by the
  owner on 16 Dec). They can't be read from the project's
  code: `supabase/config.toml` only holds local-development values
  (`127.0.0.1:3000`), and the live settings are in the dashboard.

- **Super admin: your admin login** (S0). After the admin migrations are
  applied, add yourself in the Supabase SQL editor:
  `insert into public.super_admins (user_id) select id from auth.users where email = '<your login email>';`
  Then open `https://simplek.in/app/#/admin`, set up the two-step
  login with an authenticator app, and the panel opens. Everyone else sees
  "Page not found".
- **Super admin: accounts you must create** (S5), then enter them on the
  Integrations page: an email sender (Brevo is simplest, or Gmail /
  Workspace / Zoho / SES SMTP on port 465), a Meta WhatsApp Cloud API app
  (number, phone number ID, business account ID, access token), and a
  Razorpay account (test keys first). Nothing is sent yet except the test
  buttons. The WhatsApp and Razorpay webhook URLs shown are placeholders until
  the change that receives their messages.
- **Website pricing** (S4.6): *done 13 Dec 2026* with the new prices (see
  "Prices and plans" under Decisions).

## Needs owner's confirmation

- **Website pictures (Part 3): the logo is the owner's real Malnad Kitchen
  logo (14 Dec 2026, `tool/website_screens/malnad-kitchen-logo.png`); the
  signature is a drawn
  stand-in, and the UPI ID is `malnadkitchen@sample`**, a handle no payment
  app accepts, so nobody can pay a stranger by scanning the QR on the website.
  The GSTIN is the one already used in the project's samples, and the bank
  account is masked (XXXXXXXX6049). To show your real logo, signature or UPI
  ID, change `tool/website_screens/sample_data.dart` (or tell me) and run
  `dart run tool/website_screens/make.dart`.
- **Website step "New invoice" (web) caption** says "Customer, items and totals
  on one screen" instead of "side by side": the web app's New invoice is one
  column, so "side by side" would not be true.

- **C5 and C8, deploy two new Edge Functions (owner, two commands).**
  *Done by the owner on 19 Dec 2026, with `tally-export` below; all three
  checked running (accountant-invite and admin-login-alert version 1,
  tally-export version 4). Not yet tried by hand: an invite end to end, the
  admin alert email, a Tally import.*
  `accountant-invite` (C5) and `admin-login-alert` (C8). My deploy was
  blocked by a permission check, so they aren't running yet. Without
  `admin-login-alert` the admin login works but no alert email is sent. Without
  `accountant-invite` the server part of the invite isn't running. Until it is, "Give access" still works as before, Remove
  still works (without the email), and the WhatsApp/SMS link is made, but
  opening the link says "Could not open the invite". Run this once in the
  project folder:
  `C:\Users\HP\bin\supabase.exe functions deploy accountant-invite --use-api`
  `C:\Users\HP\bin\supabase.exe functions deploy admin-login-alert --use-api`
- **Part G, deploy the Tally function again (owner, one command).** The Tally
  file now treats each invoice by its own kind, so a business that switched to
  GST gets its old plain invoices without tax and its new ones with tax. Until
  it's deployed, the old function still runs: old plain invoices of a switched
  business go to the rate-wise GST sales ledgers at 0%, with no tax lines.
  `C:\Users\HP\bin\supabase.exe functions deploy tally-export --use-api`
- **Part G, a business that chose "registered under GST" by mistake at sign-up**
  can no longer turn it off in Settings (G3: "Need to turn GST off? Email
  support"). You switch it back in Admin → the business → "Switch back to
  plain invoices". Say if a business with no invoices yet should be allowed to
  change it itself.
- **Part G, "Check your items" comes after the switch, not before it.** The
  item form shows the HSN/SAC and GST rate fields only for a GST business, so
  the list of items without them is shown on the "Done" screen, with "Add them
  now" and "Later".
- **C5, the "Invite user" email template (Supabase → Authentication → Email
  Templates → Invite user).** New accountants get Supabase's invite email.
  Make its button go to our 7-day, single-use link:
  - Subject: `You've been added as the accountant for {{ .Data.business_name }} on Simplek`
  - Body:
    ```html
    <h2>You've been added as an accountant on Simplek</h2>
    <p>{{ .Data.business_name }} has added you as their accountant, so you can view
    their invoices, GST reports and Tally export.</p>
    <p><a href="{{ .RedirectTo }}">Open Simplek</a></p>
    <p>The link works once and expires in 7 days. After that, log in with your email
    and password.</p>
    ```
  - Done 16 Dec: `https://simplek.in/app/**` is listed under Authentication →
    URL Configuration → Redirect URLs. Without it Supabase would replace the
    link with the site address.
  - Until the template is changed, the default invite email still works for
    24 hours (Supabase's own link), and the accountant is still asked to set a
    password.
- **C5, email for existing accounts and removals.** These are plain emails
  sent through Admin → Integrations → Email, which isn't filled in yet. Enter
  the same SMTP you set up in Supabase (port 465) or a Brevo key. Until then
  the app says the email couldn't be sent and offers WhatsApp/SMS.
- **C5, the invite link alone lets nobody in** (owner's decision, 19 Dec
  2026; was: whoever opened it first chose the password). The business owner
  holds every link, so it isn't proof of the accountant's email. Opening it
  now asks "Confirm your email"; Simplek emails a sign-in link to the
  invited address (Supabase's Magic Link / Confirm signup email), and only
  someone signed in as that email uses the invite and sets a password. It
  must be opened in the same browser. Accounts with a password just log in,
  as before. Fully automatic WhatsApp/SMS needs a paid provider (later, in
  Admin → Integrations → WhatsApp).
- **C8, admin login without the two-step code** (your decision of 9 Dec) is
  live on the server: the admin area asks for your password again, locks for
  15 minutes after 5 wrong passwords and logs every try. The login alert
  email needs the function above and Admin → Integrations → Email. The
  authenticator entry on your phone is no longer needed. See
  `docs/SECURITY.md`.
- ~~**C10, a paid PAN check later?**~~ *Answered 14 Dec 2026: not now (no affordable service).* Today the PAN is checked for its shape and
  that no other account uses it. Checking that the PAN really belongs to the
  business needs a paid service (for example a PAN-verification API); say if
  you want it.
- ~~**C10, two live accounts share one PAN**~~ *Answered 14 Dec 2026: the owner's own; Admin can allow a shared PAN.* (both "Malnad Kitchen"). They are
  marked, not blocked, and listed in Admin → Businesses for you to sort out.
- **C10, Privacy Notice 1.1 (13 Dec 2026)** adds one sentence: after an account
  is deleted we keep a one-way code made from the PAN with the invoice count,
  so a new account with the same PAN carries on the free count. Everyone sees
  "We've updated our Privacy Notice" once. Please include it in the lawyer
  review.
- ~~**C9, default invoice colour.**~~ *Answered 14 Dec 2026: keep Royal & Sky.* New accounts still start on Royal & Sky (the
  old default look). Say if Navy & Orange should be the default.

- ~~**Free plan: 250 in total or 250 a month?**~~ *Answered 29 Nov 2026:
  the first 50 invoices in total* (see "Prices and plans").
- **"Enforce plan limits" is off**: usage is counted and shown (Settings,
  the admin pages, the notice on Home from 40 of 50) but nobody is blocked
  until you turn it on in Platform settings. **Before you turn it on:** any
  business that already has more than 50 invoices hits the limit at once;
  decide in Admin → Businesses whether to move those to Unlimited for free.
  On 13 Dec 2026 none of the 5 businesses had 40 or more.
- **"Needs attention" lists only businesses over their limit.** The app
  doesn't record failed GSTIN lookups yet, so "GSTIN lookup failing" can't
  be shown.
- **Monthly recurring revenue shows ₹0** until plan payments exist.
- **"This email already has an account"** (S3) means the sign-up page can
  tell anyone whether an email is registered. That is what the change
  request asks for; it does make guessing which emails have accounts easier.
- **Admin "Download business data"** makes the PDFs without the business's
  logo, signature and QR (those images stay in the business's own folder).
- **Tally: please import one sample into TallyPrime** (Done checklist). The
  files are in `docs/tally-samples/` (GST sales and receipts, sales only,
  receipts only, ledger lines only, non-GST). The parts the kit never had
  are several GST rates in one invoice, services, the mixed goods-and-
  services invoice (`INV/2026-27/03`: stock items and a service ledger line
  in one invoice-view voucher) and the non-GST business. If Tally refuses
  the mixed invoice, switch "Ledger lines only" on in Tally settings.
- **Tally: a super admin in support view can see the export but not
  download it** (downloading marks vouchers exported, a write). Owners and
  accountants with access can.


- **A lawyer must review the Privacy Notice and Terms before launch**
  (CR-25B B4). Both pages say "Draft: to be reviewed by a lawyer before
  launch" until then.
- **"This year" and "This quarter" follow the financial year** (B2 date
  presets): this year is 1 April to 31 March, quarters are Apr–Jun, Jul–Sep,
  Oct–Dec and Jan–Mar, as GST returns use. The button shows the dates.
- **Download my data: the PDFs are made in the app** (B4). The server sends
  everything as JSON (`export_my_data`, deleted invoices and payments
  included) and the app adds the Excel file and every invoice PDF with the
  same code it uses for invoices, zips them, stores the ZIP in a private
  folder and opens a link that works for 24 hours. The change request said
  "built on the server"; making the PDFs a second time on the server would
  mean a second copy of the invoice design. Exports are removed after 7
  days.
- **Supabase Free keeps platform logs only briefly**, so "access and
  security logs kept for at least 1 year" (B4.7) holds for Simplek's own
  logs (audit log, consents, access invitations) but not for Supabase's API
  and login logs until the project moves to a paid plan or the logs are
  exported. See `docs/SECURITY.md`.
- **Account deletion is confirmed by typing the business name**, or the
  login email for an account without a business (an accountant's own
  account).

- **Description on the PDF is 9 pt** (terms are 9.5 pt) so that the full 300
  characters fit in three lines without cutting any text. Change request 9
  asked for the same size as the terms *and* at most three lines; both can't
  hold for 300 characters.
- **Signature area on the PDF is 48 pt tall** (change 10 said at most 56) and
  **the "Subtotal" row is left out on GST invoices**, where it always equalled
  "Taxable value". Both were needed for the 8-item, 300-character invoice to
  fit on one page.
- **Text line spacing on PDFs** was reduced (1.5 pt → 0.8 pt extra between
  lines) for the same reason.
- **GSTIN from a lookup fills address line 1 and the PIN only when line 1 is
  empty**, because the provider's address is one long line.
- **Quotations still don't store a customer GSTIN** (known since 19 Nov), so a
  converted quotation loses it; not part of this change request.

## Decisions

### Owner's answers to the open questions (chat, 14 Dec 2026)

1. **Turning GST off:** a business that hasn't made any invoice yet may turn
   GST off itself in Settings. Once it has an invoice, support does it, as
   before.
2. **Default invoice colours** for new accounts stay **Royal & Sky**.
3. **Paid PAN check: not now.** No affordable PAN-verification service was
   found, so the PAN is still checked only for its shape and that no other
   account uses it.
4. **The two "Malnad Kitchen" accounts sharing one PAN are the owner's own.**
   Admin gets an "Allow" choice for a shared PAN: allowed PANs leave the
   warning list, and accounts with that PAN may keep using it.
5. **Plan limits:** the businesses today are the owner's own. Admin gets a
   one-step "Unlimited, free" choice on a business (no payment, no end date).
6. **Login and reset codes: 6 digits, valid 10 minutes.** This is set in the
   Supabase dashboard (owner's step, below); the app already accepts 6 digits.
7. **Website sample pictures:** use the owner's real Malnad Kitchen logo. The
   UPI ID and the signature stay made-up.
8. **Build background upload** on Android, so changes made offline upload
   even when Simplek is closed.
9. **Allow the iPhone back swipe** on the invoice and quotation screens, with
   "Leave without saving?" when something was typed.
10. **Quotations keep the customer's GSTIN**, so a converted quotation keeps
    it on the invoice.
11. **Start the iOS build again** (it missed a Mac machine on the icon push).

### Prices and plans (29 Nov 2026, live 13 Dec 2026)

- **Free:** the first **50 invoices in total** (`limit_period = lifetime`),
  ₹0. Deleted invoices still count; drafts don't.
- **Unlimited:** **₹99 a month or ₹999 a year**, no limit.
- Set by migration `20261213000000_plans_50_free_99.sql` (applied after the
  backup `backups/20261213_*`). The app and the limit message read the
  numbers from the plan rows; nothing in `lib/` has its own copy. Change
  them on Admin → Plans.
- Limit message: "You've used your 50 free invoices. Upgrade to Unlimited:
  ₹99 a month or ₹999 a year."
- Support email: `support.simplek@gmail.com` (website footer, help question,
  both legal pages, Admin → Platform settings → support contact).
- The website's Play Store pill is one `data-play-store` element in the
  hero and one in the footer; swap both for the official badge when the app
  is published.
- **Backups without Docker:** `supabase db dump` needs Docker. Run its
  `--dry-run` script with the local PostgreSQL 17 `pg_dump` instead, and
  change `--quote-all-identifier` to `--quote-all-identifiers` (the
  Windows build doesn't accept the short form).

- Deploy workflow: the deploy steps run only for `master`, so a manual run on
  another branch checks and builds but can never publish it.
- `save_invoice` got a sixth parameter, `p_description` (default null). The old
  five-parameter version was dropped so the API never has two candidates; app
  1.2.0 still calls it successfully. An edit that sends no description keeps
  the saved one; '' clears it.
- States are compared by GST state code everywhere (`sameGstState`), and names
  keep the spelling the app already saved ("Jammu and Kashmir"), so old
  customers and invoices still match.
- Customer form for an unregistered business: an existing customer's GSTIN and
  state are kept in the database, not shown, and not overwritten on edit.
- Screenshots for review are rendered by `test/screenshots_test.dart`
  (`SIMPLEK_SCREENSHOTS=1`) with sample data and no network; screens that need
  a login (picker lists, saved invoices) are hand tests.

### Part B (CR-25B), from 26 Nov 2026

- **B1 delete is a soft delete.** `invoices.deleted_at` / `deleted_by`; a
  restrictive SELECT policy hides deleted invoices (and, through it, their
  items) from every read the app makes, so no list, total or export can
  forget the filter. Payments stay with the invoice and come back on Undo.
  The hard-delete policy on invoices was dropped. A quotation whose converted
  invoice was deleted can't be converted again ("The converted invoice no
  longer exists"); restore the invoice instead.
- **B1 audit log** (`audit_log`) has RLS with no policies: the app can't read
  or write it. Only `audit_invoice` (security definer) writes, from the
  database's own copy of the invoice, its items and payments.
- **B3 rounding rule** (also at the top of `lib/money.dart`), all in integer
  paise:
  1. line taxable value = quantity × rate, rounded half-up to the paisa;
  2. line tax = taxable value × GST % ÷ 100, rounded half-up to the paisa;
  3. within the state: CGST = tax ÷ 2 rounded half-up, SGST = tax − CGST
     (₹5.05 → ₹2.53 + ₹2.52); otherwise IGST = tax;
  4. invoice subtotal, tax, CGST, SGST and IGST are sums of the line values,
     and so are the PDF's rate-wise CGST/SGST lines;
  5. total payable = subtotal + tax rounded to the rupee, 50 paise and above
     up (19 Nov); the difference is Round off;
  6. the amount in words is the printed total payable.
  Quantity, rate and GST % are first rounded to the places the database keeps
  (3, 2 and 2 decimals), so the app and the server start from the same
  numbers. "Half-up" is half away from zero, as Postgres `round()` does.
- **B4 consent**: the tick at sign-up is saved with the new account
  (`privacy_consent_version`, `privacy_consent_at` in the user's metadata)
  and stored in `consents` at the first login, with the IP from the request
  headers. Anyone who hasn't accepted the current version
  (`PrivacyInfo.noticeVersion`) sees "We've updated our Privacy Notice" once.
  Changing the notice means a new version string.
- **B4 deletion**: a login within the 30 days cancels it (checked at every
  session start); asking to delete signs the account out on all devices so
  only a real new login cancels it. On day 31 `privacy-daily` removes the
  files and `purge_account` deletes every row and the login.
- **B4 sign-ups never completed** = logins older than 30 days with no
  business profile, not an invited accountant and no deletion pending. On
  26 Nov 2026 that was 0 of the 7 logins.
- **B3 on the server:** `save_invoice` works every amount out again. The app
  sends `money_rule: 'paise-v1'`; then any difference is refused ("…do not
  match the server's calculation. Update the app and try again."). Older app
  versions don't send it: the server stores its own amounts instead of theirs,
  so they keep working and the database always follows the rule. In rare
  cases an older version's screen or PDF can then differ by a paisa (or a
  rupee at a round-off boundary) from what is stored, until it is updated.
  Invoices saved before 26 Nov keep their stored amounts.

### Tally (26 Nov 2026 change request)

Differences from the kit (`docs/reference/tally-integration-kit/`). The XML
structure is the kit's exactly (tags, order, signs, GUID tags, masters
before vouchers); only the data differs:
- **Settings per business** (`tally_settings`), not one shared set: company
  name in Tally, ledger names (fixed and per GST rate), units, and "Export
  items as" (stock items, or ledger lines only).
- **One stock item per Simplek product** (name, HSN, unit, GST rate). Two
  products with the same name get their HSN added to the name (rule 10).
- **Services** are ledger lines to "Service Sales GST r% Local/Interstate"
  inside the same invoice-view voucher.
- **One sales ledger and one tax line per GST rate.** Intra- or inter-state
  comes from the invoice's own tax type.
- **Non-GST business:** one "Sales" ledger, stock items with GST "Not
  Applicable", no tax ledgers or lines, no PARTYGSTIN or PLACEOFSUPPLY.
- **One Receipt per Simplek payment**, numbered `R-<invoice>-<n>`; the
  method picks the ledger (cash → Cash, UPI → UPI receipts, anything else →
  Bank).
- **GUIDs** are `simplek-sales-<invoice id>` and `simplek-receipt-<payment
  id>`. Never change the prefix (rule 4): re-importing updates instead of
  duplicating only while it stays the same.
- **Bill-wise credit period** = the invoice's own due date.
- **Credit notes and the Discount ledger** stay in the code, dormant:
  Simplek has neither yet.
- **The kit's `INSERT` of old Rejwin data is left out.**
- **"Matches Reports"** compares the export with the same invoices Reports
  counts (not drafts, cancelled or deleted).
- The exporter is a Supabase edge function (`tally-export`); the same file
  runs under `node --test` for the tests, so it has no Deno imports.

### Motion (owner's chat request, 11 Dec 2026)

"Cheap → premium, 5 motion fixes", applied to the app and the website.
Timing lives in one place: `lib/motion.dart` (app) and the `--ease-out`,
`--dur*` and `--stagger` variables at the top of `website/index.html`.
- **Easing:** ease-out `cubic-bezier(0.23, 1, 0.32, 1)`, never linear.
- **Stagger:** rows in every `RowGroup` (all lists) and `.reveal` cards on
  the website arrive 40 ms apart, the first 8 only, so long lists never wait.
- **Press:** buttons and tiles shrink to **96%** and spring back. This
  overrides BUILD-STANDARDS 4 (98%) on the owner's request. Full-width list
  rows use 98.5% so the card edge doesn't jump.
- **Duration:** 150 / 250 / 300 ms. The splash fade went from linear 350 ms
  to ease-out 300 ms.
- **Origin:** popup menus open just under their button
  (`PopupMenuPosition.under`) with a 250 ms ease-out.
- Reduced motion (phone or browser setting) turns the entrances off.
- **Needs hand test:** `flutter analyze` and `flutter test` were not run when
  this was written (no Flutter where it was edited). Run both before pushing.

### Settings and pricing screens (owner's chat request, 11 Dec 2026)

Two more videos: "4 steps to a better settings screen" and "4 UI mistakes that
make a paywall look cheap".
- **More page:** the seven rows are now two titled groups, "Your business" and
  "Account". Every row opens a screen, so every row keeps its arrow. Log out
  stays on its own under them, with no arrow (it is an action).
- **Your data and privacy:** "Delete my account" is now last on the screen, on
  its own and in red (`DangerAction` in `ui_kit.dart`), with no arrow. "Download
  my data" lost its arrow because it starts the download instead of opening a
  screen.
- **One icon tone:** menu icons on More, Settings and Your data and privacy are
  all sky. Orange is kept for buttons and warnings. Customer initials keep their
  own colours.
- **Website pricing:** the yearly price shows the monthly figure and the
  saving. *Since 13 Dec 2026 it reads "₹999 a year: just ₹83 a month · Save
  16%"* (the ₹1,500 / save 50% wording is replaced).
  Feature icons on the website now use one tile colour.
- **Needs hand test** with the motion changes above.

### Buttons (owner's chat request, 12 Dec 2026)

From "11 app buttons that don't feel like AI slop", applied where Simplek has
that kind of button:
- **Spinner, then check:** "Save business profile" (`ProgressButton` in
  `ui_kit.dart`). It shows a spinner while saving, then a check and "Saved",
  then goes back. Nothing shows if a field is wrong.
- **Shake on a wrong code:** the password-reset code box shakes, the digits turn
  red and the phone buzzes (`Shake` in `motion.dart`). The red clears when the
  code is changed or a new one is sent.
- **"Copied":** the Copy button for a temporary password (super admin) now says
  "Copied" with a check for a moment (`CopyButton`).
- **Not used:** hold or slide to confirm (deletes already ask in a dialog), heart
  pop, button growing into a screen, plus menu (New already opens a sheet),
  liquid glass, and bouncy switches (Flutter's Material switch has a fixed
  animation).
- **Needs hand test** with the changes above.

### App feel (owner's chat request, 13 Dec 2026)

From "How to make your app look and feel 10x better". Most of it was already in
place (empty states with an icon and an action, skeleton rows, outlined/filled
tab icons, the 11–12 Dec motion and button work). Added:
- **Firmer buzz for finished tasks:** saving an invoice, a quotation, a customer,
  recording a payment and the "Saved" check now give a medium buzz; ordinary taps
  keep the light one.
- **Human wording:** Search everything now says "Nothing matches that. Try part
  of a name, a phone number or an invoice number." instead of "No matching
  records.", and Reports says "Try a wider date range."
- **Needs hand test** with the changes above.

### Change request 13 Dec 2026, Part 2 (C1–C16)

- **C11 item totals** use each line's total including GST (`total_amount`), so
  "₹61,200.00 from this item" matches what the customers paid for it.
  Cancelled, draft and deleted invoices are left out.
- **C9 themes:** paper is always white; the old cream/yellow/white themes are
  moved to the nearest new one (cream, yellow, white-blue → Royal & Sky;
  white-green → Forest & Lime; white-red → Maroon & Gold). Five accent colours
  were darkened slightly so small text on white passes 4.5:1. The live app
  1.5.3 shows the new theme names as its own default until 1.5.4 is out.
- **C3:** quotations are valid for 6 days by default (Settings → Quotations
  valid for). The "SMS" share uses the same text through the phone's share
  sheet; there is no separate SMS button.
- **C7:** the fingerprint lock asks after 30 minutes away by default
  (Immediately, 5 min, 30 min, 1 hour in Settings), and always after a restart
  that is more than that time since last use.
- **C10:** login stays email and password only; the PAN is only a rule on the
  business profile. A GST business's PAN is taken from its GSTIN and locked.
  Businesses without a PAN are asked for it before their next new invoice.
- **C6:** "Set up later" is kept in the account (so other devices skip set-up
  too). The 30-day clean-up of unfinished sign-ups now keeps any account that
  has customers, items or documents.
- **C5:** invite links work once and for 7 days; Resend makes a new link and
  the old one stops working. An accountant without a business of their own
  starts on My clients and never sees set-up or the PAN question; "Add my own
  business" is in My clients.
- **Known small mismatch, not changed:** the server allows a default due day
  of 1–31 while the app offers 0–365 days; left as it was (follow-up).
- **C16 tour pictures** are drawn in the app (Malnad Kitchen sample, a made-up
  UPI ID, no bank details) instead of bundled screenshots: they stay sharp on
  every phone and add nothing to the app's size. `test/screenshots_test.dart`
  renders the four screens (`welcome-tour-1..4.png`). The optional "Watch a
  1-minute tour" link is left out until the website demo video exists.
  Someone already logged in on a phone never sees the tour after the update.

### Website part 2, pictures and "See it in action" (Part 3, 13 Dec 2026)
- **The pictures come from the real app running against a stand-in server**
  (`tool/website_screens/`), so they always show the current screens. The
  invoice PDF is the app's real PDF, drawn by pdfium. The dates in the sample
  data are fixed in Dec 2026; the app's own "today" (the payment date, the
  greeting) is the day the pictures are made.
- **"Share on WhatsApp" (phone step 4)** shows Simplek's own WhatsApp sheet with
  the message, not WhatsApp's or Android's screens.
- **The web invoice view has no sidebar**: in the app it opens full screen.
- **The C16 tour keeps its drawn pictures** (decided in Part 2). The website
  pictures could replace them later, at a cost of about 0.5 MB of app size.
- **`website/README.md` is deployed with the site** (as /README.md); it holds
  only the picture command.


### Part G, switch to GST later (Part 5, 14 Dec 2026)
- **Each invoice and quotation remembers its kind** (`invoices.is_tax_invoice`,
  `quotations.is_gst_quotation`). Existing ones were filled from the business's
  setting at the time of the migration, or tax on the document, so nothing
  that printed before changes. The flag is set when the document is first
  saved and never changes afterwards, also not when the super admin switches a
  business back.
- **A draft keeps the kind it was made as.** A draft made before the switch and
  issued after it stays a plain invoice (rare; delete it and make a new one).
- **The server checks the GSTIN's format and check digit and the registration
  date.** The "Active" status comes from the lookup, which the app checks; the
  server can't repeat the lookup.
- **The owner can't turn GST off by saving the profile** (also not from an older
  app); the server refuses with "To turn GST off, email
  support.simplek@gmail.com." Only `admin_set_gst_registered` (super admin,
  logged with the old GSTIN) switches back.
- **Reports:** the GSTR-1 tables, checks, summary and export count tax invoices
  only. Sales, dues, customer and item reports still count every invoice.
- **Older app versions** (Android 1.5.4 and before) still decide the title from
  the business setting, so after a switch they show old plain invoices as TAX
  INVOICE until the app is updated. The web app updates itself.

### Part O, the phone app works offline (Part 5, from 14 Dec 2026)
- **Each device has its own invoice series** (owner's decision, 29 Nov 2026).
  The server gives each phone install a code (P1, P2, …, per business). The
  phone numbers its own invoices INV/2026-27/P1-01, P1-02, … and quotations
  QTN/2026-27/P1-01, …; the web app keeps the main series (INV/2026-27/24).
  GST allows more than one series; GSTR-1 "documents issued" lists each.
- **O1, the phone's copy:** one SQLite database per account on the phone
  (sqflite, `simplek_<account>.db` in the app's private storage), with every
  customer, item, invoice with its items, quotation with its items and
  payment. The business profile, logo, signature, QR and terms were already
  kept on the phone (`BusinessSettings`). The web app never opens a copy, and
  an accountant viewing someone else's business stays online.
- **Downloads:** everything after the first login ("Getting your data ready
  for offline use…", with "Continue online for now" if it fails), then only
  what changed (`offline_changes`, per table, since the last download less 5
  minutes, so nothing saved during a download is missed). It runs when the app
  opens, comes back to the screen, or the server says something changed.
  Deleted invoices leave the phone with their payments.
- **Log-out** forgets the copy (as L4 asks) but keeps changes not yet
  uploaded, the device code and its counters, so a number is never used twice
  on this install.
- **`updated_at`** was added to customers, invoices, quotations and payments
  (products had one without a trigger); a trigger keeps it current on all five.
- **O2, numbers:** the phone works out the next number of its own series from
  its copy and its own counter (which also remembers deleted numbers), so a
  number is never used twice. The main series (web) ignores phone numbers.
  The server refuses a number from a series the business doesn't have, and a
  duplicate is refused by the existing unique index (never renumbered).
  `register_device` gives the code; a reinstall gets the next one and the old
  series simply ends. "Show once" is per install.
- **Plan limit and phone invoices:** as the change request says, `save_invoice`
  never refuses an invoice from a phone series for the plan limit (it may
  already have been shared). The phone's own check at 50 comes with O4. Risk:
  someone calling the server directly with a phone number could pass the
  limit; the invoice still counts towards usage, so it shows in Admin.
- **Edited on two devices (for O4):** `save_invoice` takes `base_updated_at`
  (when the phone last saw the invoice) and refuses with EDIT_CONFLICT when the
  server's copy is newer, unless `force` ("Use mine").
- **Converting a quotation** online still takes the main series; offline
  conversion (O4) will use the phone's series.
- **O4, saves offline:** every save tries the server first; only when there's
  no internet is it kept on the phone and queued (the outbox in the phone's
  database). Online saves work exactly as before. A change made offline and
  changed again before it uploads is sent once, with the latest values.
- **Upload order:** customers and items, then invoices and quotations, then
  quotation conversions, then payments, then edits, then deletes. A delete of
  an invoice made offline uploads after the invoice itself, so its number
  shows as deleted in the series, never as a gap.
- **A record still waiting to upload** (say an invoice made offline) is
  saved to the queue again, even online, never straight to the server, which
  doesn't have it yet. Its payments and deletes queue behind it.
- **Sent twice is harmless:** invoices, quotations, customers and items keep
  the id the phone gave them; payments keep their request id; conversions
  send the invoice id. A lost answer never makes a second copy.
- **Plan limit on the phone:** the last plan numbers from the server are kept
  on the phone; new invoices waiting to upload count too. It blocks only while
  "Enforce plan limits" is on. Online, a phone-series invoice is checked by
  the phone first, because the server doesn't refuse those.
- **Edited on two devices:** only invoices are checked (as the change request
  says). Customers, items and quotations: the last upload wins.
- **Uploads while the app is closed (Android): done 14 Dec 2026** (owner's
  answer 8; `lib/platform/background_upload_io.dart`). Android's WorkManager
  runs a small task when the phone is online: once as soon as it is back
  online after a change was kept on the phone, and about every 15 minutes as
  a safety net. The task opens the saved login and this account's phone
  database and sends what waits with the app's own uploader. While the app
  itself runs (open or in the background) the task does nothing, so the two
  never share the database or refresh the login at the same time. If the
  saved login can't be renewed (for example after a long time away), the
  upload waits for the next time the app is opened. Log-out stops the task.
  Android may run it later than 15 minutes when the battery saver is on.
  **Needs a hand test on a real phone.** Adding the package raised the
  iPhone minimum to iOS 14 (its iPhone half needs it; iOS 13 phones are rare).
- **O5, showing the state:** the banner sits just above the bottom bar (not at
  the top, so it never pushes the screen's own title down). It also shows
  when something waits while online ("2 invoices waiting to upload") and when
  the server refused something ("1 change needs your attention"). The web app
  keeps no copy, so it never shows the banner.
- **Refused by the server:** the change stays on the phone, marked refused,
  and stops the queue for nothing else. "Edit and retry" opens it in its
  editor; saving puts it back in the queue. A refused payment, delete or
  conversion has no editor, so "Edit and retry" sends it again as it was.
- **O3, reads offline:** the phone asks the server first; when there's no
  internet (and only then) it shows its own copy, worked out with the same
  rules (`lib/offline/local_queries.dart`, checked against the server by a
  shared fixture), and says "Offline · as of …" with the time of the last
  download. Online, the server's numbers are always shown. The GSTR-1 checks,
  "documents issued" and the exports say they need internet.

### iPhone app (Part 6, 14 Dec 2026)

- **Bundle ID `in.simplek.app`** (owner's change request, 13 Dec 2026). It
  can't change after the first upload to App Store Connect. Display name
  **Simplek**. Android keeps its own ID; the macOS desktop build is untouched.
- **Built without a Mac:** `.github/workflows/ios.yml` runs on GitHub's macOS
  machines on every push to `master` (never on other branches, because macOS
  minutes cost more) and by hand. It builds the app without signing, keeps
  that build as an artifact for 14 days, and runs the app's tests on an
  iPhone simulator (`ios/RunnerTests`: bundle ID, permission texts, the
  `simplek://` link, WhatsApp/SMS queries).
- **TestFlight switches on by itself** once the owner adds the six secrets
  listed at the top of `ios.yml`. Signing is App Store Connect API-managed
  (Xcode's automatic signing with the API key), so there are no provisioning
  profiles to keep. Each upload gets the build number `<pubspec build>.<run>`.
  This part has not run yet: it can only be tried with the owner's account.
- **The iPhone app doesn't sell the plan** (Apple's in-app purchase rule): one
  switch, `sellsPlanInApp` (false on iOS). The iPhone app shows "Your plan:
  Free · 12 of 50 free invoices used" with no Upgrade button, and at the limit
  only "You've used your 50 free invoices." with Close. Customers upgrade on
  the website, and the iPhone app then works with Unlimited.
- **Google Play:** the owner's Play Store developer should check Google
  Play's billing rules for the Android app the same way before publishing.
  Today the Android app's Upgrade button opens WhatsApp or email to support,
  not a payment page.
- **Icons:** iOS rounds app icons itself, so the iPhone icons come from
  `assets/branding/simplek-app-icon-ios.png`, the same icon without its own
  rounded corners (`image_path_ios` in `pubspec.yaml`). The launch screen
  is Simplek navy (#0B1A33) with the icon in the middle.
- **Uploads on the iPhone:** iOS doesn't allow a 15-minute background job.
  Changes upload when the app opens, comes back to the screen or gets back
  online, and Sync and backup says so. Background app refresh is not built
  on the iPhone (Android has it since 14 Dec 2026); `UIBackgroundModes`
  stays out of `Info.plist` until it is, because declaring it unused fails
  App Review.
- **Back swipe and "Leave without saving?" (C14): done 14 Dec 2026** (owner's
  answer 9). The invoice, quotation, customer and item screens still hold the
  system's swipe so they can ask first; on the iPhone a swipe from the left
  edge (20 points) now goes back through the same check: nothing typed, it
  leaves; something typed, it asks "Leave without saving?". The screen moves
  away with the usual animation once the swipe ends, rather than following
  the finger. Android is unchanged. Needs a hand test on a real iPhone.
- **Not checked on a real iPhone:** Face ID, sharing, printing, saving to
  Files, the picture picker and the phone database are all plugins that
  support iOS, and the `simplek/document_share` channel is Android-only and
  never called on iOS. A TestFlight test on a real iPhone is the hand test.

#### Owner's to-dos: iOS

1. Enrol in the **Apple Developer Program** (99 USD a year, about ₹8,700),
   through the Apple Developer app on an iPhone in India.
2. In **App Store Connect**, create the app "Simplek" with bundle ID
   `in.simplek.app` (Identifiers: register `in.simplek.app` first if asked).
3. Create an **App Store Connect API key** (Users and Access → Integrations →
   App Store Connect API, role *App Manager*) and an **Apple Distribution
   certificate** (export it from Keychain as a .p12 with a password; or ask a
   developer with a Mac). Add them as the GitHub secrets `APPLE_TEAM_ID`,
   `APP_STORE_CONNECT_API_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID`,
   `APP_STORE_CONNECT_API_KEY` (the whole .p8 text),
   `IOS_DIST_CERTIFICATE_P12` (the .p12 as base64) and
   `IOS_DIST_CERTIFICATE_PASSWORD`. The next push to `master` then uploads
   a build to TestFlight.
4. Create the **reviewer's demo login** (see below).
5. Fill in the **App Privacy** answers (draft below) and the screenshots.
   iPhone screenshots come from the same screenshot script as the website
   (`tool/website_screens`), at 6.7" (1290 × 2796) and 6.5" (1242 × 2688).
6. Install from **TestFlight**, test (log in, an invoice, share it on
   WhatsApp, Face ID, airplane mode), then **submit for review**.

#### For App Review

- **Demo login:** sign up a new account with an email the owner controls (for
  example a `+appreview` address), set up a test business "Demo Traders",
  not registered under GST, add 3 customers, 4 items and about 6 invoices
  (some paid, one partly paid), and a quotation. Put its email and password
  in App Store Connect → App Review Information only; never in the repo.
- **Privacy Notice URL:** https://simplek.in/privacy
- **Delete account:** More → Settings → Your data and privacy → Delete my account
  (Apple requires it; it works the same on the iPhone).
- **Review notes:** "Simplek is free for the first 50 invoices. Paid plans
  are bought on our website; the app has no purchases or links to buy."

#### App Privacy answers (draft for the owner)

- **Tracking:** No. Simplek doesn't track people across other companies' apps
  or websites, and has no ads or analytics SDKs.
- **Data collected, all "linked to the user", used only for App
  Functionality, none for tracking:**
  - Contact info: email address, name, phone number (the owner's business);
  - Contact info of others: customers' names, phone numbers, emails and
    addresses, which the user enters ("Other user content" if App Store
    Connect asks where);
  - Financial info: the business's bank account, IFSC and UPI ID, printed on
    invoices ("Other financial info"); no card or payment details;
  - User content: invoices, quotations, payments, the logo, signature and
    payment QR pictures;
  - Identifiers: the account's user ID.
- **Not collected:** location, health, browsing history, search history,
  contacts from the phone, purchases, diagnostics or usage data.
- To be checked against `website/privacy.html` and by the lawyer review.

### Prices with or without GST (owner's chat request, 14 Dec 2026)

- **Rule:** line total = qty × rate (to the paisa); taxable = line total × 100 ÷ (100 + GST %), half-up to the paisa; GST = line total − taxable. The app (`lib/money.dart` rule 8) and `save_invoice` do the same sum, so the line total is exactly what was typed. The invoice total is still rounded to the rupee.
- Stored per line (`invoice_items.price_includes_gst`, `quotation_items.price_includes_gst`), per item (`products.price_includes_gst`) and per business (`business_profiles.prices_include_gst`, default false). Older lines and items stay exclusive, as they were.
- An item saved before this follows the Settings choice when picked.
- **Old app versions:** a phone on 1.8.0 or older that edits an invoice with an inclusive line would treat its rate as exclusive, and the server refuses that save (amounts do not match). Nothing wrong is saved; ask users to update.
- **Owner's step:** deploy the `tally-export` edge function again (with the others in this list), so Tally gets the rate before GST for inclusive lines. Until then those lines import with the typed rate in RATE; amounts and GST are right either way.

## Website claims

Website part 3 (`docs/WEBSITE_CHANGE_REQUEST_2026-11-29_CONTENT.md`), 14 Dec 2026. Every line was
checked against the app. These were changed or left out, so the website says only what the app
does:

| Section | Owner's line | What the website says now | Why |
|---|---|---|---|
| 6 GST or not | "Registered for GST later? Switch in Settings…" | As written, since 1.6.0 (Part G) | Part G is live |
| 7 Worked example | "Rupees Twenty-Nine Thousand Five Hundred Only" | "Rupees Twenty Nine Thousand Five Hundred Only" | The app writes it without a hyphen; the test takes the words from the app |
| 8.1 Invoices | "Prices and tax rates are remembered." | "Saved items fill in their price and GST rate." | Says plainly how the app does it: picking a saved item fills in its price and GST rate |
| 8.4 Customers | "with mobile, WhatsApp number, address and GSTIN" | "with mobile, email, address and GSTIN" | There's no separate WhatsApp number; WhatsApp uses the mobile |
| 8.4 Customers | "See each customer's invoices, payments and balance" | "invoices, quotations, total billed and what they still owe" | The customer page lists invoices and quotations, with total billed and outstanding; it has no payments list |
| 8.5 Invoice look | Five colour pairs (white and blue, …) | "Choose from 10 invoice colour themes, including Black & Grey for printing." | The app now has 10 themes; the five older names map onto them |
| 8.5 Invoice look | "UPI QR code with the amount filled in" | "…with the amount due filled in" | The QR carries the balance still due |
| 8.9 Phone and computer | "Works offline on Android…" | Left out | Needs Part O and the Play Store app (as the request says) |
| 15 Questions | "Does Simplek work without internet?" | Left out | Needs Part O |
| 15 Questions | "I registered for GST after I started…" | As written, since 1.6.0 (Part G) | Part G is live |
| 15 Questions | e-invoicing: "Not yet." | "Not yet. Simplek doesn't create e-invoices (IRN) or e-way bills." | Checked: the app has neither |
| 17 Footer | "Forgot password" | Links to the login page (`app/`) | The app has no direct link to the reset screen; "Forgot password?" is on the login page. Not changed in the app (rule 1) |
| Old page | "Create invoices by asking (Coming soon)" card, the "Why pay for a full accounting suite" section | Removed | Not in the owner's new text, which replaces the page |

Also: the sample invoice now shows terms and a description, so marker 8 ("Terms and signature")
points at real terms. The sample-invoice PDF and all pictures were made again with
`dart run tool/website_screens/make.dart`.
