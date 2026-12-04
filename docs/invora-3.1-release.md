# Invora 3.1 — counter workflow and design release

## Stock entry

**Add item** is the single category-driven form for inventory, purchase lines and missing stock while billing. A category in the Mobile group requires a 15-digit IMEI for every device, including custom Mobile categories. Each device has its own colour, RAM and storage, with optional second IMEI and selling-price override. Electronics can be counted or individually tracked by serial. Accessories use quantity and do not request an IMEI. Increasing a tracked delivery means adding a device card; cards can be removed before saving.

Model selection is optional: create a model in the same form or find an existing one. For a supplier purchase the form stages the item; stock and supplier payable post together only when the purchase is confirmed. Direct inventory entry records stock already in the shop and does not invent a supplier bill. Existing counted phone stock cannot silently be converted to invented identities; the server blocks that correction until the real identities are reconciled.

The stock workspace starts with all item types and statuses. One filter sheet controls device/quantity/model, category, brand and status. Search supports names, known IMEIs, serials and product barcodes. Sales selection restricts results to available stock. Filtered A4 and CSV exports cover all matching records. Cost visibility is enforced on stock results, exports and nested correction history; sale details also redact stored cost fields for staff without cost permission.

Grouped purchase receiving allocates the posted cost in whole paise across physical devices, so their combined cost exactly matches the purchase line. Quantity stock also receives the exact line cost; partial cost allocation uses integer arithmetic. This corrects future postings without rewriting posted history.

## Notes and invoices

The customer block no longer labels a buyer as an unregistered customer. A customer GSTIN appears only when supplied. Invoices use bordered seller/customer details, goods and HSN tables, posted GST totals, identity information and service-centre warranty terms.

Checkout accepts an optional **Invoice / LenDen note**, explicitly labelled as printed. It is copied to the immutable original invoice snapshot and its ledger source. Later **Add invoice / ledger note** appends a follow-up linked to the exact invoice and customer; it does not rewrite the original invoice, tax, payment or balance. Updated invoice PDFs include these additions. Customer collection PDFs and CSV include source notes and the latest later follow-up. Notes also appear in the workbook Notes tab. Do not enter internal safety/fraud comments in a field labelled as printed.

## Design

The Invora name is retained. A new scan-frame I mark replaces the storefront logo across Android, web and app headers. The dashboard puts **Scan & bill** first, followed by compact action and money cards. Additional money details are expandable. The workspace groups permission-filtered cards into counter/customer and management actions. LenDen keeps its headline balance visible and moves advanced filters into an expandable panel. Touch controls and text scaling retain the existing accessible minimums.

## Validation

Flutter analysis reports no issues; 67 app tests, 20 backend unit tests and 44 Firebase integration tests pass. These include dynamic/custom category requirements, atomic IMEI receiving, serial-tracked electronics, mixed-stock filtering, exact purchase-cost allocation, provider-filter compatibility and append-only invoice notes. Twelve live API checks passed in an isolated temporary shop before the final cost-allocation patch; that patch passed the emulator regressions. Phone and desktop browser navigation/layout checks pass with no uncaught errors. The signed release APK installed successfully on the Android emulator using the existing update identity. Physical device/scanner/printer acceptance remains necessary.

## Data and deployment

No live shop records are reset by this release. Firestore remains the single authoritative database; reporting mirrors and encrypted backups retain their existing configuration. See [the Firebase operations guide](firebase-saas.md) for the actual data locations, 9 PM schedule, device migration and recovery limits.

The release requires Android/web client 3.1 to use the unified entry form. Legacy API entry routes remain available for compatibility while old clients are replaced. Merchant app usage does not require Firebase CLI login or a server URL. Only deployment operators use the Firebase CLI.

Repairs/job management is not implemented in this release. Physical scanner, thermal printer and shop-specific acceptance remain necessary; automated tests and emulator checks are not an independent security audit or a commercial-scale load test.
