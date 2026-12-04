# Invora 3.5.0 · 29 November 2026

Client: Flutter Android/web **3.5.0+12**. Backend: Firebase **3.5.0**.

## Daily workflow

- One overview combines scan/billing shortcuts, collections, stock and owner insights. The Counter/Owner switch is removed; permissions still protect owner operations and purchase costs.
- Expanding a stock model and choosing all devices keeps the list inside Stock, with search, filters and visible pagination. Stock pages opened from dashboard shortcuts have a proper screen container.
- Review labels and amounts use stable columns and right-aligned tabular figures. Checkout highlights the exact customer debt that will enter LenDen; paid, discounted, exchanged and financed portions are separate. Quotations explicitly do not post a debt.
- GST setup is reachable directly from checkout. Saving shop registration refreshes billing context and invalidates the previous quote. Unregistered and composition configurations do not silently collect regular GST. A valid, actual GSTIN and matching state must be entered by the owner. Flat supplier pricing does not disable GST on a later registered-shop sale.
- Reports expose period shortcuts, category/brand/provider/staff filters and a visible Growth tab. Invoice filters count whole matching invoices, including mixed baskets; linked returns and receipts follow that selection. Balances remain current branch balances. Stock uses category/brand filters, and expenses remain branch-wide; the screen explains this distinction.
- A4 business summaries and readable CSV schemas include financial totals, GST, customer contact, finance, current invoice dues and stock identities. Collection CSV is one row per outstanding source, with original dates, notes, contacts and address. Empty CSVs retain useful headers. Call sheets display filters and collection totals, and exclude internally blocked contacts.
- Box capture preserves decoded identities when OCR disagrees, exposes the conflict for review, and uses explicit printed IMEI numbering when the same two decoded identities appear in reversed scan order. Captured-field counts, warnings and IMEI 2 validation improve review. Specs cannot be inferred from a bare IMEI; label OCR/structured data and operator review remain necessary.

## Requested register replacement

The operator verified the current registered owner's shop and its separate reporting workbook. The original Smart Plaza workbook was read only; it was not repointed as a writable mirror.

Before replacement, an encrypted archive was decrypted and verified locally, uploaded and downloaded for SHA-256 verification from private GCS and Backblaze, and saved in the existing physical-disk recovery directory. Login, staff access, shop/category/brand/tax configuration, audit history, idempotency receipts, numbering and recovery archives were retained. The owner-requested reset removed **41 old business records**.

Imported and reconciled:

- **314 customers**, **321 original register entries** and **267 historical transaction records**.
- **269 open entries across 264 customers**, total **INR 561,342.00**.
- Paid and closed source entries remain historical, with no outstanding debt.
- **9 missing/incomplete primary phone numbers** were preserved for correction; no invented numbers.
- **14 source review notes** were retained. One shared-phone group remains two distinct customers, identified by source customer IDs.
- Three explicit source cautions are internally blocked pending owner review; money can still be received, but reminder queues exclude them.

Opening ledger debits equal each source entry's remaining due at migration. Original amounts, prior receipts, source references/status, notes and transaction evidence are retained on the entry. Historical receipts are not reposted as today's cash. Source-calculated remaining amounts take precedence over incomplete paper receipt history; no fictitious payment or date is introduced to force reconciliation.

During replacement, a tenant maintenance gate blocks reads and commands, and workers avoid incomplete snapshots. The operation journal and encrypted archive are private. A failure after clearing begins leaves the shop locked for operator recovery; it does not expose a partially imported register. The app does not provide arbitrary data erasure or automatic live restore.

## Validation

- Flutter analysis: no issues; **88 tests passed**, including scaled layouts at 360/480/800 px, inline stock drill-down, report-filter access and OCR identity conflicts.
- Backend: **28 unit tests** and **71 Firebase emulator integration tests passed**.
- **26 live API checks passed** in a disposable isolated tenant, including GST, finance, exchange, discounts, stock, repairs and PDF/CSV exports. The actual shop was not used for test postings.
- The signed APK was installed and launched on the existing Android emulator: versionCode 12, versionName 3.5.0. Real camera/printer acceptance remains a shop task.
- The deployed web dashboard, stock drill-down, device details and report-filter layout were exercised in the browser using explicit demo data.
- Live-generated invoice, A4 collection sheet and filtered A4 business summary were rendered and visually inspected. The business summary is one A4 page in the sample.
- Two physical-backup integration tests also pass: identical ciphertext with different timestamps is accepted, and changed ciphertext of the same size is rejected without overwriting disk. The copier uses content comparison plus a [downloaded-content check](https://rclone.org/commands/rclone_check/).
- The pre-reset encrypted archive was restored to a new isolated emulator tenant: **107 documents**, all backed-up collections matched exactly. Production was not restored or overwritten by this drill.

APK: `artifacts/mobile-release/Invora-Android-3.5.0.apk` with adjacent SHA-256 file. Public test evidence under `artifacts/mobile-release/invora-3.5.0/` contains fictional deployment data only. Operational archives and actual customer information stay under ignored, owner-restricted recovery locations.

This remains a bounded pilot: normal operations query at most 10,000 records per business collection and backups at most 20,000 per collection. Further scale needs indexed queries/aggregation. GST filing/IRN submission, bank payment verification, automatic WhatsApp sending and automatic production restoration are outside this release.

## Post-import checkpoint

The Firestore shop, reporting workbook, private GCS backup and Backblaze backup were verified at revision **22** after import. The reporting mirror independently contains 314 customer rows, 321 ledger rows and 314 balances summing to INR 561,342.00. The original source Sheet was not edited. The published web version/build are 3.5.0/12 and its bundle hash matches the local release exactly.

The post-import cloud archive was copied to the configured physical-disk folder and verified against Backblaze by downloaded content. Its decrypted snapshot was checked for revision 22, 314 customers, 321 ledger entries and the exact INR 561,342.00 account total. The automated 9 PM disk-copy script now uses checksum comparison and a downloaded-content check, retaining immutable local backups when timestamps differ.
