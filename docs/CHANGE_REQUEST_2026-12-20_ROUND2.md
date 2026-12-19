# Simplek — Change Request, 20 Dec 2026: round 2 (bugs, screens, reports, GSTR-1 JSON, demo, stock)

**For:** Claude Code, working in `D:\projects\simple_billing`.
**From:** the owner, 19–20 Dec 2026, after testing **1.9.3** on his phone.
**Pictures:** `docs/design/2026-12-20/`. The file names start with the change number below.

The owner says this is the full list from his side for now. Build it straight through in the order
below.

## Rules for this round

- **Re-read first:** `CLAUDE.md`, `NOTES.md`, `CHANGE-STATUS.md` and
  `WEEKLY_SUMMARY_2026-12-13_TO_20.md`.
- **Phone and web, both.** Every change applies to the **phone app and the web app** (same Flutter
  code), unless it's phone-only by nature (fingerprint lock, offline copy, the phone's share sheet).
  Check each one:
  - on a phone, at 360 and 390 px;
  - in the web app, at 1440 and 1024 px;
  - in **light and dark mode**.
- **Text:** nothing may be cut off with "…", squeezed letter by letter, or overlapping.
- **As before:**
  - commit each change separately;
  - back up the database before every migration;
  - `flutter analyze`, `flutter test` and the SQL tests must pass before each push;
  - push at the end of each Part and check the deploy;
  - keep `CHANGE-STATUS.md` up to date;
  - write open questions in `NOTES.md` and carry on.
- **At the end, give the owner one summary:**
  - the live version;
  - what's done and what isn't;
  - the hand tests to do on his phone;
  - his own to-dos.

---

## Part A: bugs, fix first

### R1. The Invoices list shows invoices twice
*Picture: `34-invoices-list.jpg`*
- It says "10 invoices · Page 1 of 1" but shows about 18 rows. These appear twice:
  - CA Chethan ₹4,800;
  - Commissioner ₹7,800;
  - Surya Nirbhar ₹2,500;
  - CA Nagaraj ₹6,000;
  - Technosphere ₹11,000;
  - CA Narendra ₹2,550;
  - Volmac ₹5,000.
- **Likely cause:** the phone's offline copy and the server page are both added, or a page is
  appended twice. Check the 11 Dec stagger animation as well.
- **Fix:** each invoice appears once (key by id). Check Quotations, Customers, Items and Payments
  for the same bug.
- **Test:** a list test with the offline copy and the server page together.

### R2. Orange shapes drawn over the lists
Half-pill orange shapes appear over the rows while scrolling. They're left over from the "Create" /
"New customer" / "Add item" button. Nothing may be drawn over rows.

### R3. Customer History: tapping an invoice does nothing
*Picture: `34-customer-history.jpg`*
- It must open the invoice view, with Share, Download, Record payment, Edit and Delete.
- Quotations and payments listed there must open too.

### R4. Dark mode: text you can't read
*Pictures: `25-dark-address.jpg`, `34-customer-history.jpg`*
- **The Business address notice** ("Choose your district and PIN code…") is light text on a light
  peach box.
- **On Customer History,** "Total billed", "Outstanding" and the ₹ amount are dark on navy.
- **Check every screen in dark mode:** notices, banners, chips, tiles, empty states, error text,
  dialogs and the PDF preview frame. Use theme colours, never fixed light colours. Contrast must be
  at least 4.5:1 in both themes.

### R5. PIN code fills the address by itself, with no post office list
*Picture: `26-pin-postoffice.jpg`*
- **A 6-digit PIN fills State, District and City/Town automatically.** Remove "Choose the post
  office for …".
- **City/Town:** the main town for that PIN (the post office's taluk or block, or the district
  HQ). It stays editable.
- **The likely reason the district isn't filled today:** the PIN service gives old names
  ("Shimoga"), while our list uses the official LGD names ("Shivamogga").
  - Map old and alternative names to the LGD district: Shimoga/Shivamogga, Mysore/Mysuru,
    Bangalore/Bengaluru, Belgaum/Belagavi, Gulbarga/Kalaburagi, Bellary/Ballari,
    Bijapur/Vijayapura, Tumkur/Tumakuru, Chikmagalur/Chikkamagaluru and the like, for all
    states.
  - Add tests.
- **Two districts for one PIN** (rare): ask to choose between those districts only.
- **The spinner must stop.** On no internet, failure or a 5-second timeout, say "Couldn't find this
  PIN code. Choose the state and district yourself." and leave the fields editable.
- **Everywhere:** onboarding, Business details (R8), Settings and the customer address form.

### R6. Items page: the filter chips are hidden
*Picture: `35-items-list.jpg`*

The All / Products / Services chips are tucked under the title, and only their bottom edge
shows. Show them in full below the title.

### R7. Settings: "Lock after" squeezed one letter per line
*Picture: `27-settings-lock.jpg`*
- Put the label on its own line, with the dropdown under it.
- Then check **every Settings row** at 360 and 390 px, light and dark, for squeezed, cut-off or
  overlapping text.

---

## Part B: screens

### R8. More page: top card, and a short Business details screen
*Pictures: `23-more-header.jpg`, `24-settings-colours.png`*
- **Top card on More:**
  - the business's own **logo** instead of the "VS" initials (initials only when no logo is
    uploaded);
  - the **full business name**, wrapping to 2 lines, never "Vallabha Sign Serv…", with the GSTIN
    or city in small text under it;
  - a small **pencil icon** in place of the big "Edit" button (44 px tap area, labelled "Edit
    business profile" for screen readers).
- **The pencil opens a short "Business details" screen,** not the whole Settings page:
  - business name, phone, WhatsApp number and address (with R5's PIN fill);
  - the **login email read-only**, with a lock icon and "Contact support to change your login
    email";
  - GSTIN and PAN read-only (they change only through their own flows);
  - **Save** at the bottom, and under it a link **"All business settings →"**.

### R9. Settings: invoice colour picker, sample button, and clear saving
*Picture: `24-settings-colours.png`*
- **Invoice colour: 3 themes per row.**
  - All tiles the same height. Names wrap to at most 2 lines, with nothing cut off.
  - Show "Black & Grey" with a small "Best for printing" tag, in place of the cut "(best for…".
- **"Preview a sample invoice"** becomes a **full-width** button.
- **Save:**
  - a **Save** button at the top right of Settings, and a full-width Save at the bottom, enabled
    only when something changed;
  - device-only preferences (theme, fingerprint, lock time) apply at once, with a small "Applied"
    tick;
  - everything else needs Save;
  - leaving with unsaved changes asks "You have unsaved changes. **Save** / **Discard** / **Keep
    editing**";
  - **offline,** Save still works and says "You're offline. Your changes are saved on this phone
    and will upload when you're back online." Settings that need internet (PIN lookup, GSTIN
    verify) say so.

### R10. Home redesign
*Mock-up: `33-home-redesign.png` (approved direction); its source is `33-home-redesign.html`.*

Top to bottom:
1. **Header:** the business logo (not initials), the greeting (C12), the business name, search and
   refresh.
2. **Navy card:**
   - "To collect ₹X, from N unpaid invoices";
   - a thin split bar, **Overdue** (red) / **Not due yet** (sky), with amounts and counts. Tap it
     for the Dues report;
   - the orange **New invoice** button.
3. **"Create new"** heading over four tiles, each with a small "+": **Quotation**, **Customer**,
   **Payment** (Record payment) and **Item**.
   - **Remove the "Invoice" tile**, since the big button already does it.
   - Each tile opens the "new" screen directly.
4. **Period chips:** Today · Week · **Month** (default) · Year · Custom. Under them, 3 tiles:
   - **Sales**, with ▲/▼ % against the previous period;
   - **Collected**, with its % of sales;
   - **Invoices**, with the number of quotations.
5. **"Last 7 days" bar chart:** today in orange. Tap a bar for "Thu 17 Dec · ₹12,500 · 3
   invoices". The web app gets a 7 / 30 days switch.
6. **"Needs attention":**
   - overdue invoices, showing days overdue and the amount, with a **Remind** button. It opens
     WhatsApp with a polite reminder in the C2 layout ("Hello *{name}*, this is a gentle reminder
     that invoice *{no}* for *₹{amount}* was due on {date}…");
   - quotations expiring in the next 2 days, with **Follow up**;
   - "See all dues" opens the Dues report.
7. **"Money in this month":** one stacked bar for UPI / Cash / Bank / Card / Cheque, with amounts
   and %.
8. **Two small cards side by side:**
   - **Top customers** (top 3 with bars);
   - **Best sellers** (top 3 items by quantity, with bars).

   Each opens its report.
9. **Recent invoices** (R11).

- **Period:** all figures follow the period chips, except the 7-day chart.
- **Totals:** use the same rules as Reports (no drafts, no deleted invoices), and work offline from
  the phone's copy.
- **New business:** friendly empty states ("Your first invoice will show here").
- **Charts:** drawn with the app's own widgets (no heavy chart library), each with a text
  alternative.

### R11. Lists without letter boxes, with full names and quiet status text
*Applies to Invoices, Customers, Items, Quotations, Payments and Home's Recent invoices. Pictures:
`31-home-quick-actions.jpg`, `34-invoices-list.jpg`, `35-customers-list.jpg`,
`35-items-list.jpg`.*
- **Remove** the letter boxes (V, C, M, S, T, U…) and the tag/box icons on Items.
- **The name uses the full width,** wrapping to 2 lines, **never "…"**.
- **The second line, in full:**
  - Invoices: invoice number · date · due date · status;
  - Customers: mobile;
  - Items: "Service · ₹2,500 · 18% GST" or "Product · NOS · ₹450 · 5% GST".
- **Amount on the right,** aligned across rows.
  - Customers show "₹13,000 due" in small orange, or "All paid" in small green.
- **Status:** small coloured text with a dot (R12), never a chip, never overlapping the amount.
  - **Home Recent invoices:** status only as small text at the end of the second line, for example
    "INV/2026-27/P1-01 · 07 Dec 2026 · ● Unpaid".
- **The floating buttons** ("Create", "New customer", "Add item") never cover a row:
  - the list gets bottom space so the last row scrolls above the button;
  - the button shrinks to a round "+" while scrolling.
- **Keep the ⋮ menu** only where it has actions (Edit, Delete, View invoices…), small and aligned.
- **New invoice item cards (C15b):** replace any icon box with a small text tag, "Product" (orange)
  or "Service" (blue).

### R12. Status names: "Sent" becomes "Unpaid"
- **Everywhere:** lists, filters, reports, exports, website text and tests.
- **The statuses:** **Unpaid · Part paid · Paid · Overdue**, plus **Draft**. "Partial" displays as
  "Part paid".
- **Small and quiet:** plain small text with a dot, no pill and no extra row height.
  - Colours: Unpaid grey, Part paid orange, Paid green, Overdue red.
  - The word is always shown, never colour alone.

### R13. Invoices list: filters, sort and summary
*Mock-up: `33-home-redesign.png`, third phone.*
- **Search box.**
- **Status chips with counts:** All · Unpaid · Overdue · Part paid · Paid · Draft.
- **A date chip** (This month ▾) and a **Customer ▾** filter.
- **Sort menu** (top right):
  - **Newest first** (default);
  - Oldest first;
  - Amount high → low;
  - Amount low → high;
  - Due date soonest;
  - Customer A–Z.
- **A summary strip** for the current filter: "4 unpaid invoices · ₹28,100 due".
- **Month headers** ("DECEMBER 2026"). Rows as in R11. Overdue rows show "● Overdue 12 days".
- **Remembered:** filters and sort stay while the app is open. Use the server's paging, and the
  offline copy on the phone.

---

## Part C: reports and GSTR-1 JSON

### R14. Reports: a real list of reports
*Pictures: `29-reports-list-other-app.jpg`, `29-sale-report-other-app.jpg`, from another app the
owner likes. Don't copy its look; take the idea.*

The Reports page becomes a **grouped list with a search box**. Today's overview stays at the top
as a "Summary" card. Only reports Simplek has data for: no purchases, stock or expenses.

| Group | Reports |
|---|---|
| **Sales** | Sale report (invoice-wise: count, total sale, balance due), Day book, All transactions (invoices, payments, quotations), **Payments received by mode** (Cash, UPI, Bank, Card, Cheque: amount, count, %; total = Collected), Dues with ageing (0–30, 31–60, 61–90, 90+ days), Quotations report (open, accepted, expired), Deleted invoices (from the audit log) |
| **Customers** | **Customer statement / ledger** (invoices, payments, running balance; share as a PDF on WhatsApp), All customers (billed, paid, due, last invoice), Sales by customer, Items by customer |
| **GST** | **GSTR-1** (R15), GSTR-3B sales part (3.1 outward supplies; 3.2 inter-state supplies to unregistered persons by state), HSN/SAC summary (B2B and B2C, by rate, with UQC and quantity), GST rate-wise report, Documents issued (Table 13, every series including P1/P2), State-wise sales (place of supply) |
| **Items** | Item-wise sales, **Best sellers** (top 10 by amount or by quantity), Items by customer |
| **Exports** | TallyPrime (existing), All data to Excel |

**Every report has:**
- date presets and custom dates, filters and search;
- summary tiles at the top;
- rows that open the invoice or customer;
- export as **PDF, Excel (.xlsx) and CSV**;
- **Send to accountant**: share the file, or email it to the accountant added in C5.

**Wide tables** (GSTR-1, HSN) scroll sideways with the first column fixed, and the totals row fixed
at the bottom.

### R15. GSTR-1, with a JSON file for the GST portal
*The owner's "major feature to market". Recording: `30-gstr1-other-app.mp4`; frames:
`30-gstr1-frames.jpg`.*
- **Screen:**
  - period: a month, or a quarter for QRMP filers;
  - tabs: **Sale** | **Credit notes** (empty until credit notes exist);
  - option: "Treat non-GST items as exempt".
- **Table:** GSTIN, customer, invoice no., date, invoice value, rate, taxable value, IGST, CGST,
  SGST, cess and place of supply, with totals.
- **Downloads:** Excel, PDF, and **JSON in the GST portal's offline-tool format**, ready for: GST
  portal → Returns → GSTR-1 → **Prepare Offline** → Upload.
  - Sections: `b2b`, `b2cl`, `b2cs`, `nil` (exempt and non-GST), `hsn` (Table 12, **B2B and B2C
    tabs**, as required from 2025), `doc_issue` (Table 13).
  - Follow **the current GSTN schema and thresholds from the latest GST Offline Tool**, not
    memory.
  - If the portal needs the HSN summary uploaded separately, make it a second file.
- **IFF JSON** for QRMP filers (months 1 and 2 of a quarter).
- **Checks before download,** listed with **Fix** links:
  - missing or invalid customer GSTIN;
  - missing HSN/SAC;
  - HSN with too few digits for the business's turnover (4 or 6 digits; add a turnover setting in
    Business details);
  - a wrong place of supply;
  - invoices in the wrong period.
- **Test before advertising:**
  1. Every JSON imports into the latest GST Offline Tool without errors.
  2. The owner's accountant uploads one real month on the portal.

  Only then may the website and app say "upload straight to the GST portal". Until that test
  passes, label the JSON "beta".

---

## Part D: live demo, website, help

These are C17–C22 from the 19 Dec notes, not built yet.

### R16. Live demo with no sign-up (C17)
- **"Try the demo" buttons:**
  - on the website: hero (next to Start free), the "See it in action" section and the final call to
    action;
  - in the app: on the welcome tour's last screen and under the login form.
- **Opens** `/app/?demo=1`, straight in, with no login and no sign-up.
- **Sample business: Malnad Kitchen,** with:
  - made-up customers (Hotel Sahyadri, Sri Lakshmi Stores, Ravi Kumar, Green Leaf Caterers, Nandi
    Electricals);
  - about 12 invoices across the last 30 days in every state (Unpaid, Part paid, Paid, Overdue,
    Draft);
  - 3 quotations, payments, and 6–8 items with HSN/SAC;
  - a masked bank account (`XXXXXXXX6049`).
- **Everything works,** including the new Home (R10), Reports (R14) and the colour themes.
- **Nothing is saved:**
  - in-memory data only, with **no Supabase reads or writes**;
  - **Reset demo** starts fresh;
  - it never counts toward a plan.
- **Actions that reach outside** (share, invite, Tally and GSTR-1 export, Download my data, GSTIN
  and PIN lookups) say "This works after you sign up. **Start free**". The sample PDF can be
  downloaded.
- **A banner at all times:** "You're trying a demo with a sample business. Nothing is saved.
  **Start free** · Reset demo". Start free opens sign-up, with no demo data carried over.
- **Test:** no network calls to Supabase in demo mode.

### R17. Website badge row (C20)
Under the hero line, add three small badges with icons:
- **No setup fee**
- **Help on WhatsApp** (links to R18)
- **Your data saved safely online**

They wrap on phones.

### R18. "Ask on WhatsApp" (C21)
- **Number:** the support WhatsApp number is **not given yet**.
  - Add Admin → Platform settings → "Support WhatsApp number", and one constant on the website.
  - **Hide every WhatsApp button until it's filled in.** Never show a broken link.
- **Links:** `wa.me` with a pre-filled text for each place:
  - website hero badge, footer and Questions: "Hi, I have a question about Simplek.";
  - pricing: "Hi, I'd like to know more about Simplek's plans.";
  - a small round chat button at the bottom-right of the website on phones, in Simplek's own style
    (don't copy WhatsApp's logo);
  - in the app: More → Help → "Chat with us on WhatsApp".
- Show the number as text too.

### R19. Two more website questions (C22)
Under "Getting started", added to the FAQ JSON-LD too:
- **What happens when my plan ends?**
  "Your data stays safe. You can still open, download and share every invoice. If you've used your
  50 free invoices, you'll need to renew before making new ones. Renew any time, and everything
  carries on as before."
- **Can I upgrade later?**
  "Yes, any time. Start free, and upgrade when you reach 50 invoices or whenever you like. Your
  invoices, customers and settings stay exactly as they are."

### R20. Website: show the new features
After R10–R16 are live:
- update the website's "See it in action" pictures and the welcome-tour pictures (new Home, lists,
  Reports, dark mode), with the same screenshot script, Malnad Kitchen and made-up customers;
- add feature lines for **Payment reminders on WhatsApp**, **Reports for your accountant**, and
  **GSTR-1 JSON** (the last one only once R15's test has passed).

---

## Part E: simple inventory (stock)

### R21. Stock for products, with no purchase accounting
*The owner's design, 20 Dec 2026. Keep it simple.*

1. **Switched on per product.** Add / Edit item gets a switch, **"Track stock"**. It's off by
   default and never shown for services. When it's on:
   - **Opening stock:** quantity and "as of" date;
   - **Low stock alert at** (optional), for example 10.
   - **No cost price and no stock value** (the owner's decision).
2. **Sales reduce stock automatically.**
   - Saving an invoice reduces stock. Deleting or editing it puts the stock back.
   - Drafts and quotations don't touch stock.
3. **Selling below zero is allowed,** with no block.
   - On the New invoice item card, show a **small warning on the right**: "Stock after this: −2"
     (orange text, no dialog).
   - The item then shows its negative stock (for example −3 or −100) with an orange "Below zero"
     label until stock is added or counted.
4. **Add stock** (button on the item and on the Inventory tab):
   - quantity and date;
   - optional: **purchase date, supplier name, purchase bill number, purchase value**.
   - It's a record only: no purchases, no GST input credit, no supplier accounts, nothing in GSTR,
     reports of purchases or Tally.
5. **Remove stock** (not a sale), with a reason:
   - Damaged / expired;
   - Sample;
   - Promotion / free gift;
   - Own use;
   - Lost / stolen;
   - Other, with a note.
6. **Stock count** (month-end / year-end correction):
   - on the Inventory tab, enter the counted quantity for each item and a date;
   - Simplek shows "Expected 120, counted 114: 6 short" and records a **stock count
     adjustment** with a reason;
   - nothing is overwritten silently.
7. **Inventory tab** on the Items page (Items | Inventory):
   - each tracked product with quantity in stock, and an **Low** / **Out of stock** / **Below
     zero** label;
   - filters: All · Low · Out of stock · Below zero;
   - search.
8. **Stock history per item** (tap an item): date, what happened (Opening stock, "Sold ·
   INV/…" with a link to the invoice, Stock added · bill no., Sample given…, Stock count
   adjustment), quantity ±, and the running balance.
9. **How stock is stored:**
   - Stock is **worked out from the movements** (opening + added − sold − removed ±
     adjustments), never stored as one number that devices overwrite.
   - A `stock_movements` table holds:
     - business, item, date;
     - type: `opening` / `sale` / `sale_reversal` / `stock_in` / `stock_out` / `count_adjustment`;
     - quantity;
     - reason, note;
     - invoice id (for sales);
     - the optional purchase fields;
     - who, created_at, and device.
   - RLS as for invoices. Works **offline** on the phone through the same queue, and two phones
     billing offline never overwrite each other.
10. **Reports** (in R14's list, group "Stock"):
    - **Stock summary** (quantity per item);
    - **Stock movement** for any period: opening, added, sold, removed by reason, adjustments,
      closing;
    - **Low / out of stock**.

    All export as PDF, Excel and CSV.
11. **Home:** R10's "Needs attention" also lists items that are low, out of stock or below zero.
12. **Demo (R16):** Malnad Kitchen's sample products have stock, including one low item.
13. **Accountants** see Inventory view-only.
- **Not included:** cost price and stock value, purchase invoices and GST input credit, supplier
  accounts, batches and expiry, serial numbers, godowns, manufacturing.
- **Tests:**
  - opening 200, sell 30, add 100, sample 2, count 262 → balance 262 and every step shown;
  - deleting the sale puts 30 back;
  - offline sales on two phones both reduce stock once each;
  - the below-zero warning shows the right number.

---

## Not now (owner's decision)

- **Installable web app** ("Add to Home screen"): wait for the iPhone app. The owner already has an
  Apple Developer account, and his developer is building the iPhone app.
- **A 3-year price:** the owner will decide with his team.
- **Thermal receipt printing and a Quick bill mode:** on hold.
- **Changing the login email:** "not now" (19 Dec).

## Done checklist

- [ ] Parts A–E done in order, each change committed separately, each Part pushed once the tests
      pass.
- [ ] Every change checked on a phone and in the web app, in light and dark mode.
- [ ] `CHANGE-STATUS.md` has a row for R1–R21.
- [ ] `NOTES.md` has:
      - the support WhatsApp number question;
      - the GSTR-1 JSON test steps for the accountant.
- [ ] The final summary to the owner.
