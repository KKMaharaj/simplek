# Simplek — Change Request, 29 Nov 2026: switch to GST later, and a phone app that works fully offline

**For:** Claude Code, working in `D:\projects\simple_billing`.
**From:** the owner, 29 Nov 2026.
**Order:** after the website parts 1–3 in the `CLAUDE.md` queue. Part G is small. Part O is large,
so split it into steps and push each step separately.

---

## Part G: "My business is now registered under GST"

### What the owner wants

A business that started **without** GST can switch to **GST-registered** later. From then on,
every new invoice is a **TAX INVOICE**. Before switching, the owner must:
- read a clear note that from now on he is liable to pay GST on these invoices;
- enter his GST details and **verify the GSTIN** before he can carry on.

### G1. Where and how

- **Settings → Tax and numbering**, for a business that isn't registered: a card **"Registered
  under GST now?"** with the button **"Switch to GST invoices"**. Owner only, not accountants. It
  needs internet, because the GSTIN check is online.
- **Step 1, the note** (must be ticked to continue):

  > **From now on, your invoices will be tax invoices**
  >
  > - Every new invoice will be titled **TAX INVOICE**, with your GSTIN, and GST added to each item.
  > - **You're responsible for collecting this GST and paying it to the government**, and for
  >   filing your GST returns.
  > - Invoices you've already made stay as they are: plain invoices without GST.
  > - If your GST registration started before today, ask your accountant about invoices made since
  >   then.
  >
  > ☐ I understand. My business is registered under GST.

- **Step 2, GST details:**
  - GSTIN, with the format and checksum checked as you type;
  - **Verify**, using the same online GSTIN lookup as onboarding. It shows the legal name, status
    and state. It must say "Active" to continue;
  - registration type (Regular, Composition, …);
  - **date of registration**, from the lookup where available, otherwise entered;
  - business state, from the GSTIN, read-only.
- **Step 3, check your items:** a list of the business's products and services with **no HSN/SAC
  or GST rate**. "Add them now" or "Later". Later is allowed, but each new invoice still asks for
  them, as for GST businesses today.
- **Confirm:** "Switch to GST invoices". The settings are saved, a log entry is written, and the
  screen says "Done. Your next invoice will be a tax invoice."

### G2. Old invoices must not change

Today the title (INVOICE or TAX INVOICE) follows the **business's current** GST setting. After a
switch, that would turn old plain invoices into tax invoices with a GSTIN they never had, which
is wrong.
- Save on **every invoice** whether it was made as a tax invoice: `is_tax_invoice boolean not
  null`. Do the same for quotations.
- **Fill it for existing invoices** from the business's current setting, in a migration, with a
  backup first.
- The PDF, invoice view, reports, **GSTR-1** and the **Tally export** use the invoice's own flag,
  not the business's. Invoices from before the switch never appear in GSTR-1 and are exported to
  Tally without tax.
- **Editing an old plain invoice** after the switch keeps it a plain invoice, and says so.
- **Invoice numbers** carry on in the same series. The owner can change the prefix in Settings if
  his accountant wants a new series.

### G3. Switching back

Not offered in the app for now. GST cancellation is rare and needs care. Show "Need to turn GST off?
Email support.simplek@gmail.com". The super admin panel can switch a business back, with the same
rules: invoice flags never change, and the action is logged.

### G4. Tests

- A non-GST business with 3 invoices switches. Invoice 4 is a TAX INVOICE. Invoices 1–3 still print
  as INVOICE, and GSTR-1 lists only invoice 4.
- The switch can't finish without the tick, a valid GSTIN and an "Active" lookup.
- Tally export over the switch date: old invoices without tax lines, new ones with.

### G5. Website

Use this text for the "Not registered under GST" card in part 3:
"Registered for GST later? Switch in Settings. After you confirm and verify your GSTIN, new invoices
become tax invoices. Old invoices stay as they were."

---

## Part O: the phone app works fully offline

### What the owner wants

- **Android app:** works **completely without internet**. He can make invoices, quotations,
  customers, items and payments, see his lists, make the PDF and share it. When internet comes
  back, **everything uploads by itself**.
- Being offline is the user's own responsibility. If WhatsApp can't send until he's online, that's
  fine.
- **Web app:** internet is required. No offline work needed there.

### What happens today

- Lists are cached in SharedPreferences.
- Customers, items, payments and invoices made offline go into a queue.
- **But an offline invoice gets its number only when it uploads**
  (`OfflineStore.flushInvoiceDrafts` → `save_invoice`). So it can't be shared as a real invoice
  until then.
- Totals and reports come from the server (CR-25B B2), so they don't work offline.

### O1. A real database on the phone

- Move the Android app's offline copy from SharedPreferences to a local database: **drift**
  (SQLite), or sqflite if you prefer. Use one database per signed-in account, in the app's private
  storage.
- It keeps a **full copy of the business**, not just the pages that were opened:
  - profile, logo, signature and QR files;
  - customers, items, every invoice with its items, quotations, payments;
  - terms, settings and the plan.

  A small business fits easily in a few MB.
- First login, sign-up and onboarding need internet. After that, a full download runs, with a
  progress bar: "Getting your data ready for offline use…".
- The fingerprint lock (L1) protects the data on the phone. Log-out (L4) still warns about
  anything not uploaded and keeps it.

### O2. Invoice numbers that work offline: each device has its own series

The real number must be on the PDF the moment it's shared, and **two devices must never use the
same number.** **The owner decided on 29 Nov 2026 that each device gets its own series.** GST
allows a business to use more than one invoice series.

- **Phone app:** the first time an account signs in on a phone (online), the server gives that
  install a short **device code**: `P1`, then `P2`, `P3`, … per business. Invoices made on that
  phone are numbered in its own series, entirely on the phone, online or offline:
  - invoices: `INV/2026-27/P1-01`, `INV/2026-27/P1-02`, …
  - quotations: `QTN/2026-27/P1-01`, …

  Keep the owner's 2-digit rule (19 Nov): at least 2 digits, growing to 3 or more when needed.
- **Web app:** always online, so it keeps the **main series** from the server as today:
  `INV/2026-27/24`, `INV/2026-27/25`, …
- Each series starts again at 01 on **1 April**, as numbering does today. The business's prefix
  (INV, QTN or its own) applies to every series.
- **No gaps:** a number is used only when an invoice is saved, so each series runs 01, 02, 03 with
  nothing skipped. The only way to lose a number is if a phone is wiped before it uploads, and the
  app warns about that at log-out (L4).
- **Reinstall or new phone:** a new install gets the next code (`P2`). The old series simply ends at
  its last uploaded number. Admin → Businesses and Settings show every series with its device name
  and last number ("P1, Redmi Note 12, last INV/2026-27/P1-37, last seen 28 Nov").
- **Existing businesses:** after the update, a phone's first new invoice starts its own series.
  Show once: "This phone now has its own invoice series, P1. Invoices made here are numbered
  INV/2026-27/P1-01, P1-02 and so on. Invoices on the web continue as before."
- **The server checks** on upload that the number belongs to that device's code and isn't already
  used. A duplicate would be a bug: refuse it and log it, never renumber silently.
- **Manual number** (the existing optional field) still works on both. It's checked for duplicates
  when online, and on upload when made offline.
- **GSTR-1 "documents issued":** list each series separately, from first to last number, with its
  count (and any cancelled or deleted ones), so the accountant can file it as is.
- **Tally export:** the full number including `P1-` is the voucher number. Nothing else changes.
- Record the decision in `NOTES.md` under Decisions.

### O3. What works offline on the phone

| Works offline | Needs internet (says so plainly) |
|---|---|
| New, edit and delete invoices and quotations; convert a quotation | Sign-up, first login, Forgot password |
| Invoice PDF, print to a connected printer, **Share** (WhatsApp, email and others send when back online) | GSTIN verify lookup (the checksum still works offline) and PIN code lookup |
| Customers and items: add, edit, archive | Switch to GST (Part G) |
| Record payments | Tally export, GSTR-1 export, Download my data |
| All lists, search and filters | Accountant access: invite and remove |
| **Home totals and Reports, worked out on the phone** from its own copy, with "Offline · as of 29 Nov, 10:15 pm" | Plan upgrade and payment |
| Settings that don't need a lookup | Super admin |

- **Totals offline:** use the same rules as the server (B2: no deleted, draft or cancelled
  invoices; B3 paise maths in `lib/money.dart`). Add a test that local totals equal server totals
  for the same data.
- **Share while offline:** the PDF is made on the phone as today and Android's share sheet opens.
  Show once: "You're offline. WhatsApp and email will send it when you're back online."

### O4. Uploading by itself

- **Automatic:** when the phone comes back online (`connectivity_plus` plus a real check that
  Supabase answers), when the app opens, and every 15 minutes in the background
  (`workmanager`).
- **Order:** customers and items, then invoices (with their reserved numbers), then payments,
  then edits and deletes.
- **The server must accept offline invoices** even when they arrive late:
  - `save_invoice` accepts a number from the device's own series (O2);
  - it still works out the amounts again (B3);
  - it **never refuses** an invoice because of the plan limit. The invoice was already shared, so
    the limit applies to the next new invoice.
- **Edited on two devices** (rare): if the server's copy changed after this phone last saw it, keep
  the server's copy and show "This invoice was changed on another device. Keep theirs / Use mine".
  Both are saved in the audit log.
- **Plan limit offline:** the phone counts its own invoices. At 50 it shows the limit message, as
  online. It only blocks when "Enforce plan limits" is on and the last count from the server says
  so.

### O5. Showing the state

- **A small banner while offline:** "Offline · 3 invoices, 1 payment waiting to upload". Tap it for
  More → Sync and backup.
- On each invoice not yet uploaded, a small cloud icon with the word "Waiting". Never colour alone.
- **After upload:** a quiet "All changes uploaded" for 2 seconds.
- **If the server refuses something** (rare, for example a customer GSTIN that's no longer valid):
  - it stays on the phone;
  - Sync and backup lists it with the reason and an **Edit and retry** button;
  - nothing is ever thrown away silently.

### O6. Website and help text

- In part 3's FAQ, replace "Keeps working on a weak connection" with:
  - **Does Simplek work without internet?** "Yes, the Android app works fully offline. Make
    invoices, share them and record payments anywhere. Everything uploads by itself when you're
    back online. The web app needs internet."
- The feature line in group 9: "**Works offline on Android.** Bill anywhere. It uploads by itself
  when you're back online."
- Mark the GSTIN line in part 3 as checked: the app validates the GSTIN format and checksum, and
  verifies it online.

### O7. Tests

- Airplane mode, fresh day:
  - make 3 invoices, a customer and a payment; share an invoice PDF;
  - turn airplane mode off → all upload in order within a minute, with the same numbers.
- Two devices: the phone offline makes `P1-01` to `P1-03` while the web app makes `/24` and `/25`.
  After sync all five are there, with no duplicates and no renumbering.
- Two phones on one account get P1 and P2, each running from 01.
- A new financial year starts every series at 01.
- GSTR-1 "documents issued" lists each series with from, to and count.
- Local Home totals equal the server's for the same data.
- Edit conflict → the "Keep theirs / Use mine" choice; both saved in the audit log.
- Log-out with waiting items → warning, items kept.

## Done checklist

- [ ] Part G done, with tests and a backup before the migration.
- [ ] Part O done in steps (O1 database, O2 numbers, O3 offline screens, O4 sync, O5 states), each
      pushed separately once its tests pass.
- [ ] Hand test on a real Android phone in airplane mode, written in `CHANGE-STATUS.md`.
- [ ] `NOTES.md`: "each device has its own series" recorded under Decisions (owner, 29 Nov 2026).
- [ ] Website lines (G5, O6) updated in the part 3 work.
