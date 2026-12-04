# Invora 3.4.1 — bulk receiving, item editing and GST clarity

Client release **3.4.1+11**, 29 November 2026; Firebase backend changes are version 3.4. Existing accounts, stock, posted documents, archives and backups are retained. The final branding uses an original phone with a barcode magnifier, derived from the requested direction, across Flutter, web, Android adaptive/themed icons and the older Android launcher fallback.

## Receive ten phones without ten separate product forms

In **Stock → Add item**, choose or enter one model, brand, purchase cost and default selling price. Set **Devices to receive** to 10, then choose **Scan / collect devices in bulk**. The batch page shows captured/remaining counts and one record for each physical box.

- Scan next box: groups the visible identity codes as one device. On supported Android camera captures, it automatically attempts local OCR of the detected frame to obtain printed model, RAM, ROM, colour and serial details. Review the device before adding it; move to the next box only after confirmation. Two IMEIs on one phone do not become two phones.
- Read box photos: select multiple label photos, process them locally in sequence and review each result. The original photo remains available in the review page for rotation and rereading.
- Paste IMEIs: paste one identity per line, including input from a keyboard-style scanner. Shared specifications are explicitly marked for review.
- Use the completed batch to return to one receiving form. Existing per-device price overrides are preserved when reopening a batch. Individual device rows are expandable, with identity/specification summaries.

Each batch supports **1–40 identified devices**, within the existing atomic transaction limit. Larger deliveries can be received in multiple batches. Counted accessories continue to use a quantity, rather than an identity for every piece.

Duplicate identities, including a second IMEI accidentally scanned as a different phone, are rejected locally and rechecked atomically on the server. Known conflicting manufacturer identities cannot be received twice. Mixed explicit brands/models are blocked within a batch. If a new model's brand was unspecified, a reviewed non-generic brand can fill it. Receiving uses one catalog model with distinct device identities/specifications. Per-device label source, manufacturer SKU, part number and manufacture information are retained where read.

**An IMEI-only barcode cannot reveal colour, RAM or storage.** Those values come from explicit structured QR content, full printed-label OCR or reviewed shared defaults. The reader does not query an invented global IMEI specification database. A barcode that encodes only an identifier still needs those specifications reviewed. OCR is an assistive input, not a guarantee that every printed character was recognised. No photo is uploaded for recognition.

## Current item details and editing

Device details load the requested physical device and its current model together. Counted-stock details fetch current catalog/quantity data instead of relying only on the list's old snapshot. Both offer **Edit model / brand / type** to authorised users. Model editing covers name, category, brand, item type, model code, HSN, GST rate, selling-price default, MRP, SKU, default RAM/ROM/colour, warranty and notes. Available-device corrections cover physical specifications, condition, notes and its own selling price.

Current stock browsing, label printing, future invoice descriptions and the Sheets stock projection resolve current catalog metadata consistently. Existing posted invoice snapshots retain the values captured at issue. Model edits are audited, and stale revisions are rejected. Product models remain shared between branches; an approval's branch context is not accidentally saved as a catalog filter.

Tracking cannot be switched between counted and individually tracked stock after stock exists. Existing IMEI/serial identities and posted acquisition costs are not silently rewritten by the metadata editor. A model's selling-price default and an existing physical device's selling price are separate fields.

Staff requests that change model selling price/HSN/GST or a device selling price go to Owner review. They do not change the active price before approval, avoiding a route around the normal discount approval limit. Existing optional owner review for other device corrections remains available. Repair/shift/review dialogs and the new bulk paste dialog now own their controllers for the complete dialog lifetime, fixing a closing-dialog error caught by UI testing.

## Flat purchasing and GST sales

Purchase entry distinguishes **GST included in cost**, **GST added to cost**, and **Flat cost · no supplier GST shown**. A flat purchase records its full cost without inventing supplier GST. The product's sales GST rate is retained.

Checkout now lets the operator explicitly choose **GST included in entered price** or **Add GST to entered price** for each sale line. The server calculates and reviews item-wise taxable value, GST and invoice total. Place of supply controls the local CGST/SGST split or interstate IGST. Discounts, finance, exchange and actual receipts continue through the existing server posting flow.

Example tested: stock acquired at a flat ₹10,000 can later be sold by a configured regular GST shop at ₹11,800 inclusive of 18% GST: taxable value ₹10,000, CGST ₹900 and SGST ₹900. Entering ₹10,000 before GST for an interstate sale produces ₹1,800 IGST and a ₹11,800 total. A flat purchase does not turn that sale into an exempt sale.

The actual pilot shop was checked read-only: it is currently **not marked GST registered and has no GSTIN saved**. This was not changed or guessed. Checkout makes that configuration visible. A genuinely GST-registered owner must enter the valid GSTIN/state and enable the corresponding registration setting in **Workspace → Shop settings**. Composition dealers remain on bill-of-supply treatment rather than collecting GST separately. See the [CBIC invoice rules](https://cbic-gst.gov.in/gst-invoice-rules.html) and verify business tax configuration with the shop's accountant.

## Validation and delivery

Flutter analysis and responsive checks cover the batch page, current device/quantity details, model editor, purchase modes and checkout. Tests exercise ten pasted devices, two IMEIs per physical box, duplicate/mixed-brand prevention, structured QR overrides and dialog disposal. Backend regressions cover ten-device atomic receiving/replay, metadata edits versus immutable invoices, staff price-review safeguards, and flat purchase followed by local/interstate GST sales.

Live API checks use a disposable isolated deployment shop and verify device details, model editing and flat-purchase/sales GST alongside the previous billing/ledger/repair checks. No real-owner records are reset and no real money is transferred. Final results: Flutter analysis has no issues; **85 Flutter tests, 23 backend unit tests, 68 Firebase integration tests and 24 live API smoke checks passed**. The signed APK passed v2 signature verification, updated the existing Android emulator without clearing data and launched as version 3.4.1/code 11 without observed AndroidRuntime errors. The deployed web code and icon were compared with the final build and matched. Full results are recorded in the release validation artifact.

Install the signed **Invora-Android-3.4.1.apk** over the existing app. The package/signing identity is unchanged. Refresh the web app after deployment. Existing cloud backup schedules and access isolation remain in place; the Sheets reporting schema is 3.4 so current stock metadata is refreshed after catalog edits. No new primary database, paid service or production permission grant was added.

Remaining acceptance: real-phone camera focus, automatic frame OCR, multiple-photo picking and label-printer tests with the shop's actual boxes. Physical scans were not claimed as tested merely because simulated batch and parsing tests pass. Browser control became unavailable during the manual check; the ten-device setup was observed in Chrome and the full paste/review flow was exercised in Flutter widget tests. iOS is not built. Manufacturer QR formats that do not include explicit recognised fields need full-label/photo or manual review.
