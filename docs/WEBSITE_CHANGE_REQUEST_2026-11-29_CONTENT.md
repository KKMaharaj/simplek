# Simplek — Website Change Request, 29 Nov 2026 (part 3): all-new website content

**For:** Claude Code, working in `D:\projects\simple_billing\website`.
**From:** the owner, 29 Nov 2026. Website part 3. Do it after part 1 (pricing) and part 2 (hero
pictures and "See it in action").

## Why

Today the website talks only about **GST invoices**, and it's thin: a few cards and three
questions. Simplek also works for businesses that **aren't registered under GST**, and it does far
more than the site says. The owner wants the content **rewritten completely**:
- detailed, covering everything Simplek does;
- in plain words a shop owner, caterer, trader or freelancer understands on a phone;
- with worked examples using real numbers.

This file has the **final words** for every section, in page order. Use them as written. Keep the
current look: navy, orange and sky colours, Fraunces headings, Inter text, cards, and the scroll
fade-ins.

## Rules for Claude Code

1. **Check every claim against the app before you publish it.** Where the app doesn't do exactly
   what a line says, change the line to match the app, or drop it. Never change the app to match
   the website. List every line you changed or dropped in `NOTES.md` under "Website claims".
   Lines marked **[check]** are the ones most likely to need it.
2. **Nothing invented. The owner confirmed on 29 Nov: no reviews, ratings, testimonials, user counts
   or "trusted by" logos for now.** They'll be added later, from real customers with their
   permission.
3. Don't name other software. The comparison table compares *kinds* of tool.
4. Pricing, the Play Store badge and the contact email are as set in part 1. The "See it in action"
   section is part 2. This file only places them.
5. One page (`index.html`), with anchors for the menu. Section order as below.
6. Every section works at 390 px with no text overlapping. Headings stay short enough to wrap
   cleanly.
7. Update the page title and meta description (section 0).

---

## 0. Page title and Google description

- **Title:** `Simplek: simple billing app for small businesses, GST and non-GST`
- **Description:** `Make GST or plain invoices in a minute, share them on WhatsApp, track who owes
  you, and give your accountant GSTR-1 and Tally files. First 50 invoices free, no card needed.`

## 1. Top menu

Logo "Simplek" · **How it works** · **Features** · **Who it's for** · **Pricing** · **Questions** ·
Log in · **Start free** (orange)

## 2. Hero

- **Eyebrow:** `BILLING FOR EVERY SMALL BUSINESS`
- **Heading:** `Make an invoice in a minute.` / second line in orange: `Get paid faster.`
- **Text:** `Simplek is a simple billing app for shops, traders, caterers, service providers and
  freelancers. Make GST invoices or plain invoices, share them on WhatsApp, and see who still owes
  you, on your phone or your computer.`
- **Buttons:** `Start free` (orange) · `Log in` (outline) · `▶ See how it works` (text button, from
  part 2)
- **Line under the buttons:** `First 50 invoices free · No card needed · GST and non-GST`
- **Play badge:** "Coming soon on Google Play" (part 1)
- **Pictures:** the new phone and invoice (part 2)

## 3. Quick facts strip (just under the hero, four small items in a row; two by two on phones)

| Icon | Bold | Small text |
|---|---|---|
| invoice | GST or plain invoices | Right title, right taxes, every time |
| WhatsApp-style chat bubble (generic, no WhatsApp logo) | Share in one tap | WhatsApp, email or print |
| rupee | Know who owes you | Paid, part-paid and overdue at a glance |
| folder | Ready for your accountant | GSTR-1, TallyPrime and Excel |

## 4. "See it in action" (`#how-it-works`)

The section from part 2, unchanged. Its anchor becomes `#how-it-works` for the menu. Keep `#demo`
working too.

## 5. Who it's for (`#who`)

- **Heading:** `Made for businesses like yours`
- **Lead:** `If you send bills to customers, Simplek is for you, whether you're registered under GST or
  not.`
- **Six cards** (icon, title, one line, then an example in small italic):

| Title | Line | Example |
|---|---|---|
| Shops and traders | Bill walk-in customers and regular buyers, with HSN codes and GST worked out. | *A hardware shop billing a contractor for 40 bags of cement.* |
| Caterers and kitchens | Bill per plate or per event, and collect an advance and the balance later. | *A caterer billing 150 plates for a wedding, with ₹20,000 paid in advance.* |
| Services and freelancers | Bill your work with SAC codes. Send a quotation first if the client wants a price. | *A designer sending a quotation, then an invoice when it's approved.* |
| Repairs and contractors | Bill parts and labour on one invoice. | *An electrician billing wiring materials plus labour charges.* |
| Wholesalers and distributors | Bill other businesses with their GSTIN. IGST is applied automatically for other states. | *A distributor in Karnataka billing a shop in Kerala.* |
| Not registered under GST? | Make clean, professional invoices without any tax lines. | *A home bakery billing a monthly order for a café.* |

## 6. GST or not: Simplek fits you (`#gst`)

- **Heading:** `Registered under GST or not, your invoices come out right`
- **Lead:** `You answer one question when you sign up: is your business registered under GST?
  Simplek sets up everything else.`
- **Two cards side by side:**

**Registered under GST**
- Your invoice is titled **TAX INVOICE**, with your GSTIN.
- Add your customer's GSTIN for business sales (B2B). Simplek checks that it's valid.
- **CGST + SGST** for customers in your state, **IGST** for other states, chosen automatically
  from the place of supply.
- HSN and SAC codes for every item, with a search, so you don't have to remember them.
- A **GSTR-1 report** that builds itself and points out mistakes before you file.

**Not registered under GST**
- Your invoice is titled **INVOICE**. No GSTIN, no tax columns, no confusing fields.
- The same clean, bordered design, with your logo, bank details and UPI QR.
- Payments, dues and reports work exactly the same.
- Registered for GST later? Switch in Settings. After you confirm and verify your GSTIN, new
  invoices become tax invoices. Old invoices stay as they were. (Needs Part G of
  `CHANGE_REQUEST_2026-11-29_OFFLINE_AND_GST_SWITCH.md`. Until that's live, leave this line out.)

## 7. How Simplek works out GST: an example

- **Heading:** `GST, worked out for you`
- **Lead:** `You type the price and the GST rate. Simplek does the rest, to the paisa.`
- **Two worked examples** as small "receipt" cards side by side:

**Same state** (Shivamogga business → Bengaluru customer)

| | |
|---|---|
| Catering, 100 plates × ₹180 | ₹18,000.00 |
| CGST @ 2.5% | ₹450.00 |
| SGST @ 2.5% | ₹450.00 |
| **Total** | **₹18,900.00** |

**Other state** (Shivamogga business → Kochi customer)

| | |
|---|---|
| Steel almirah, 2 × ₹12,500 | ₹25,000.00 |
| IGST @ 18% | ₹4,500.00 |
| **Total** | **₹29,500.00** |

- **Line under:** `Round-off to the nearest rupee and the amount in words ("Rupees Twenty-Nine
  Thousand Five Hundred Only") are added for you.`
- Claude Code: work these numbers out with the app's own rule (`lib/money.dart`), and put them in a
  test so the website and the app can never disagree.

## 8. Everything you need to bill (`#features`)

- **Heading:** `Everything you need to bill. Nothing you don't.`
- **Lead:** `Simplek does one job well: billing and getting paid. Here's everything it does.`
- **Nine feature groups**, as cards in a 3 × 3 grid (one column on phones). Each has an icon, a
  title and three to five short points:

**1. Invoices in a minute**
- Pick a customer, add items, done. Prices and tax rates are remembered.
- Invoice numbers go up by themselves, with your own prefix (for example `INV/2026-27/24`).
- Add a description of up to 300 characters, and your own terms and conditions.
- Edit or delete an invoice when you need to. Simplek warns you if it could affect a GST return
  you've already filed.

**2. Quotations**
- Send a price first, with a "valid until" date.
- When the customer says yes, turn it into an invoice in one tap. Nothing to type again.

**3. Payments and dues**
- Record cash, UPI, bank transfer, card or cheque.
- Full or part payments. Every invoice shows **Paid**, **Partial**, **Sent** or **Overdue**.
- Home shows how much is still **to collect**, and from how many invoices.

**4. Customers and items**
- Save customers once, with mobile, WhatsApp number, address and GSTIN.
- See each customer's invoices, payments and balance in one place.
- Save products and services with price, unit, HSN/SAC and GST rate. Add a new one straight from
  the invoice.

**5. Invoices that look professional**
- A clean, bordered invoice with your **logo**, **signature**, **bank details** and a **UPI QR
  code with the amount filled in**, so customers can pay by scanning.
- Choose your invoice colours: white and blue, white and red, cream and blue, light yellow and
  blue, or white and green.
- Fits 8 items and a full description on one page. Longer invoices continue on page 2.

**6. Share and print**
- Send the PDF on **WhatsApp** or email, download it, or print it.
- Your customer sees exactly what you see.

**7. Reports**
- Sales, collected and dues for any period: today, this month, this quarter, this financial year,
  or your own dates.
- Customer-wise and item-wise reports.
- Download as **PDF, Excel or CSV**.

**8. Ready for your accountant**
- A **GSTR-1 report** with B2B and B2C invoices, checked for missing details before you file.
- **TallyPrime export** with your sales and receipts, ready to import. Customers, ledgers and
  items are created in Tally for you, and importing again doesn't make duplicates.
- Give your accountant their **own view-only login**. No sharing passwords, and you can remove it
  any time.

**9. Phone and computer, in step**
- One login for the web app and the Android app (coming soon on Google Play).
- An invoice made on one shows up on the other.
- Search everything (customers, items, invoices) from one box.
- **Works offline on Android.** Bill anywhere. It uploads by itself when you're back online.
  (Needs Part O of `CHANGE_REQUEST_2026-11-29_OFFLINE_AND_GST_SWITCH.md` and the Android app on
  Google Play. Until both are live, leave this line out.)

## 9. Your invoice, explained

- **Heading:** `Every invoice, complete and correct`
- **Lead:** `Here's what's on a Simplek invoice, and why it matters.`
- **The Malnad Kitchen invoice picture** (from part 2) with **numbered markers** (orange circles
  1–8) on it, and a matching list beside it (under it on phones):
  1. **Your logo and business details**: name, address, GSTIN, phone and email.
  2. **TAX INVOICE or INVOICE**: the right title for your GST registration.
  3. **Invoice number and dates**: numbered in order, with the due date and place of supply.
  4. **Bill to**: your customer, with their GSTIN for business sales.
  5. **Items with HSN/SAC, quantity, rate and GST**: everything your accountant needs.
  6. **Tax split and total**: CGST and SGST, or IGST, then round-off and the amount in words.
  7. **Bank details and UPI QR**: the customer scans and pays the exact amount.
  8. **Terms and signature**: your own terms, and your signature for "Authorised signatory".
- Under it: `Download a sample invoice (PDF)` (from part 2).
- Claude Code: place the markers by percentage on the picture, so they stay in place at every
  size. On phones, show only the numbers on the picture and the list under it.

## 10. Simplek compared

- **Heading:** `Why not a bill book, Excel or full accounting software?`
- **Table** (on phones, scrolls sideways with the first column fixed). Use ✓, ✗ and short words,
  not just colour:

| | Handwritten bill book | Word or Excel | Full accounting software | **Simplek** |
|---|---|---|---|---|
| Time to make an invoice | 5–10 min | 5–10 min | 2–5 min, after training | **About a minute** |
| GST worked out for you | ✗ | Only if you build formulas | ✓ | **✓** |
| Looks professional | ✗ | Depends on you | ✓ | **✓** |
| Share on WhatsApp | Photo of the paper | Save as PDF first | Usually | **✓ One tap** |
| Know who owes you | Flip through pages | Separate sheet | ✓ | **✓ On the home screen** |
| GSTR-1 and Tally for your accountant | ✗ | ✗ | ✓ | **✓** |
| Works on your phone | ✓ | Hard | Sometimes | **✓** |
| Needs training | No | Some | Yes | **No** |
| Cost | Bill books | Software licence | High | **First 50 free, then ₹99 a month** |

- **Line under:** `Full accounting software is built for accountants. Simplek is built for the person
  who sends the bill, and gives your accountant what they need.`

## 11. Up and running in minutes

- **Heading:** `Start billing in three steps`

1. **Create your account.** Sign up with your email. Tell us if you're registered under GST, and
   add your business details, logo, bank and UPI. About 5 minutes.
2. **Add customers and items.** Or add them while you make your first invoice. Simplek remembers
   them for next time.
3. **Send your first invoice.** Pick a customer, add items, check the PDF and share it on WhatsApp.

- Button: `Start free`

## 12. Pricing (`#pricing`)

As in part 1, with one more line under the two cards:
`Every invoice you create counts toward your 50 free invoices, even if you delete it later. Drafts
don't count.`

## 13. Safe and private

- **Heading:** `Your data is safe, and it's yours`
- **Four items** in a grid (icon, bold title, line):
  - **Stored safely online.** Your invoices are kept on secure servers, not on one phone. Lose your
    phone, and nothing is lost.
  - **Only you can see it.** Your data is visible only to you and the people you invite, like your
    accountant.
  - **Lock with your fingerprint.** On the phone, open Simplek with your fingerprint or face.
  - **Take it with you.** Download all your data, or a backup, at any time. You can also correct
    it or delete your account. We follow India's data protection law, the DPDP Act 2023.
- Link: `Read our Privacy Notice`
- Claude Code: only say "backed up every night" once the nightly backup (B5) is live and a restore
  has been tested. Until then, leave it out.

## 14. Why the name Simplek?

Keep the current section as it is: Simple + Lekka, with the Kannada word ಲೆಕ್ಕ.

## 15. Questions (`#faq`)

- **Heading:** `Questions people ask`
- Show all of them, grouped under small sub-headings. Keep the current open/close style:

**Getting started**
- **Is Simplek really free?** Yes, your first 50 invoices are free, with every feature. No card is
  needed to sign up. After 50 invoices, it's ₹99 a month or ₹999 a year for unlimited invoices.
- **Do I need to be registered under GST?** No. If you aren't registered, Simplek makes plain
  invoices titled "INVOICE", with no tax lines. If you are, it makes GST tax invoices.
- **Does Simplek work without internet?** Yes, the Android app works fully offline. Make
  invoices, share them and record payments anywhere. Everything uploads by itself when you're
  back online. The web app needs internet. (Show only once Part O and the Play Store app are
  live.)
- **I registered for GST after I started. What happens?** Switch to GST invoices in Settings.
  You confirm that you'll collect and pay GST, enter your GSTIN and verify it. From then on every
  invoice is a tax invoice, and your old invoices stay as they were. (Show only once Part G is
  live.)
- **Do I need a computer?** No. Simplek works on your phone's browser now, and the Android app is
  coming soon. On a computer, use the web app at the same login.
- **How long does it take to start?** About 5 minutes to add your business details, then about a
  minute for each invoice.
- **Can I add my logo and signature?** Yes. Add your logo, signature and UPI QR once, and they
  appear on every invoice.

**GST and invoices**
- **Does Simplek work out CGST, SGST and IGST?** Yes. It compares your state with the customer's
  place of supply and applies CGST + SGST or IGST automatically.
- **Does it check my customer's GSTIN?** Yes. It checks the GSTIN's format and check digit as you
  type, and can verify it online.
- **Can I edit or delete an invoice?** Yes. If your business is registered under GST, Simplek warns
  you first, because changing an invoice after filing can cause differences in your GST returns.
- **Can I choose my own invoice numbers?** Yes. Set your own prefix, and Simplek numbers each
  invoice in order. You can also type a number yourself.
- **Does Simplek file my GST returns?** No. Simplek prepares your GSTR-1 report and files for your
  accountant or tax software. Filing is done on the GST portal.
- **Does it do e-invoicing (IRN) or e-way bills?** Not yet. **[check]**

**Payments and accountant**
- **Can customers pay me through the invoice?** Yes. The invoice has your UPI QR with the amount
  filled in, and your bank details. Money goes straight to you. Simplek never handles it.
- **Can my accountant see my invoices?** Yes. Give them their own view-only login, and remove it any
  time.
- **Does it work with Tally?** Yes. Export your sales and receipts for TallyPrime from Reports, and
  your accountant imports the file.
- **Does Simplek do purchases, stock or expenses?** No. Simplek focuses on billing: invoices,
  quotations, payments and dues. Your accountant takes the rest into their accounting software.

**Data and account**
- **Is my data safe?** Yes. It's stored on secure servers, only you and the people you invite can
  see it, and you can lock the phone app with your fingerprint.
- **Can I get my data out?** Yes. Download all your data, with every invoice as a PDF, from
  Settings, any time.
- **What if I forget my password?** Tap "Forgot password?" on the login screen, and we'll email you
  a code to set a new one.
- **How do I get help?** Email support.simplek@gmail.com and we'll reply within one working day.

Also add **FAQPage structured data** (JSON-LD) with these questions and answers, so Google can show
them.

## 16. Final call to action

- Dark navy band.
- **Heading:** `Your next invoice could be out in a minute.`
- **Text:** `First 50 invoices free. No card needed.`
- **Buttons:** `Start free` · `See how it works`

## 17. Footer (four columns; stacked on phones)

- **Simplek:** logo and "Simple billing for small businesses." Under it, "Coming soon on Google
  Play" (part 1).
- **Product:** How it works · Features · Who it's for · Pricing · Questions
- **Help:** support.simplek@gmail.com · Log in · Forgot password
- **Legal:** Privacy Notice · Terms of Service
- **Bottom line:** `© 2026 Simplek · Simple + Lekka: your business's numbers, kept simple.`

## Done checklist

- [ ] All sections in this order, with these words, except lines changed after checking against
      the app. Those are listed in `NOTES.md` under "Website claims".
- [ ] The worked GST examples come from `lib/money.dart`, with a test.
- [ ] No reviews, ratings, user counts or other software named.
- [ ] Menu anchors work. FAQ JSON-LD is valid (Google Rich Results test). The title and description
      are updated.
- [ ] Checked at 1440, 1024, 768 and 390 px: no overlapping text, the table scrolls on phones, and
      the invoice markers stay in place.
- [ ] Lighthouse on mobile: Performance, Accessibility and SEO ≥ 90.
- [ ] Pushed to `master` and the live site checked. `CHANGE-STATUS.md` updated with screenshots.
