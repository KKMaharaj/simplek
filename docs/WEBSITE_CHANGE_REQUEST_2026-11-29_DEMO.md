# Simplek — Website Change Request, 29 Nov 2026 (part 2): new hero pictures and a "See it in action" section

**For:** Claude Code, working in `D:\projects\simple_billing`.
**From:** the owner, 29 Nov 2026. Website part 2. Do it after part 1
(`CHANGE_REQUEST_2026-11-29_PRICING.md`).
**Mock-up:** `docs/design/website-demo/preview.html` (it still shows the old sample name "Malabar Traders"; the real pictures must show Malnad Kitchen), with screenshots `mockup-mobile.png`,
`mockup-web.png` and `mockup-phone.png`. It's a working prototype with the real 26 Nov screenshots
and the owner has seen it. Reuse its layout and script. The final screens must come from the
current app.

## What the owner wants

The website still shows the **old purple app** and the **old invoice**. He wants:
1. The hero pictures replaced with the new design and the new invoice format.
2. A **"See how it works" button** in the hero, and directly **below the hero** a preview section.
   The section has a **toggle: Mobile app | Web app**, and steps through the real screens like a
   short video:
   - **Mobile:** home, create an invoice, the invoice, share it, record payment, reports, and how
     the invoice looks printed.
   - **Web:** what you see after logging in on the website: dashboard, invoices, new invoice,
     the invoice, reports, settings.
   - Each screen has a short description.

## Sample data: Malnad Kitchen only

The owner said: **use Malnad Kitchen.** It's his own business, and he's happy for its name and
details to be shown. **Don't use Malabar Traders anywhere.** It isn't his business, and it appears in
today's sample screenshots.
- **Malnad Kitchen**, GST-registered, Shivamogga, Karnataka, is the business on **every** screen
  (home, lists, reports, settings) and on the invoice PDF, with its logo, UPI QR and signature.
- **Mask the bank account number** on public pictures, for example `XXXXXXXX6049`. Showing a full
  account number on a public website invites fraud. Keep it full only if the owner says so.
- **Customers:** use made-up names, not real customers. For example Sri Lakshmi Stores, Ravi Kumar,
  Hotel Sahyadri, Green Leaf Caterers, Nandi Electricals. The current screenshots show "Principal
  JNNCE" and "Kiran N P & Associates", which may be real people.
- Items that suit a kitchen and caterer: catering per plate, meals, snacks, outdoor catering. Use
  real HSN/SAC codes, for example 996331 for catering services.
- Realistic amounts. Invoices in different states: Paid, Partial, Sent, Overdue. Dates in the
  current financial year. Numbers like `INV/2026-27/24`.
- All of it comes from **one sample-data file** used by the screenshot script, never from the live
  database.
- Also replace Malabar Traders in any other sample data the website or tests show the public, for
  example the old hero invoice.

## D1. Capture the screens from the real app

Extend `test/screenshots_test.dart`, or add `tool/website_screens/`, so **one command** makes every
picture again after any UI change. Write the command in `website/README.md`.

- **Phone:** 390 × 844, 2× pixel ratio, light theme, Android-style status bar left out.
- **Web:** 1440 × 900, 2× pixel ratio, **with the full app frame (white sidebar)**, as a logged-in
  user sees it. The 26 Nov `home-web.png` has no sidebar, so it doesn't count.
- Save as WebP (quality ~82) **and** PNG fallback in `website/screens/`, each **≤ 120 KB** as WebP.
  Give every file a fixed name so the page doesn't change when the pictures are remade.

| # | Phone (`m-…`) | Web (`w-…`) |
|---|---|---|
| 1 | `m-home`: Home, Malnad Kitchen | `w-dashboard`: dashboard with sidebar |
| 2 | `m-new-invoice`: New invoice, customer chosen, 3 items, totals with CGST/SGST visible (scroll so the items and totals show) | `w-invoices`: Invoices list, status chips, filters, "Showing 1–25 of …" |
| 3 | `m-invoice-view`: the in-app invoice preview with Share, Download, Record payment | `w-new-invoice`: New invoice, filled, totals side by side |
| 4 | `m-share`: Simplek's own share options (WhatsApp, Email, Print, Download). If the app goes straight to Android's share sheet, use the invoice view with the Share button highlighted instead. **Don't draw WhatsApp's or Android's own screens.** | `w-invoice-view`: invoice preview with the PDF |
| 5 | `m-payment`: Record payment, part payment by UPI | `w-reports`: Reports, with period, tiles, GSTR-1 card and the Tally / Excel / PDF exports |
| 6 | `m-reports`: Reports on the phone | `w-settings`: Settings → business profile with logo, bank, UPI |
| — | `invoice-page-1`: the Malnad Kitchen invoice PDF, page 1, at 1240 px wide, with the new footer "made with Simplek" | — |

Also export that invoice as **`website/sample-invoice.pdf`** (real PDF, about 100 KB) for a
"Download a sample invoice" link.

## D2. Hero

- Replace `app-home.*` with `m-home`, inside the same phone frame, and `invoice-sample.*` with
  `invoice-page-1`. Keep the same arrangement: invoice behind, phone in front.
- Under "Start free" and "Log in", add a third, text-style button **"▶ See how it works"**. It
  scrolls smoothly to `#demo` and focuses the section heading.
- Add **"How it works"** to the top menu, after "Why Simplek".
- The hero pictures load straight away (`fetchpriority="high"` on the phone). Give each picture its
  `width` and `height` so the page doesn't jump.

## D3. "See it in action" section (`#demo`), straight after the hero

Layout as in the mock-up:
- **Eyebrow** "See it in action".
- **Heading** "From new invoice to paid, in a few taps."
- **Lead** "This is the real app, not a drawing. Switch between the phone app and the web app to
  see each step."
- **Toggle** on the right, "Mobile app | Web app": `role="tablist"`, ≥ 44 px tall.

**Mobile mode** (as `mockup-mobile.png`): the phone frame on the left; on the right a numbered
list of steps, each with a title and one line. The current step is highlighted, with an orange
progress bar.

| Step | Title | Description |
|---|---|---|
| 1 | Your business at a glance | To collect, total sales and recent invoices, as soon as you open the app. |
| 2 | Create an invoice | Pick a customer, add items. GST, CGST/SGST or IGST and round-off are worked out for you. |
| 3 | Check it before you send | See the invoice exactly as your customer will. |
| 4 | Share on WhatsApp | Send the PDF on WhatsApp or email, or print it. |
| 5 | Record the payment | Cash, UPI, bank or cheque, in full or in part. Dues update themselves. |
| 6 | Reports for your accountant | Sales, dues, GSTR-1 and a TallyPrime export, for any period. |

**Web mode** (as `mockup-web.png`): a browser frame with the address `simplek.in/app`, the screen
inside, the caption under it, then a row of step tabs.

| Step | Tab | Caption |
|---|---|---|
| 1 | Dashboard | What to collect, sales, collected and recent invoices, on a big screen. |
| 2 | Invoices | Search, filter by status and date, and see who still owes you. |
| 3 | New invoice | Customer, items and totals side by side, with the GST split shown as you type. |
| 4 | Invoice | Print it, download it or share it, exactly as your customer sees it. |
| 5 | Reports | Sales, customer-wise, item-wise and GSTR-1, with Excel, PDF and Tally exports. |
| 6 | Settings | Your business, logo, signature, bank, UPI and invoice terms in one place. |

**Below both modes**, a "printed invoice" strip:
- the `invoice-page-1` picture on paper;
- the text "Bordered, GST-ready invoices with your logo, bank details, UPI QR and signature.";
- two links: **"View full size"** (opens the picture large, closes with ✕ or Escape) and
  **"Download a sample invoice (PDF)"**.

**How it behaves:**
- It plays like a short video. It moves to the next step every **4.5 s**, with the progress bar,
  and loops.
- Controls: ‹ Previous, Pause/Play, Next ›. Clicking or tapping a step jumps to it. Left and right
  arrow keys work. Swipe works on phones.
- It **pauses** while the pointer is over it or a control has focus, and when the section is off
  screen.
- **Reduced motion:** with `prefers-reduced-motion`, no auto-play and no fades. Steps change only
  when the visitor chooses one.
- Default mode: **Mobile** on screens under 1024 px, **Web** from 1024 px. The visitor's choice is
  kept while they stay on the page.
- **Phones (< 860 px):**
  - Mobile mode: the phone frame at about 300 px wide, centred, with the step list under it.
  - Web mode: the browser frame full width, with the step tabs scrolling sideways.
- Every screen has `alt` text describing it, for example "Simplek phone app: new invoice with
  three items and CGST and SGST totals".

**Speed:**
- Load the section's pictures only when it's within one screen of view (`loading="lazy"` plus an
  IntersectionObserver).
- Preload only the next picture.
- The whole section stays under **1.5 MB**.
- No video file and no outside scripts, so the page stays fast on mobile data.

**Optional, if it's quick:** use the same frames to make a 25–30 s
`website/media/simplek-demo-mobile.mp4` (H.264, 1080 × 1920, captions burned in) that the owner
can share on WhatsApp and Instagram. It isn't embedded on the page.

## D4. Tidy-up

- Delete the old `app-home.*` and `invoice-sample.*` once nothing uses them.
- The rest of the page stays as it is. Other website parts (non-GST wording, new features, more
  questions, simplek.in readiness) come in later change files.

## Done checklist

- [ ] One command remakes every picture. All of them come from the current app, with the sample
      data: Malnad Kitchen only (no Malabar Traders), made-up customers, masked account number.
- [ ] The hero shows the new design and the new invoice. "See how it works" scrolls to the
      section.
- [ ] Toggle, steps, auto-play, pause, keyboard, swipe, reduced motion, lightbox and sample PDF
      download all work. Checked at 1440, 1024, 768 and 390 px, in Chrome and on an Android
      phone.
- [ ] No text overlaps at any width. Picture sizes as above. Lighthouse on mobile: Performance and
      Accessibility ≥ 90.
- [ ] Committed, pushed to `master`, live site checked. `CHANGE-STATUS.md` updated with
      screenshots of the live section.
