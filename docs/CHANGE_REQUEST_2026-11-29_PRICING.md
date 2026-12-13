# Simplek — Change Request, 29 Nov 2026: new prices, free plan of 50 invoices, Play Store and contact

**For:** Claude Code, working in `D:\projects\simple_billing`.
**From:** the owner, 29 Nov 2026. This is part 1 of the website changes. More parts follow one by
one.
**Replaces:** the plan numbers in `CHANGE_REQUEST_2026-11-26_SUPER_ADMIN.md` (S4: 250 free
invoices; ₹250 a month or ₹1,500 a year) and the question in `NOTES.md` "250 in total or 250 a
month?". Everything else in S4 stays as built.

## The owner's decisions

| | Decision |
|---|---|
| Free plan | **The first 50 invoices, in total** (not per month). No card, no billing, nothing to set up. |
| Deleted invoices | **Still count**, as now. Owners can still delete with the GST warning. A deleted invoice still uses up one of the 50. Drafts don't count, as now. |
| Paid plan ("Unlimited") | **₹99 a month or ₹999 a year.** Unlimited invoices. |
| Android app | Not on Google Play yet. The website says **"Coming soon on Google Play"**. |
| Contact | **support.simplek@gmail.com** is shown on the website. |

## P1. Plans in the database and the app

- **Add a new migration** that updates the two plan rows. Don't edit
  `20261127000006_plans_usage.sql` if it has already been applied. Check with
  `supabase migration list` first. If it hasn't been applied, a new migration after it is still the
  safest way.
  - `free`: `invoice_limit = 50`, `limit_period = 'lifetime'`, prices 0.
  - `unlimited`: `price_monthly = 99`, `price_yearly = 999`, no limit.
  - Record the new numbers in `NOTES.md`, and mark the "250 in total or a month?" question as
    answered.
- **Nothing in the app may hard-code 250, ₹250 or ₹1,500.** Search `lib/`, `supabase/`, `test/`,
  `website/` and `docs/Simplek_Test_Plan.xlsx`. Every screen reads the plan from the server:
  - Settings → Your plan: "Free · 12 of 50 invoices used";
  - the notice on Home at 80%, which is now **40 of 50**;
  - the limit dialog: "You've used your 50 free invoices. Upgrade to Unlimited: ₹99 a month or
    ₹999 a year.";
  - Admin → Plans and Dashboard.
- **"Enforce plan limits" stays off.** Don't switch it on. The owner switches it on when payments
  work. Note in `NOTES.md`: when it's switched on, any business that already has more than 50
  invoices hits the limit at once. Before then, the owner decides in Admin → Businesses whether to
  move existing businesses to Unlimited for free.
- Update the SQL tests and Flutter tests that used 250 to use the plan's own limit. A test that
  breaks when the number changes is testing the wrong thing.

## P2. Website: pricing words everywhere (`website/index.html`)

Change every place that says 30 invoices a month:

1. **Google description** (`<meta name="description">`):
   "Create GST and simple invoices in a minute, share them on WhatsApp and get paid. Your first 50
   invoices are free, no card needed."
2. **Hero line under the buttons:**
   "First 50 invoices free · No card needed · A login for your accountant"
3. **Pricing section**:
   - Heading stays "Simple pricing too".
   - Lead: "Your first 50 invoices are free. No card, no billing. After that, ₹99 a month."
   - **Free** card: **₹0**. Under it: "Your first 50 invoices". Points:
     - GST and non-GST invoices and quotations
     - Payments and reports
     - No card needed
     - Button **Start free**.
   - **Unlimited** card (keeps "Most popular"): **₹99 / month**. Under it: "or ₹999 a year (save
     ₹189)". Points:
     - Unlimited invoices
     - Everything in Free
     - Upgrade when you reach 50
     - Button **Start free**. Everyone starts on Free.
4. Don't change the AI example "15 people at ₹250 each". That's an invoice amount, not a price.

## P3. Website: "Coming soon on Google Play"

- In the hero, below "Start free" and "Log in", add a small, greyed-out, **not clickable** badge:
  Android logo + "Coming soon on Google Play". Add the same badge in the footer.
- **Don't use Google's official "Get it on Google Play" badge artwork.** Google only allows it as
  a link to a published app. Use Simplek's own style: an outline pill with a plain Android robot
  icon (Material "android" icon, or a simple SVG) and the words.
- Anywhere the site says "Android app and web", make it "Web app now, Android app coming soon".
  This includes the "Your phone and your computer, in step" card. Add "(Android app coming soon)"
  after "the Android app".
- Keep this as one switch in the HTML, for example a single `data-play-store` element and a
  comment `<!-- When the app is live: replace with the official badge linking to the Play Store
  page -->`. Then it can be changed in one place when the app is published.

## P4. Website: contact email

- **Footer:** add "Help: support.simplek@gmail.com" as a `mailto:` link, before Privacy Notice.
- **Questions section:** add a question at the end:
  - **"How do I get help?"**
  - "Email support.simplek@gmail.com and we'll reply within one working day."
- **Privacy Notice and Terms:** fill the "contact email" placeholder with support.simplek@gmail.com.
  Leave the legal name, postal address, grievance officer and courts as placeholders. The owner
  will give those separately.
- In the app, set Admin → Platform settings → support contact to the same email, if it's empty.

## P5. Terms of Service: section 5 "Plans and payment" (`website/terms.html`)

Replace the placeholder with the plan facts, and keep a placeholder for the billing rules:

> **Free plan.** Your first 50 invoices are free. Every invoice you create counts toward the 50,
> including invoices you later delete. Drafts don't count. No card is needed.
>
> **Unlimited plan.** ₹99 a month or ₹999 a year, for unlimited invoices.
>
> [How payment, renewal, cancellation, refunds and GST on the subscription work: to be added
> before paid plans start.]

The page still says "Draft: to be reviewed by a lawyer before launch".

## Done checklist

- [ ] New plans migration applied, with a backup first. Admin → Plans shows Free 50 (in total)
      and Unlimited ₹99 / ₹999.
- [ ] `grep -rn "250\|1,500\|1500\|30 invoices" lib/ website/ supabase/functions/` finds no plan
      number left. Invoice amounts in examples and tests are fine.
- [ ] Settings → Your plan, the 40-of-50 notice and the limit dialog checked with a test account.
- [ ] Website checked at 1440, 900 and 390 px:
      - pricing cards, hero line and Play Store badge;
      - the badge isn't a link;
      - footer email opens the mail app.
- [ ] Terms section 5 and the contact email on both legal pages.
- [ ] `flutter analyze`, `flutter test` and the SQL tests pass. Each part committed separately.
      `CHANGE-STATUS.md` updated. Pushed to `master`, and the live site and `version.json`
      checked.
