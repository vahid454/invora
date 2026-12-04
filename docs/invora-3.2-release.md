# Invora 3.2 — counter dashboard, quotations and business pulse

Version: **3.2.0+8**. Current code is `invora-app` (Flutter Android/web) and `invora-cloud` (Firebase). The shop name and Invora branding are retained.

## Everyday workflow

The counter dashboard has a scan-first sales card, compact money/stock metrics, collection shortcuts and visual payment-method cards. Money picture separates current customer dues, supplier payables and stock investment; expandable credits and margin retain their labels. LenDen **Receive is green**, **Give is red**, with direction icons and text. The same design and workflows run on Android and web.

**Workspace → Reports & insights** opens Business pulse. Choose Today, 7 days, This month or a custom period, then Business, Payments, Finance, Stock or GST. Reports include phone and total item quantities sold, invoice counts, net sales after returns, actual receipts at checkout for financed invoices, provider assignments, payment methods, stock availability/age and top products. All figures are branch scoped. Current stock and outstanding accounts are explicitly distinct from period sales and receipts. Finance assignments include credits in the selected period, including returns of older invoices; an assignment does not mean a provider has paid. Provider settlement continues to be tracked offline.

## Items and classification

The shared category-driven Add item form remains the entry point for inventory, purchases and missing items while billing. Mobile devices ask **RAM first, then ROM/storage**, with colour and identity per physical device. Counted items use whole quantities; repeating an accessory selection merges the cart line. The server checks combined quantities and duplicate device selections during review, and rechecks stock atomically when posting.

Item type and name suggest HSN for recognised products. A smartphone defaults to 85171300; feature phones, TWS/wired audio and common accessories have distinct suggestions. For specification-dependent products the suggestion is a broader heading; unknown items remain manual. A brand alone does not establish an HSN. A manually entered HSN is preserved, and existing models are not silently reclassified. GST remains an explicit shop-controlled tax choice, not an inferred tax-rate change.

The classification reference is the [DPIIT HSN mapping guide](https://www.dpiit.gov.in/static/uploads/2025/10/bd3c8880efbc57154bbde5915e04644f.pdf). Check the applicable code/material/specification against the supplier bill and accountant before billing.

## Exchange and finance correction

The old-phone form allowed a blank brand but posting required it, causing the generic “A required text value is missing or too long” failure. An optional blank brand now safely becomes Generic. Required model, valuation, IMEI format and Aadhaar-last-four format are checked before totals are reviewed. Full Aadhaar is not stored.

The **agreed cash down payment** is separate from old-phone exchange credit. Example: ₹25,500 bill, ₹5,000 exchange, ₹2,400 agreed cash down payment, ₹300 discount and ₹1,100 actually received means ₹18,100 assigned to the provider and only **₹1,000 customer LenDen**. Stock, receipt, exchange acquisition and customer ledger post in one transaction. A replay uses the same command receipt. No historical posted document is rewritten.

If an earlier attempt left a draft, refresh the app and open **Pending actions** to review its current totals before posting. Do not create a second invoice just to bypass a failed draft.

## Quotations and invoice documents

Open **Workspace → Quotations → New quotation**. Select a customer and items, review GST and save. The saved quotation can be printed/shared as A4 PDF. It records no actual payment, customer debt or stock reservation. A quotation cannot receive payments. Conversion opens the same sale form for a fresh review, with actual receipts entered at that time. Conversion is checked on the server and a quotation can only become one posted sale. Old estimates remain preserved rather than overwritten.

Invoices retain immutable seller/customer snapshots, GST tables, service-centre warranty, larger names, identity and notes. This release adds a clearer goods summary, total item quantities and matching print styling. Quotation PDFs prominently say they are not tax invoices and include availability/financial-effect terms.

## Data protection

Firestore remains the authoritative shop-scoped database. No new writable primary database or permissions are added. Quotations join the encrypted backup snapshot and the Google Sheets reporting mirror; Sheets is never used to silently overwrite shop balances. The existing GCS/Backblaze recovery configuration and 9 PM India-time schedule remain in place. No live records, logins, archives or backups are deleted by this release.

See [Firebase operations](firebase-saas.md) for recovery limits and physical-disk backup setup. A physical copy exists only on machines where the scheduled cloud-backup pull has been configured; installing an APK does not turn an Android phone into a backup server.

## Validation and limits

Flutter analysis: no issues. **70 Flutter tests, 21 backend unit tests and 51 Firebase integration tests pass.** The new tests cover quotations without financial side effects, single conversion and replay, cross-shop isolation, exchange/finance/discount allocation, insufficient aggregate quantities, current-stock reporting and previous-period finance returns and inventory CSV exports covering quantity and identified items. Responsive tests include 360, 480 and 800 pixel widths with enlarged text; dashboard, reports, inventory, checkout and quotations are included.

Sixteen live API checks passed in a disposable isolated deployment shop, including actual exchange/finance posting with an optional old-phone brand, quotation PDF generation and business metrics. No real money was transferred, and that test shop/login was removed.

The built web app was checked in the browser at desktop and 390 pixel phone width, including Business/Finance/Payments views and Workspace quotation entry. The signed Android APK uses the existing package/signing identity for an in-place update. Fictional A4 invoice and quotation samples are rendered and checked visually.

Repair-job management is not added in this release. Provider settlement is not automatically reconciled. Physical scanner/printer and real-phone shop acceptance are still needed; this is not a claim of zero defects or an independent security audit.
