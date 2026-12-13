# Simplek — Change Request, 13 Dec 2026: everything in one go

**For:** Claude Code, working in `D:\projects\simple_billing`.
**From:** the owner, 13 Dec 2026.

The owner wants **all remaining work given at once**, in one file, so you can build it straight
through. This file is the master list:
- it lists the order;
- it contains the **16 new changes (C1–C16)** in full;
- it points to the earlier change files that are still to do.

Pictures for C1–C16 are in `docs/design/2026-12-13/`.

## How to work

- **Re-read** `CLAUDE.md`, `NOTES.md` and `CHANGE-STATUS.md` before starting. Re-read each file
  before you change it. Another session edited the project on 11–13 Dec.
- **Go straight through** Parts 0 → 6 in order. Don't stop to ask unless something can't be undone,
  or a decision is truly the owner's. Write open questions in `NOTES.md` under "Needs owner's
  confirmation" and carry on.
- **Commit each change separately**, with clear messages (for example `C9: ten white-paper invoice
  themes`).
- **Before every push:** `flutter analyze`, `flutter test` and the SQL tests must pass. Back up the
  database before every migration.
- **Push to `master` at the end of each Part** once everything passes, and check that the deploy
  worked. If something fails, don't push that Part: fix it, or write down why in
  `CHANGE-STATUS.md`.
- **Keep `CHANGE-STATUS.md` up to date** as you go: one row per change (number, what, status, where
  to check).
- **At the very end, give the owner one summary:**
  - what's live, with the version number;
  - what isn't, and why;
  - the list of hand tests he should do on his phone;
  - anything he must do himself (Supabase settings, email templates).

---

## Part 0: commit the work already on disk

- The 11–13 Dec changes (motion, More and settings screens, buttons, haptics, empty-state
  wording) are described in `NOTES.md` under those dates and **aren't committed yet**.
- `website/index.html` also has the **new prices** (owner, 13 Dec): ₹99 a month or ₹999 a year,
  first 50 invoices free.
- Run analyze and tests, and fix what fails **without undoing those changes**.
- Commit in pieces: motion, More and settings, buttons, app feel, website prices.
- Push once everything passes.

## Part 1: prices and plans

Do `docs/CHANGE_REQUEST_2026-11-29_PRICING.md`.
- **P1:** database and app. Free = the first 50 invoices in total, and deleted invoices still count.
  Unlimited = ₹99 a month or ₹999 a year. "Enforce plan limits" stays off.
- **P2:** website wording. **Already done on 13 Dec.** Just check it.
- **P3:** "Coming soon on Google Play" badge.
- **P4:** support.simplek@gmail.com on the website.
- **P5:** Terms section 5.
- The 11 Dec website note ("₹1,500 a year, save 50%") is replaced. The site now says "₹999 a year:
  just ₹83 a month · Save 16%".

## Part 2: the 16 new changes (C1–C16)

Do them in this order, because some depend on others: **C15, C13, C14, C1, C2, C3, C4, C9, C11, C12,
C7, C10, C6, C5, C8, C16.**

### C1. After recording a payment, confirm it and go back
*App, phone and web. Picture: `01-record-payment.jpg`*
- After **Record payment**, show a message for **2 seconds**: "Payment of ₹5,600.00 recorded for
  INV/2026-27/24".
- Then close the screen and **go back to the screen the user came from**: the Invoices list, the
  invoice, Home, Payments or the customer's page.
- That screen already shows the new status (Paid or Partial) and the updated dues, with no manual
  refresh.

### C2. A clear, well-laid-out WhatsApp message for invoices
*App. Picture: `02-whatsapp-message.png`, today's message: one long paragraph.*

Each part on its own line, important parts in bold (WhatsApp uses `*bold*` and `_italic_`):
```
Hello *{Customer name}*,

Here is your invoice *{INV/2026-27/03}* from *{Business name}*.

Amount due: *₹{11,000.00}*
Due date: {16 Dec 2026}

Please pay using the bank or UPI details on the invoice.

For any help, contact us:
Phone: {mobile}
Email: {email}

Thank you,
{Business name}

_Invoice made with Simplek · simplek.in_
```
- Leave out the **Due date**, **Phone** and **Email** lines when there's nothing to show.
- **Part-paid invoice:** "Balance due: *₹6,000.00* (₹5,000.00 already paid)".
- **SMS and email** use the same text. Email gets the same line breaks, without the asterisks.
- Rupee amounts use Indian grouping (₹1,10,000.00), as everywhere else.

### C3. Quotation message, valid for 6 days by default
*App*
- Same layout as C2, but "Here is your quotation *{QTN/2026-27/05}*", "Quotation total: *₹…*", and:
  ```
  This quotation is valid until *{15 Dec 2026}* (6 days).
  Once you approve it, we'll send you the invoice.
  ```
- **New quotations are valid for 6 days by default** (the owner's choice). It can be changed on
  each quotation, and the default can be changed in Settings → Invoices and quotations.
- WhatsApp, SMS and email all use this text.

### C4. Shorter PDF file names that start with the customer
*App, phone and web*
- Invoice: `Technosphere_INV-2026-27-03.pdf`. Quotation: `Technosphere_QTN-2026-27-05.pdf`.
  Today's name is `invoice_INV_2026-27_03.pdf`.
- **Customer part:**
  - the first word of the customer's name, skipping M/s, The, Sri, Shri, Mr, Mrs, Ms, Dr;
  - letters and digits only, at most 20 characters;
  - "/" in the number becomes "-";
  - no customer → `Invoice_INV-2026-27-03.pdf`.
- Use it everywhere a PDF is saved, shared or attached, including the Download my data export.
- Add tests for the name rules.

### C5. Accountant invite and "My clients" for accountants
*App, web and server*

Today the owner adds an email and **nothing tells the accountant**. The accountant must find
Simplek, sign up with that exact email and dig into More → Accountant access.

- **a. Automatic email** when the owner adds an accountant:
  - subject "You've been added as the accountant for {Business} on Simplek";
  - an **Open Simplek** button.

  Send it through the project's custom SMTP. For a new email, use Supabase's invite
  (`inviteUserByEmail`, "Invite user" template). For an existing account, send a plain notice email.
  Write the template text for the owner in `NOTES.md`.
- **b. WhatsApp and SMS:** add an optional **mobile** field next to the email, and two buttons:
  - **Send invite on WhatsApp** opens the owner's WhatsApp with the message and link filled in
    (`wa.me/<number>?text=…`);
  - **Send by SMS** (`sms:<number>?body=…`).

  These need one tap from the owner. Fully automatic WhatsApp or SMS needs a paid provider: leave a
  note for later (super admin WhatsApp settings).
- **c. The link opens "Set your password" straight away.** There's no separate "confirm your email"
  step, because opening the emailed link is the proof.
  - The link works **once** and expires after **7 days**. **Resend invite** makes a new one.
  - After that, the accountant logs in with email and password like everyone else. **Forgot
    password?** works as usual.
  - The WhatsApp and SMS invites carry the same single-use link.
- **d. Treated as an accountant automatically.** An email that has been added as an accountant
  never sees onboarding or "Set up your business" (this extends login fix L3), and never needs a
  PAN (C10). It lands on **My clients**.
- **e. My clients:** every business that has added him, showing name, GSTIN, city, invoices this
  month and last invoice date.
  - **Web:** in the left menu, with a company switcher at the top.
  - **Phone:** in the menu.
  - **Choosing a company** opens it view-only with everything: invoices, quotations, customers,
    payments, all reports, GSTR-1, the Tally export, and Excel and PDF downloads.
  - **A bar at the top:** "Viewing {Business} (view only) · Switch company".
- **f. Owner's screen:** each accountant shows "Invited, not joined yet", "Joined on 10 Dec" or
  "Last opened 12 Dec", with **Resend invite** and **Remove**.
- **g. Remove:** access ends at once, the company leaves his list, and he gets an email: "{Business}
  has removed your access on Simplek".
- **h. "Add my own business":** an accountant can set one up later from the menu, but is never
  forced to.
- **Tests:**
  - an invited email signs up through the link → no onboarding, sees My clients;
  - two owners invite the same accountant → two companies in the list;
  - remove → gone at once;
  - an expired or used link → a clear message with "Ask {Business} to resend the invite".

### C6. "Set up later" for the business set-up
*App and web*
- The "Set up your business" screen gets a **Set up later** button for normal sign-ups.
- **After skipping,** Home shows a banner: "Finish setting up your business to make invoices", with
  a **Finish set-up** button.
- **Before set-up,** customers and items can be added.
- **First invoice or quotation:** it asks only for the minimum:
  - business name;
  - **PAN** (C10);
  - GST registered yes or no (and GSTIN if yes);
  - state and address.

  Logo, bank, UPI and signature stay optional.
- Accountants (C5) never see set-up.

### C7. Fingerprint lock only after 30 minutes away
*Phone app*
- If the app was last used **less than 30 minutes ago**, it opens straight in, even after being
  closed.
- After 30 minutes, it asks for the fingerprint or face once.
- **Settings → App lock → "Lock after":** Immediately / 5 minutes / **30 minutes (default)** /
  1 hour.
- Store the last-used time on the phone. A password login never asks (login fix L1).

### C8. Super admin: email and password only
*Admin panel and server. The owner's decision, 9 Dec 2026.*
- Remove the two-factor code from the super admin login.
- **Keep:**
  - the strong password rule;
  - a 15-minute lock after 5 wrong passwords;
  - every admin action logged;
  - **an email alert to the admin address on every admin login**, with time, browser and
    approximate place.
- Note the reduced protection in `SECURITY.md`.

### C9. Ten invoice colour themes on white paper
*App and PDF. Picture: `09-invoice-themes.png`; its source is `09-invoice-themes.html`.*
- **Paper is always white.** Remove "Cream & blue" and "Light yellow & blue": tinted paper makes
  logos and signatures look bad. The logo, signature and QR areas always stay white.
- **Each theme has 3 colours:**
  - **main:** business name, borders, table header, the "Total payable" bar;
  - **accent:** the "TAX INVOICE" / "INVOICE" title and the invoice number;
  - **light tint:** every other item row and the amount-in-words box.

| # | Theme | Main | Accent | Tint |
|---|---|---|---|---|
| 1 | Simplek Navy & Orange | #0B1A33 | #E8590C | #FFF1E8 |
| 2 | Royal Blue & Sky | #1E3A8A | #0284C7 | #EFF6FF |
| 3 | Maroon & Gold | #7F1D1D | #B7791F | #FBF3E4 |
| 4 | Forest Green & Lime | #14532D | #4D7C0F | #F0FDF4 |
| 5 | Teal & Coral | #115E59 | #E4572E | #ECFDF8 |
| 6 | Purple & Rose | #4C1D95 | #BE185D | #F5F3FF |
| 7 | Charcoal & Red | #1F2937 | #DC2626 | #F3F4F6 |
| 8 | Brown & Saffron | #5C3317 | #D97706 | #FFF8EB |
| 9 | Indigo & Teal | #312E81 | #0F766E | #EEF2FF |
| 10 | Black & Grey (best for printing) | #111111 | #4B5563 | #F2F2F2 |

- Businesses on `cream-blue` or `yellow-blue` move to **Royal Blue & Sky** (migration).
- **Settings** shows a small preview of each theme.
- **Readability:** white text on each main colour, and accent text on white, must reach a contrast
  of at least 4.5:1. Adjust a shade slightly if one doesn't.
- Keep the 25 Nov compact layout: 8 items plus the description on one page.

### C10. One PAN = one account (stops free-plan abuse)
*App, web and server*
- **Login is by email and password only.** One email = one account, as now. There's no login by
  mobile number and no OTP login. The **mobile number is only a contact detail**, and the same
  number may be on several accounts.
- **PAN is compulsory** in the business profile: onboarding, and the C6 minimum.
  - Uppercase, format `AAAAA9999A`.
  - For a GST business it's **taken from the GSTIN** (characters 3–12) and locked, so PAN and
    GSTIN always match.
- **One PAN = one Simplek account,** enforced by a **unique index on the server**, not just in the
  app. If it's already used, show:
  > "This PAN is already used in a Simplek account. To get back into that account, use Forgot
  > password or contact us at support.simplek@gmail.com. Or enter a different PAN."
- **Deleting an account doesn't reset the free invoices.** Keep a hash of the PAN with the number
  of invoices used, so a new account with the same PAN carries on the count. Mention this in the
  Privacy Notice.
- **Existing businesses without a PAN** are asked to add it before their next new invoice.
  Existing duplicates are **listed in Admin** for the owner to sort out. Nothing is blocked
  automatically.
- Accountants (C5) don't need a PAN.
- **PAN is personal data:** mask it in the admin panel (`ABCDE****F`) and include it in Download
  my data.
- Later, optional: a paid PAN-verification service. Note it in `NOTES.md` only.

### C11. "View invoices for this item"
*App and web. Picture: `11-items-menu.jpg`.*
- **Where:** each item's ⋮ menu (above Edit item and Delete item), and the item's own page.
- **The list:** every invoice containing the item, showing invoice number, customer, date,
  quantity of this item, line amount, invoice total and status.
- **Summary at the top,** for the chosen period: "12 invoices · 340 NOS sold · ₹61,200 from this
  item".
- **Tap an invoice** to open it with the usual Edit, Delete (with the GST warning), Share,
  Download and Record payment.
- **Filters:** date (this month, last month, this financial year, custom), customer and status,
  plus search by invoice number or customer. The summary follows the filters.
- **Tabs:** **Invoices | Quotations**. Deleted invoices aren't shown. Use the server's paging
  (`lib/paging.dart`, `server_lists.dart`).

### C12. Home greeting by the time of day
*App and web. Picture: `12-greeting.jpg`, which showed "Good morning" at 00:06.*
- **5:00–11:59 am:** "Good morning".
- **12:00–4:59 pm:** "Good afternoon".
- **5:00–6:59 pm:** "Good evening".
- **7:00 pm–4:59 am:** "**Welcome back**" (the owner's choice).
- Use the device's local time. Update the greeting when the app comes back to the screen, and every
  few minutes while it's open.
- Add a test for the boundaries: 4:59, 5:00, 11:59, 12:00, 16:59, 17:00, 18:59, 19:00.

### C13. Invoice number filled in on a new invoice
*App and web*
- The "Invoice number" field shows **the next number Simplek will use** (for example
  `INV/2026-27/10`) instead of an empty "optional" box. The user can keep it or edit it.
- Use the right series: the main series now, and the phone's own series (`P1-…`) once the offline
  work (Part 5) is done.
- **Edited:** check for duplicates as now.
- **Kept as suggested, but used elsewhere before saving:** save with the next free number and say
  "INV/2026-27/10 was just used, so this invoice is INV/2026-27/11." **An edited number is never
  changed silently:** ask instead.
- **Editing an existing invoice** shows its own number, as now.
- Quotations work the same way (`QTN/…`).

### C14. Never lose a half-made invoice
*App and web*
- **a. Warn before leaving.** On New invoice, Edit invoice, New or Edit quotation and the customer
  and item forms: if anything was entered or changed, then back, swipe back or close asks
  **"Leave without saving?"**:
  - **Save as draft** (invoices and quotations only);
  - **Discard**;
  - **Keep editing**, the default.

  If nothing was entered, it leaves without asking.
- **b. Draft invoices:** **Save as draft** next to Save.
  - A draft has **no number yet**. It gets the next number when it's saved as an invoice.
  - It doesn't count toward the 50 free invoices, and isn't in totals, reports, GSTR-1 or Tally
    (as for status `draft` today).
  - The Invoices list gets a **Drafts** filter and a "Draft" badge.
  - Drafts older than 30 days show a reminder. **They're never deleted automatically.**
- **c. Auto-save:** while a new invoice is being made, the form is saved on the device every few
  seconds. After a crash or close, New invoice offers: "You have an unfinished invoice for
  {customer} ({n} items). **Continue** / **Discard**".
- **d.** The log-out warning (L4) also counts unsaved drafts.

### C15. New invoice screen tidy-up
*App and web. Picture: `15-new-invoice.jpg`, a full-length phone screenshot.*
- **a. Item cards:**
  - show the **full item name** (wrap to 2 lines, no "Catering Se…");
  - remove the big **Change** button and the big **✕** box. Tap the name to change the item, and
    use a small ⋮ or trash icon at the card's top-right to remove it.
- **b. Easy to tell apart:**
  - a numbered badge (1, 2, 3) on each card;
  - product and service icons in their own colours (product: orange box; service: blue tag, as on
    the Items list);
  - a light background on every other card.
- **c. One aligned row: Qty stepper | Rate | GST %.**
  - Equal heights, labels above, lined up across all cards.
  - Rate always shows **2 decimals** (110.00, not 110.0).
  - "Amount incl. GST" on its own line, right-aligned and lined up.
- **d. Customer card:** a smaller **Change** (text link or pencil icon), and the full name on two
  lines if needed.
- **e. Remove helper lines:**
  - under the title ("Number set automatically unless you t…");
  - under Invoice number ("Leave blank for automatic numbering…");
  - under Customer GSTIN ("Needed for a B2B sale");
  - under Place of supply ("Compared with your business state…").

  Keep real error messages.
- **f. Dates in full:** "13 Dec 2026", with a calendar icon on the left, no chevron and less
  padding, so both fit side by side at 360 px. Otherwise stack them.
- **g. WhatsApp number and Email** each get the full width. The email was cut off.
- **h. Description:** no ready-made sample text ("Digital signature… Class 3"). An empty box with
  a grey hint: "Optional note for your customer, e.g. details of the work, delivery or event."
  Remove that sample text everywhere it's used as a default or example.
- **i.** Check at 360 and 390 px wide: nothing cut off or overlapping. Apply the same tidy-up to
  New and Edit quotation.

### C16. Welcome tour on first install
*Phone app; web login page. Picture: `16-welcome-tour.png`; its source is `16-welcome-tour.html`.*
- **Before the login and sign-up screen,** the first time after installing (and after Clear
  storage), show **4 swipeable screens**. Each has a real app picture, a heading and one line:
  1. **Make an invoice in a minute:** "GST tax invoices or plain invoices. Prices, taxes and
     round-off are worked out for you."
  2. **Share on WhatsApp, get paid by UPI:** "Send the PDF in one tap. Your customer scans the QR
     and pays the exact amount."
  3. **Know who owes you:** "See what's still to collect on the home screen. Record cash, UPI or
     bank payments in seconds."
  4. **Ready for your accountant:** "Everything your accountant needs, without sharing your
     password." Show four tiles: GSTR-1 report, TallyPrime export, Excel and PDF reports, A login
     for your accountant.
- **Controls:** Skip at the top (screens 1–3), Next at the bottom, page dots.
- **Last screen:** **Start free** (sign-up) and **I already have an account** (login), with "First
  50 invoices free · No card needed".
- **Pictures:** Malnad Kitchen with made-up customers and a masked bank account number, made by
  the same screenshot script as website part 2. Remake them after C9 and C15, so they show the
  new look.
- **Optional:** a "Watch a 1-minute tour" link on screen 1 that streams the website demo video.
  Don't bundle the video in the app.
- **Show it again** from More → Help → **Take the tour**.
- **Web app:** the login page shows the same 4 points beside the form on wide screens.
- Draw the screens in Simplek's own style. Don't copy WhatsApp's look.

---

## Part 3: website part 2, the new pictures and "See it in action"

Do `docs/WEBSITE_CHANGE_REQUEST_2026-11-29_DEMO.md` **after Part 2**, so every picture shows the
new look (C9 themes, C15 New invoice).
- **Sample data:** Malnad Kitchen only, made-up customers, masked bank account number.
- **Reuse:** the same pictures are used for the C16 tour.
- **Layout:** match the owner's approved preview in `docs/design/website-preview/`.

## Part 4: website part 3, all-new website text

Do `docs/WEBSITE_CHANGE_REQUEST_2026-11-29_CONTENT.md`. Prices are already done in Part 0 and
Part 1. Check every claim against the app, and leave out lines for features that aren't live
yet: the offline line, the GST switch line, and the Play Store link.

## Part 5: switch to GST later, and the offline phone app

Do `docs/CHANGE_REQUEST_2026-11-29_OFFLINE_AND_GST_SWITCH.md`:
- **Part G** first;
- then **Part O** in its steps (O1–O5), pushing each step when its tests pass.

**Each device has its own invoice series** (`P1-01`…), as the owner decided on 29 Nov. C13's
filled-in number and C14's drafts must work with it.

---

## Part 6: the iOS app (iPhone)

The owner wants Simplek on the **iPhone** too. The Flutter project already has an `ios/` folder. Two
facts shape this Part:
- **iOS apps can only be built on a Mac**, and the owner's PC is Windows.
- **Publishing needs an Apple Developer Program membership.** It's 99 USD a year, about ₹8,700
  (in India you enrol through the Apple Developer app on an iPhone).

Do everything that doesn't need the owner's Apple account. Leave clear steps for the rest.

### I1. Make the iOS project ready
- **App identity:** bundle ID `in.simplek.app` (write it in `NOTES.md`; it can't change after the
  first upload), display name **Simplek**.
- **Look:** app icons at all sizes from the existing icon, and a launch screen in Simplek navy.
- **Info.plist permission texts** in plain words:
  - Face ID (`NSFaceIDUsageDescription`: "Unlock Simplek with Face ID");
  - photo library and camera, for the logo and signature;
  - saving PDFs to Files.
- **Links:**
  - the `simplek://login-callback/` URL scheme, for sign-up, invite (C5) and reset links;
  - `LSApplicationQueriesSchemes` for `whatsapp` and `sms` (C5 invite buttons, sharing).
- **Plugins:** check every plugin works on iOS: local_auth (Face ID / Touch ID for C7), sharing,
  printing, file saving, image picker, the offline database (Part 5).
  - **Background upload is limited on iOS.** iOS doesn't allow a 15-minute background job. Upload
    when the app opens or comes back to the screen, and use background app refresh when iOS
    allows it. Say so in the help text.
- **Look and feel:** iOS-style back swipe works with C14's "Leave without saving?". Safe areas are
  respected on notch phones. Haptics use the iOS feedback styles.

### I2. Build it without a Mac: GitHub Actions
- Add `.github/workflows/ios.yml` on a **macOS runner**:
  - `flutter build ios --release --no-codesign`;
  - run the tests on an iOS Simulator;
  - keep the unsigned build as an artifact.

  It runs on every push to `master`, and by hand.
- **Signing and upload to TestFlight:** the same workflow, switched on only when the owner adds
  these GitHub secrets:
  - `APPLE_TEAM_ID`;
  - `APP_STORE_CONNECT_API_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID`, `APP_STORE_CONNECT_API_KEY`
    (the .p8 file content);
  - `IOS_DIST_CERTIFICATE_P12`, `IOS_DIST_CERTIFICATE_PASSWORD`.

  Use fastlane match or App Store Connect API-managed signing, whichever is simpler. Never put
  these values in the repo.
- macOS runner minutes cost more on GitHub, so build iOS on pushes to `master` only, not on every
  branch.

### I3. Apple's App Store rules that affect Simplek
- **Paying for Unlimited:** Apple requires its own in-app purchase for subscriptions sold inside an
  iPhone app. So **the iOS app doesn't sell the plan:**
  - no Razorpay buttons and no "Upgrade" buttons or links that lead to buying;
  - it shows the plan and usage ("Free · 12 of 50 invoices used");
  - at the limit, it says "You've used your 50 free invoices." with no buy button.

  Customers upgrade on the website, and the iPhone app then works with Unlimited. Put this behind
  one `isIOS` switch. Note in `NOTES.md` that the owner's Play Store developer should check Google
  Play's billing rules for Android the same way.
- **Delete account inside the app:** Apple requires it, and it already exists (Your data and
  privacy → Delete my account). Make sure it's reachable on iOS.
- **For App Review:**
  - a working **demo login** for Apple's reviewer (a test business with sample invoices). Write
    the steps in `NOTES.md`; the owner creates it;
  - the Privacy Notice URL;
  - the App Privacy answers (data collected: email, name, phone, business and customer details,
    used only for the app; no tracking). Draft them in `NOTES.md`.

### I4. What the owner (or his developer) must do
Write this list for the owner in `NOTES.md` under "Owner's to-dos: iOS":
1. Enrol in the Apple Developer Program, through the Apple Developer app on an iPhone in India.
2. In App Store Connect, create the app "Simplek" with bundle ID `in.simplek.app`.
3. Create an App Store Connect API key and the distribution certificate, and add them as GitHub
   secrets (I2).
4. Create the reviewer's demo login.
5. Fill in the App Privacy answers and screenshots. iPhone screenshots come from the same
   screenshot script as the website, at 6.7" and 6.5" sizes.
6. Install from TestFlight, test, then submit for review.

### I5. Done for this Part
- [ ] The iOS workflow builds green without signing, and the simulator tests pass.
- [ ] Info.plist texts, icons, the URL scheme and the iOS-only switches done.
- [ ] `NOTES.md` has the owner's iOS to-do list, the reviewer steps and the App Privacy draft.
- [ ] Once the owner adds the secrets: a TestFlight build uploads automatically.

---

## Done checklist

- [ ] Parts 0–6 done in order, each change committed separately, each Part pushed once its tests
      passed.
- [ ] `CHANGE-STATUS.md` has a row for every change (P1–P5, C1–C16, D1–D4, website part 3, G,
      O1–O5, I1–I4) with its status.
- [ ] `NOTES.md` has:
      - the accountant invite email text;
      - the Supabase settings the owner must change;
      - open questions.
- [ ] The final summary to the owner: live version, what's not done and why, the hand-test list,
      and his own to-dos.
