# Inovra Android 2.0 — retail workspace

This release replaces the default Android entry point and every reachable business screen with the native Flutter retail workspace. It uses the existing authenticated .NET 10 retail API and PostgreSQL financial authority. The former Firebase compatibility interface and the old Expo app are not entry points in this APK.

## What is implemented

- Overview with posted sales, actual money received, customer dues, finance assigned, supplier payable/credit, tax-inclusive stock investment and permission-controlled profit.
- Customer and supplier search; inline contact creation during sale, purchase or money recording. Address and both phone numbers are directly visible in the contact form.
- Inventory for individual devices and quantity stock, coloured status, model/IMEI/serial/label search, camera scanning, brand/category/status filter sheet, protected device corrections and printable item labels.
- One receiving workflow from Inventory and Purchases. Each phone has its own identity, RAM, storage and colour. Additional rows can be removed before saving. Existing product models are reused rather than creating duplicate SKUs.
- An ordinary **Add item** form for counted accessories. It can be opened from a sale's stock picker. Existing category billing defaults reduce repeated HSN/tax entry; a missing default requires the correct billing details. The form records stock already physically present and does not fabricate a supplier payable or GST input-credit claim.
- Sales with inline customer lookup, item selection, split cash/UPI/card receipts, checkout discount, optional exchange, optional due date, finance provider/reference and agreed customer down payment. The server quotes CGST/SGST or IGST from the supply state before posting.
- Finance company amounts are not cash receipts or customer debt. Only the unpaid, discounted customer share remains in LenDen. The backend integration suite covers this distinction.
- Invoice history with date/provider/name/phone filters, authoritative PDF preview, system print/share, item identities, returns and actual refund method/amount. Returned credit uses the original discounted values and is posted transactionally with stock and the actual refund.
- One customer LenDen balance, Give/Receive, original dates, history, direct Promise / notes actions, optional promises, old register entries, companion reference contact, reviewed CSV import, filtered A4 collection PDF and CSV. CSV files can be opened or shared through Android. Page size is above the results: 20 by default, with 50/100 options.
- Collection origins and date filters exclude settled old borrowing. Closed historical invoices are filtered before the active-document limit is applied. Unallocated customer credit reduces remaining sources oldest first. Finance amounts remain attached to their invoices and do not age or settle unrelated loans.
- A reviewed multi-customer reminder queue. The server checks safety flags before providing a reminder. The current recipient number is taken from that same server response, rather than a stale queued contact. The app opens WhatsApp/calls only after a tap; it does not automatically send messages or claim delivery.
- Native performance/GST/stock-aging reports, payment history/receipts, expense recording, branch stock transfer, old phone acquisition/inspection, staff access, actor-labelled audit history, categories/brands/tax rates, shop settings, branch creation and password change.

## Financial and session boundaries

The phone is a client. The shop's PostgreSQL database remains the primary record. Money requests use exact decimal strings; the UI does not post client-computed GST or balances. Posting, returns, allocations, finance separation, identity uniqueness, permission checks and posted-history protections remain on the server.

The API host must use HTTPS. Cleartext traffic is disabled in the release manifest. Access tokens stay in memory; rotating refresh tokens and unresolved commands use platform secure storage. Android application backup is disabled for this protected device state. Signing keys, database credentials, Backblaze keys and owner bootstrap secrets are not included in the APK.

Before sending a business mutation, the client retains its exact request and idempotency key in protected device storage. A network interruption does not automatically generate a new financial POST. **Pending actions** retries the original request. Draft invoices/purchases can be reviewed against a fresh server quote before posting. Financial records stay on the server when a phone is changed or the app is reinstalled; sign into the same shop to retrieve them. Device-local unresolved commands do not migrate automatically, so inspect server history before recreating an interrupted action on another phone.

## Activation and existing data

A public hosted shop has **not** been provisioned by this release. No domain, cloud account or managed database was supplied. The APK supports an activated HTTPS shop address and existing API owner/staff credentials. A vendor build can prefill the address:

```sh
flutter build apk --release --dart-define=INOVRA_API_BASE=https://your-activated-shop-domain
```

Customers do not need Docker or Tailscale on their phones. Hosting is a vendor operation: use the production TLS/deployment preparation in `docs/deployment.md`, reserve the migration owner for migrations, and use a restricted runtime database role. The current backend is one merchant database per deployment, not a pooled multi-tenant control plane. Platform billing, automated merchant provisioning, account recovery emails and Play Store distribution remain separate commercial-release work.

No live database was reset, migrated, uploaded or deleted during this implementation. Existing Firebase/desktop/Google Sheets records are not silently copied into another system. Review the correct merchant's exports, validate a register import, reconcile totals and retain the original data before any migration. The import UI provides the complete CSV header template and a preview before commit.

**Explore demo shop** is isolated, disposable training data. It supports the navigation and selected checkout/ledger examples; unsupported training mutations report that they are not simulated. Demo documents are marked as training documents, not tax invoices. Do not enter real customer data into the demo.

## Backups and commercial release conditions

Deleting the phone app does not delete the server database. That is different from guaranteeing that data can never be lost. Before charging a shop, provision and verify:

1. An always-on HTTPS API and a merchant-isolated PostgreSQL database; no publicly exposed database port.
2. Managed database point-in-time recovery where available, plus the existing encrypted backup/recovery tooling and a private independent offsite destination. A daily 9 PM backup alone can lose the transactions since that backup.
3. Backup freshness/failure alerts and a restore rehearsal to a separate database. Reconcile stock, balances, invoice snapshots and documents after restore.
4. Owner/staff access review, licence/subscription provisioning, a recovery/support procedure, privacy/retention terms and a signed release distribution process.
5. A real-device pilot against the actual hosted address, including the shop's printer, barcode labels, WhatsApp handoff and restored data. Emulator and automated tests do not replace this pilot.

No new paid services or public source publication were performed. Existing backup credentials remain local/server-side. Refer to `docs/data-storage-security.md` and the recovery launchers for the existing deployment's storage and recovery details.

## Source and verification

Flutter source worktree: `artifacts/android-workspaces/smart_plaza`, branch `codex/android-foundation`. It is a Git worktree of the Smart Plaza repository. Use this worktree for this release; older Expo folders and another checkout may still contain the older app.

```sh
cd artifacts/android-workspaces/smart_plaza
flutter pub get --enforce-lockfile
flutter analyze
flutter test --no-pub
flutter build apk --release --no-pub
```

The existing app signing identity and Android package `com.example.smart_plaza` are retained. The separate old Expo package `com.vahidmansuri702.invora` is not this app. The release manifest displays **Inovra** and version **2.0.0 (4)**.

Verification results and APK checksum are recorded next to the release in `artifacts/mobile-release`. Backend tests use disposable PostgreSQL containers, never the live shop database. Mobile tests cover secure request handling, exact amounts, interrupted writes, session rotation, checkout/receipt flows, primary navigation and rebuilt modules at 360/480/800 pixels with enlarged text.
