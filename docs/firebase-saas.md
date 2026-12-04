> Current client release: [Invora 3.9.0](invora-3.9-release.md), with daily closing, connected histories, protected form drafts, owner attention, finance reconciliation and temporary support access. [Invora 3.8.2](invora-3.8.2-release.md) introduced optional thermal-label prices; [Invora 3.8.0](invora-3.8-release.md) introduced retained tabs, Firebase read caching and the reconciled shop workbook.

> Previous release: [Invora 3.1 counter workflow and design](invora-3.1-release.md). Unified category-driven entry, combined stock, invoice/ledger notes and the scan-first workspace supersede the older counter-workflow descriptions below.

# Invora Firebase application — operating and release guide

Updated 29 November 2026. The current application is `invora-app` (Flutter Android and web) plus `invora-cloud` (Node 22 Firebase Functions). The .NET, Angular and Expo directories are retained legacy implementations. Do not use their setup keys, server-address fields or database launchers for this release.

## Sign in and switch devices

Open https://smartplaza-12656.web.app or install the signed Invora APK. Create one owner account using your own email and a password of at least 12 characters. Verify the email, then choose **I have verified my email · continue**. Verification can be completed in another browser. A saved registration resumes only for the same Firebase UID. A different device with no saved shop draft asks for shop details once; server transactions prevent a second shop being created for the same account.

Use the **same account** on Android, Mac or Windows browsers to access the same cloud shop. Creating another email account creates a separate shop. Staff use their own invited email/password and assigned branch/permissions. Browser authentication lasts for the browser session; Android uses Firebase-managed authentication storage. Forgotten passwords are reset through Firebase email; support never needs the password.

The pilot owner is `vahidmansuri022@gmail.com`. Its shop was explicitly verified and linked to the approved Invora workbook. The original Smart Plaza LenDen workbook remains an archive and is not overwritten. New merchants require a separate, explicitly linked workbook; they never share the pilot workbook.

## Where records live

Firestore in project `smartplaza-12656` is the authoritative store. Every business record is scoped beneath `shops/{shopId}`. Firebase Auth holds account credentials; Firestore membership controls active staff, branches and permissions. The API verifies revoked tokens and verified email on each request. Client Firestore rules deny financial writes and role edits.

Posting a transaction commits stock, money, ledger, audit history, the duplicate-request receipt and a mirror event together. Amounts use integer paise on the server; the API exchanges decimal strings. Financial actions are not silently posted offline. Pending requests retain their original idempotency key so retrying an uncertain payment cannot create a second movement. Backup snapshots retain those receipts too.

Sheets is a derived report, never a second writable primary database. Its named tabs are refreshed from one Firestore snapshot; manual edits to those tabs will be replaced. Use the app or reviewed CSV import to change records. A failed mirror does not undo a confirmed sale or payment. The worker retries every five minutes and reports its checkpoint in **Workspace → Data & recovery**.

## Recovery and scheduled copies

The server's daily job is **21:00 Asia/Kolkata**. It creates a consistent shop snapshot, compresses it, encrypts it with AES-256-GCM and a key derived separately for each shop, then copies it to:

- Private Google Cloud Storage bucket `smartplaza-12656-invora-recovery`, with versioning, enforced public-access prevention and seven-day retention.
- Private Backblaze bucket `invora`, under `invora/{shopId}/`.

Metadata size and SHA-256 are verified after upload. Per-shop failures do not prevent other shops being backed up. The app shows the private and offsite checkpoints separately; an offsite failure must not be confused with a missing primary record. Google Firestore point-in-time recovery is enabled. Daily snapshot recovery may omit changes since the last successful snapshot; PITR provides another recovery route. No system can promise that records can never be lost.

**Physical disk:** the configured Mac pulls only this owner's encrypted Backblaze prefix into `~/Documents/Invora Backups/Cloud/{shopId}`. The script uses `rclone copy --immutable --checksum` and `rclone check --one-way --download`; it never deletes remote or local backups. The Mac must be running, signed in and connected. Schedule is 9 PM with a 9:15 PM catch-up, plus sign-in catch-up. Other computers and phones do not automatically receive disk copies merely by signing in.

Run a disk-copy check manually from the repository:

```sh
python3 scripts/pull-invora-cloud-backups.py
```

The private selection is `.private-backups/cloud-runtime/local-backup.json`; it contains the exact shop ID and destination, not an encryption key. Backblaze credentials remain in owner-only rclone configuration. The job's output/logs confirm whether a usable cloud snapshot existed. A sleeping/offline computer cannot make an on-time local copy.

For a portable file on any device, choose **Save encrypted recovery file** and use a separate 16–200 character recovery password. Save that password away from the device. This password-protected format is distinct from server-encrypted nightly backups. Firebase passwords and login tokens are not exported. Restoring records is an operator procedure with reconciliation; the app does not overwrite a live shop from an uploaded file.

`invora-cloud/src/recovery.ts` supports restoration drills only into a fresh `drill-*` tenant on a local Firestore emulator. It refuses a populated target or a non-local emulator configuration. Integration tests restore encrypted snapshots and compare stock, money, sequence counters and idempotency receipts. A production disaster recovery also needs Firebase Auth identities, service configuration and separately protected encryption keys. Keep the encryption key recovery copy and original archives.

## Counter workflow

- **Inventory → Receive stock** asks whether this is a supplier purchase or stock already in the shop. Both use the same per-device entry form. A supplier purchase creates its payable; opening stock does not invent a supplier invoice.
- Create a model once. Receive each phone with its IMEI, color and memory details. A custom category in the Mobile group still requires an IMEI. Brands and categories can be added inline; duplicate names are rejected.
- Quantity accessories use **Add item**, with a default Generic brand. HSN and GST are required for correct invoicing; do not guess a tax classification.
- Scan a known shop label, IMEI or serial to identify existing stock. Device identity scanning during receiving fills the code; it cannot infer a manufacturer's RAM/color/price database. Manual code entry remains available when the camera is unavailable. Version 3.3 adds local full-label photo OCR with reviewed field prefill; see the release guide for recognition limits.
- A sale can create/select the customer inline. Review the server-calculated GST, discount, finance provider and actual payment methods before posting. Only unpaid agreed customer down payment becomes customer debt. Finance-provider amounts remain separate.
- LenDen is one give/receive ledger. Original unpaid sources survive partial repayments. Search, original-date and amount filters affect the report, with default 20 records per page; exports cover all matching rows rather than just the page. Internally flagged contacts are excluded from collection call sheets/reminder queues.
- Invoices print from immutable snapshots: seller/buyer details, identities, taxable goods, GST and HSN summaries, amount in words and service-centre warranty. Printed finance information identifies the provider/reference without exposing expected provider payout/down-payment amounts.

## Build, test and deploy

Use the SDK matching `invora-app/pubspec.yaml` (this workspace uses Flutter 3.50.1 / Dart 3.14) and Java/Android SDK. Release signing is required; ignored `android/key.properties` references the private keystore. Never commit a keystore or secret configuration.

```sh
python3 scripts/build-invora-app.py all
```

Set `INVORA_FLUTTER` to the Flutter executable if the global SDK is older. The script runs analysis/tests, builds Android and web, and writes the versioned APK, SHA-256 file and release metadata under `artifacts/mobile-release/`.

```sh
cd invora-cloud
npm ci
npm run build
npm test
npm run test:emulator
```

The integration command uses `demo-invora` emulators, not the live shop. Java 21+ is needed for the emulator. From the repository root, deploy the reviewed result:

```sh
cd invora-cloud
npx firebase deploy --project smartplaza-12656 --config ../firebase.json --only functions:invora,hosting --non-interactive
```

Keep runtime metadata in ignored `invora-cloud/.env.smartplaza-12656`; credentials belong in Secret Manager. The ₹1,000 monthly alert is a notification, not a spending limit. Monitor charges and backup failures. No additional paid service is required by these fixes.

## Release limits and acceptance

Invora 3.0.1 validation: Flutter analysis reports no issues; 64 Flutter tests, 20 backend unit tests and 38 Firebase emulator integration tests pass. Deployed web navigation was exercised at 390×844 and 1440×1000 with no uncaught browser errors. The signed APK was installed and exercised on an Android API 36 emulator. Live API smoke checks pass for authentication, workspace loading, GST, sale posting, payment replay, inventory and PDFs. An actual encrypted Backblaze copy was verified on disk and restored into an isolated emulator: all 69 records at revision 12 matched.

The automated suite covers transaction integrity, cross-shop isolation, selected staff permissions, concurrent IMEI sales, discounts, finance, returns, original dates, filtered exports, registration resumption and encrypted recovery. It does not replace shop acceptance on physical devices, scanners, printers, the actual GST configuration or load testing.

Pilot bounds: 10,000 rows per queried business collection/report and 20,000 per backup collection. Plan managed exports/indexed pagination before growing past these limits. Cess billing is explicitly rejected. GST filing/IRN generation, automatic bank/UPI verification, paid SaaS subscription billing, automatic WhatsApp sending and automatic production restore are not implemented. Workbook assignment for additional shops is an operator onboarding step. Do not describe this as an audited or unlimited commercial service.

Support: vahidmansuri702@gmail.com.
