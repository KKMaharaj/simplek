# Simplek round 2: what's done and what to check (22 Dec 2026)

This covers your round 2 list (`docs/CHANGE_REQUEST_2026-12-20_ROUND2.md`,
R1 to R21). Every change is in the phone app and the web app.

## Where things stand

| What | State |
|---|---|
| Web app | **https://simplek.in/app/**, version **1.13.0** (build 20261227) |
| Website | **https://simplek.in**, with the new badges, demo buttons, questions and pictures |
| Live demo | **https://simplek.in/app/?demo=1**: no sign-up, a sample business, nothing saved |
| Android app | **`build/app/outputs/flutter-apk/simplek-1.13.0.apk`** on your PC (71.6 MB, built 22 Dec). Copy it to your phone and install it over the old one. Not on Google Play yet |
| Checks before the last push | `flutter analyze` clean; 455 app tests pass (24 skipped); all 34 server tests pass on the live database; 232 screen pictures checked at 360, 390, 1024 and 1440 px, light and dark, with no layout problems |

| Version | What it brought |
|---|---|
| 1.9.4 | Part A: bugs R1 to R7 |
| 1.10.0 | Part B: screens R8 to R13 (new Home, lists, statuses, Invoices filters) |
| 1.11.0 | Part C: Reports list and GSTR-1 (R14, R15) |
| 1.12.0 | Part D: live demo, website badges, WhatsApp help, questions, pictures (R16 to R20) |
| 1.13.0 | Part E: simple stock (R21) |

**All 21 changes are done.** Three things wait for you (see "Your to-dos"):
the WhatsApp number, your accountant's GSTR-1 test, and your answers on a few
stock choices.

## Please try these yourself (a few minutes each)

If a page looks old, press **Ctrl + Shift + R** (or close and reopen the
browser tab). Browsers can keep the old app for up to 4 hours after a release.

### 1. The live demo (R16)
1. Open **https://simplek.in** and click **Try the demo**.
2. You should land in **Malnad Kitchen** with an orange strip at the top:
   "You're trying a demo with a sample business. Nothing is saved."
3. Click **+ New invoice**, choose a customer, add **Malnad honey**, click **Save**.
4. Check that Home's **To collect** goes up.
5. Open the invoice and click **Share**: it should say "This works after you sign up."
6. Click **Reset demo** in the strip: everything goes back to the start.

### 2. Simple stock (R21)
1. Log in to your own business. Go to **Items** and open a product (not a service).
2. Turn on **Track stock**. Enter **Opening stock** (for example 50), leave
   **as of** as today, and set **Low stock alert at** to 10. Click **Update**.
3. Go back to **Items** and tap **Inventory** at the top. Your product shows **50**.
4. Make a new invoice selling **3** of it. Go back to **Inventory**: it shows **47**.
5. Tap the product: the history shows "Opening stock +50" and "Sold · INV/… −3".
6. Tap **Add stock**, enter 20, open **Purchase details (optional)** and fill
   in the supplier if you like. Save. Stock is **67**.
7. Tap **Remove stock**, enter 2, choose **Sample**. Save. Stock is **65**.
8. On **Inventory**, tap **Stock count**, enter **60** for the product and
   click **Save count**. The history shows "Expected 65, counted 60: 5 short".
9. Delete the invoice from step 4. Stock goes back up by 3.
10. Start a new invoice for **100** of the product: under the item you'll see
    "Stock after this: −…" in orange. You can still save it.
11. **Reports → Stock** has Stock summary, Stock movement and Low / out of stock.
12. On a phone with the internet off, sell one: the stock goes down at once,
    and the sale uploads when you're back online.

### 3. Reports and GSTR-1 (R14, R15)
1. Click **Reports**. You'll see a Summary card, a search box and 23 reports
   in groups: Sales, Customers, GST, Items, Stock, Exports.
2. Open **Sale report**, change the dates, then the **Export** button (top right) → **Excel (.xlsx)**.
3. Open **GSTR-1**, pick last month. If there are things to check, the red
   button lists them, each with a **Fix** link.
4. **Download** (⤓) → **JSON for the GST portal (beta)**. Give it to your
   accountant to try in the GST offline tool first (see to-dos).

### 4. Screens from Parts A and B (please check on your phone)
1. **Home** (R10): navy **To collect** card with Overdue / Not due yet, Create
   new buttons, This month tiles, sales bars, **Needs attention** (now also
   items low on stock), Money in, top customers, recent invoices.
2. **Invoices** (R13): search, chips All · Unpaid · Overdue · Part paid · Paid
   · Draft with counts, a date chip and a Customer filter. Scroll a long list:
   no invoice should appear twice (R1).
3. **Customers → a customer → History** (R3): tap an invoice: it opens with
   Share, Download, Record payment, Edit and Delete.
4. **Add customer** (R5): type a 6-digit PIN such as 577201: State, District
   and City/Town fill in by themselves.
5. **More** (R8): your logo, business name and a pencil to edit.
6. **Settings → Invoice colours** (R9): 3 per row on the phone, names never cut.
7. Turn on dark mode and look at the address notice and Customer History (R4).

### 5. The website (R17 to R20)
1. Open **https://simplek.in** on your phone.
2. Under the main heading: **No setup fee** and **Your data saved safely
   online** (the third badge, **Help on WhatsApp**, appears once you give us
   the number).
3. **Questions** has "What happens when my plan ends?" and "Can I upgrade later?".
4. **See it in action** shows pictures of the current app.

## Your to-dos

1. **Support WhatsApp number (R18).** Send it to us. Then two places turn
   every WhatsApp link on: Admin → Platform settings → Support contact →
   WhatsApp number → Save (the app), and one line in the website (we do it).
2. **GSTR-1 JSON (R15)** is marked "beta". Ask your accountant to upload one
   month's JSON to the GST portal's offline tool before you rely on it. Steps
   are in `NOTES.md` under R15. When it works, we remove "beta" and add the
   line to the website.
3. **Stock choices (R21), please confirm or change:**
   - A wrong Add stock or Remove stock isn't deleted. You put it right with
     the opposite entry, so the history never loses anything. Do you want an
     **Undo** for a recent entry instead?
   - The orange "Stock after this" warning shows only when the invoice takes
     an item **below zero**, not when it only gets low.
   - Stock counts adjust only the items you type a number for.
4. **Accountant invites (from 1.9.3):** deploy the invite function again.
   Open PowerShell in the project folder, run the line below and answer **Yes**:
   `C:\Users\HP\bin\supabase.exe functions deploy accountant-invite --use-api`
5. **Invite emails** haven't been reaching you. Please check your spam folder
   and Supabase → Authentication → Emails (sender and templates), then send
   one test invite.
6. **www.simplek.in → simplek.in:** needs one Cloudflare redirect rule. Tell
   us yes, and we'll give you the clicks.
7. **Browser cache (follow-up):** after each release, browsers can keep the
   old app for up to 4 hours. One Cloudflare setting fixes it; tell us if you
   want it.

## Where the details are

- `CHANGE-STATUS.md`, section "Change request of 20 Dec 2026, round 2":
  every change, its status and where to check it.
- `NOTES.md`, the "Round 2" entries: decisions, open questions and steps.
