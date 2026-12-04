# Invora 3.3 — counter workspace, label reader and repairs

Released 29 November 2026. Android **3.3.0+9** and the matching Flutter web app use the existing Firebase project and shop memberships. No existing shop records, users, archives or backups were reset. The Android package and signing identity remain the same, allowing an in-place update.

## Everyday counter work

Overview now separates **Counter** and **Owner** views. Counter prioritises Scan & bill, New sale, Quotation, Receive stock and Repair intake. Actual receipts and available devices open the relevant records. Attention cards cover overdue promises, low counted stock, devices held over 60 days and repairs ready for delivery, subject to module/branch permissions. Flagged contacts are excluded from collection cards. Period sales/receipts remain separate from current balances.

Stock opens grouped by product model, with available/sold quantities and expandable individual devices. View all opens the paginated, filtered device list. Identified phones retain per-device IMEI, serial, colour, RAM then ROM and prices; quantity accessories retain simple whole-number counts. Barcode scanning prefers shop codes and IMEIs over support website QR codes. Manufacturer serials containing a slash resolve through the shop identity index, never as database paths.

## Full box-label reader

Choose **Add item → Scan full box label · fill details**, **Read this device label**, or the Full box label option when scanning for a sale. Take/select one complete label photo, rotate it if necessary, review/correct the extracted fields, then use the reviewed details. Printed text can also be pasted as a fallback.

The reader extracts explicit brand, model/model code, RAM, ROM/storage, colour, IMEI 1, IMEI 2, serial, SKU, part number, manufacture date and visible product barcode where supported by the text format. Leading-zero serials are retained. IMEI checksum warnings prompt review; digits are never silently corrected. Not every extracted auxiliary field is a stock field: part/manufacture information remains available in label review; model code/SKU/source are stored where applicable.

A single barcode usually contains an identifier, not the complete printed specifications. Known identities retrieve saved shop stock. For an unknown identity, reviewed label facts prefill the guided Add item form. Existing selected catalog data is preserved, and costs, selling prices and tax still require explicit review. Invisible/missing brand or model is not inferred from a support URL or IMEI. A partial photo of Sandy Purple / 6 GB / 128 GB does not prove a marketing model or brand. Virtual RAM is not automatically added to physical RAM.

Android uses bundled Latin ML Kit recognition. Web lazily loads pinned Tesseract 7 and its English model from the same hosting origin. Recognition runs locally; label photos are not uploaded for OCR. The first web recognition needs the local-origin assets downloaded. Repair condition-photo uploads below are a separate, explicit action.

## Repairs, staff and owner review

**Workspace → Repair desk** supports device intake, customer selection, issue/condition/accessories, optional identity and target date, estimate, recorded customer agreement, technician assignment, status history and delivery acknowledgement. Intake prints separately from a tax invoice. Staff record how an actual customer agreed; no automatic WhatsApp or other message is sent.

Only approved jobs can consume counted spare parts. Stock quantity/cost moves into work in progress. Unused parts can be explicitly returned once; damaged/used parts require an owner noncash loss entry before cancellation. Ready jobs generate a controlled service invoice, with normal GST, payments and any unpaid customer LenDen. Posting links the invoice and job atomically; consumed parts are not deducted again. Refunding the service does not manufacture a saleable replacement part. Repair SAC/GST and customer terms must be configured appropriately for the shop.

Up to three JPEG condition photos per repair, each at most 100 KB, are private shop-scoped Firestore records and join encrypted backups. Identical uploads are deduplicated per job. This pilot has a **32 MiB raw condition-photo allowance per shop** to bound the existing snapshot worker. At the limit, existing photos are preserved and further uploads stop with a clear support message. Expanding image storage needs a reviewed storage/backup design. Photos are not copied as base64 into Sheets. Do not capture customer unlock PINs/passwords.

**Staff shifts** record opening and closing cash, actual attributable cash receipts/refunds/expenses and the difference from a physical count. This is a staff cash summary, not a bank reconciliation or a fabricated ledger movement.

Owner staff settings add a discount percentage limit and optional owner review for stock metadata corrections. Requests are bound to the requesting staff member, branch and exact reviewed sale/stock revision. Changed or expired requests need review again; one discount approval cannot authorise a second sale. Staff see My review requests; owners approve/reject in Owner review. New permissions are explicit: repairs.view/create/manage and shifts.use. Grant them only to relevant staff.

## Business pulse, quotations and documents

Reports add model/category/brand/staff drill-downs, net item quantities and sales, permission-controlled margins, current repair work in progress, noncash part losses and collections received. Refunds retain attribution to the original sale/staff. Finance assignments remain distinct from actual provider settlement.

Quotations have validity dates, recorded acceptance, immutable revision links and conversion history. They create neither stock reservations nor customer debt. Superseded/expired quotations cannot be silently converted. Invoices still use immutable posted snapshots. Shop settings offer standard/compact layouts and optional payment-method information captured at issue. Repairs use service terms; ordinary goods retain service-centre warranty wording. A4 PDFs paginate when content requires more than one page.

LenDen follow-ups add Contacted, Unreachable and Disputed alongside notes/promises. Existing original-source dates, partial repayments, filters, page size and reviewed reminder safety remain in place.

## Data, recovery and deployment

Firestore remains the sole authoritative database. Google Sheets is a reporting mirror. Repair jobs/events/parts, photos, shifts, approvals and inventory losses join shop-scoped encrypted recovery snapshots. Repairs, shifts, approvals and losses have reporting tabs; photo bytes stay out of Sheets. A versioned mirror checkpoint refreshes new reporting tabs on the scheduled retry even if no financial record has changed. The pilot workbook refresh was verified at **29 November 2026, 10:01:49 IST**, with schema 3.3 and synced status. No new paid service or broader production IAM binding was introduced for this release.

The registered pilot owner `vahidmansuri022@gmail.com` was verified read-only against its actual Firebase UID/shop. Its workbook is connected, its mirror revision is current, and GCS/Backblaze statuses are synced. The latest verified backup/offsite timestamps are **28 November 2026, 21:00:11 / 21:00:15 IST**. These are observed past results, not a guarantee of future runs. The existing 21:00 Asia/Kolkata cloud schedule remains active. The configured Mac physical pull is machine-dependent; an Android install does not create a disk backup schedule. See [operating and recovery guide](firebase-saas.md).

Build from the root with `python3 scripts/build-invora-app.py all`. Set `INVORA_FLUTTER` when the global Flutter SDK differs. The script installs the locked local OCR tooling if absent, bundles its model/licenses, runs Flutter analysis/tests and builds the signed APK/web. Use Node 22, the matching Flutter SDK, private Android signing configuration and the Android SDK. Firebase emulator tests require Java 21 or newer; Android builds here used Java 17.

Deploy using the root Firebase configuration, even when running from invora-cloud:

```sh
cd invora-cloud
npm ci
npm run build
npm test
npm run test:emulator
npx firebase deploy --project smartplaza-12656 --config ../firebase.json --only functions:invora,hosting --non-interactive
```

Do not deploy the retained legacy applications or change Firestore rules merely for a UI release.

## Verified results and remaining acceptance

- Flutter analysis: no issues; **76 tests passed**, including label parsing and all new screens at 360/480/800 pixels with 1.3× text.
- Backend: **22 unit tests and 64 Firebase emulator integration tests passed**. Regressions include repair stock/WIP/refunds, isolation/cost visibility, discount approval reuse/staleness, serial scanning, staff corrections, shifts and quotation revisions.
- An encrypted snapshot including repair photos and shifts was restored into a new isolated emulator tenant; all collections matched. Existing target data could not be overwritten.
- **21 live API smoke checks passed** in a disposable isolated test shop; no real money was transferred or existing owner shop changed.
- Browser visual checks covered Counter/Owner, grouped stock, reviewed label prefill and repair pages at desktop and 390-pixel phone width. Fictional invoice, quotation, collection and repair PDFs were rendered and inspected. A long invoice correctly spans A4 pages.
- Signed release APK verified with Android v2 signature and installed/launched in the existing Android emulator without wiping data. APK and checksum are in `artifacts/mobile-release/`.

Remaining acceptance: a real Android camera/photo-picker/OCR and printer test with the shop's boxes and hardware. Local OCR recognised a synthetic English label with 91% engine confidence; parser regressions cover the provided box formats. macOS privacy denied access to the original Downloads photos, and the browser extension blocked automated file uploads, so no claim is made that those original photos or browser photo OCR were tested end to end. Photo review remains mandatory. Native emulator UI control was unavailable through the connected computer-use surface, so installation/launch is not a complete Android workflow test. iOS was not built. Provider settlement remains an offline reconciliation task. Customer acceptance/delivery evidence is a staff-recorded acknowledgement, not a remote electronic-signature service.

Build warnings remain for a dependency's macOS plugin metadata, the older configured NDK recommendation and optional WebAssembly dry-run imports. Android release and JavaScript web builds succeeded. Scaling beyond current per-collection/report and photo limits requires further engineering; this release is not an independent security audit or a promise of zero defects.
