# Invora 3.9.0 · 1 December 2026

Flutter Android/web **3.9.0+18**, Firebase functions **3.9.0**, reporting-mirror schema **3.9**. Existing posted records, original source spreadsheets, archives and recovery files are preserved. The active application remains invora-app plus invora-cloud; legacy applications are unchanged.

## Daily closing

Workspace → Daily closing provides business-date and branch-based actual money reconciliation. Enter opening drawer cash, review the server's method totals, then enter physically counted cash. Expected cash includes actual customer/supplier receipts and payouts, finance receipts/refunds and recorded cash expenses. Net invoiced sales are displayed separately from actual cash movement. Cash differences require an explanation. A reviewed preview token prevents closing changed totals.

Submission keeps a snapshot for owner review. New transactions or corrections affecting that date mark the closing as changed and block review until it is revised. A revision requires the current record revision and a reason; the previous snapshot remains in ClosingRevisions. Only the owner marks a closing reviewed. Staff require shifts.use, reports.view and branch access. Staff shifts continue to reconcile the staff member's own recorded cash, including finance cash entries; daily closing covers the whole branch.

## Device and customer histories

Device details → Complete device history combines receipt, supplier purchase where available, matching posted sales/returns, transfers, detail corrections and repair jobs matched by known IMEI/serial. Invoice events open the original invoice, including its warranty terms; the app does not invent a warranty expiry or adjudicate warranty coverage. Customer details → Complete customer history combines invoices/returns, payments, ledger events, promises/notes and repairs, with search and pagination. Companion contacts appear on the profile. The existing complete ledger and shareable statement remain available.

Histories use current shop and branch authorization. Each event category additionally requires its existing view permission. Viewing a customer does not grant access to their financial ledger. Purchase cost remains subject to inventory.cost.view. No customer or device records are copied to another primary database.

## Interrupted-work recovery

Unfinished sales, quotations and stock/purchase-item entry use the existing protected device vault. Draft keys include backend origin, signed-in account, branch and form type. The owner identity is captured immediately, before the first autosave. Drafts save changed content about once per second, flush on app lifecycle changes and form disposal, and expose save/restore failures. The user explicitly chooses Restore draft or Start fresh. Raw incomplete form text can be recovered without turning it into a transaction.

Restoring reloads current products, identified devices and the customer. It never restores a trusted server quote or automatically posts anything. Posting still checks stock, GST, discounts, finance and authorization on the server. Stable command IDs and any already-created server sale-draft ID are retained. Existing uncertain requests remain in Pending actions and are retried with the original body/key. Completed work clears its local draft; a local cleanup failure cannot turn a successful posting into a failed financial transaction.

Drafts are device-local, not cross-device cloud drafts. A browser/device must permit its protected storage. Abrupt OS termination before an autosave completes can lose the most recent keystrokes. Posted Firestore data and protected pending requests are separate from this form-recovery convenience. Clearing browser site storage can remove local drafts; it does not erase saved cloud records.

## Owner attention and reporting

Workspace → Owner attention lists pending approvals, completed sales below recorded cost, recent stock corrections, negative stock, overdue latest customer promises and recovery/sync problems. Flagged customers are excluded from the overdue contact-oriented list. Entries open the relevant invoice, device, customer, review queue or recovery page. These are on-demand checks, not automatic messages or background push notifications.

Overview and unfiltered business reports include operating profit after recorded expenses and inventory write-offs, in addition to gross profit. The calculation uses taxable sales less returned taxable sales, sold-item cost, recorded expenses and stock losses. It excludes unrecorded overheads and income tax. Shared branch expenses are not arbitrarily allocated to filtered model/staff invoice groups. Existing model/category/brand/staff drill-downs and period-versus-current-balance distinctions remain intact.

## Finance reconciliation

Workspace → Finance reconciliation lists completed finance invoices and their provider, customer, original invoice date/reference, assignment after returns, net recorded receipts and remaining provider balance. Filter by provider, invoice date, status or search. PDF and CSV exports apply those filters across all matching pages. These are invoice-date filters; balances include all recorded settlements for the matching invoices.

Actual provider receipts/refunds are recorded separately from customer payments and LenDen. Posting requires the new finance.settle permission plus sales/report view and branch access. It uses transactional limits and idempotency, rejects over-settlement and cannot create customer debt. Finance credits from returns can produce a negative remaining balance, meaning money owed back to the provider; an actual refund can settle that credit. Only the owner can mark an erroneous settlement reversed, with a reason; the original record is retained. Use an actual provider refund for money genuinely returned, not a record correction.

Settlement entry is manual; there is no bank feed or automatic provider confirmation. Existing customer-receipt dashboard figures retain their customer-only scope. Daily closing and finance reconciliation show provider money separately, preventing double counting against sales or customer down payments.

## Setup, support and recovery

Workspace → Shop setup & health links shop/tax details, staff, opening stock, opening dues, workbook status and recovery. Staff/stock/dues checks reflect each shop's operating needs and are not forced registration gates. Last backup evidence and the 9 PM India-time schedule are visible. Cloud backups do not silently become a physical disk file on each logged-in device; existing desktop pulls and the encrypted recovery export remain the supported local-copy paths.

Staff & permissions can create owner-approved temporary read-only support access for up to 24 hours, with selected stock, invoice, customer and/or repair views. It grants no posting or export permission and no infrastructure/IAM access. The server enforces expiry on every request and blocks all commands even if write permissions are forged. Firestore rules also block expired membership/status reads. Invitations and access changes use the existing audit trail. Owners can disable access earlier. Staff still verify their own email. No passwords, verification links or recovery keys belong in support messages.

DailyClosings, ClosingRevisions and FinanceSettlements are included in the reporting mirror and encrypted recovery snapshots. Isolated restoration tests verify closing versions and finance settlement history. The original source register is not updated. Scheduled backup times, cloud providers, service identities and paid-resource settings are unchanged. The previously pending immediate-mirror invocation permission is not granted by this release; the existing scheduled retry remains the fallback.

## Verification

124 Flutter tests, 45 backend unit tests, 85 isolated Firebase integration/rules tests and two web bootstrap regressions pass. Flutter analysis and TypeScript compilation are clean. Tests cover concurrent provider limits, idempotent receipts, actual provider refunds, immutable correction history, late closing revisions/owner review, restricted histories, protected form restore, first-autosave account switches, expiry rules and support invitation validation. New screens are tested at 320 and 800 logical pixels with 1.3 text scaling. A fictional two-page A4 finance report was rendered and visually inspected. An Android release candidate installed and launched on the local emulator without a fatal runtime error. Final release/deployment evidence is recorded in artifacts/mobile-release/invora-3.9.0/validation.json.

Physical camera/printer acceptance and full real-phone sign-in/operational testing remain device-specific. Large reports retain the existing 10,000-record pilot query bound, and an idle server can still cold-start. These checks are evidence for this release, not a guarantee of flawless operation or security.

Final deployment: all four existing functions, stricter Firestore expiry rules and Hosting were deployed successfully. Public client 3.9.0+18 uses `main.dart.9a547b4c.js`, which matches the final build. Live browser smoke retained the owner's session and opened daily-closing calculations, finance reconciliation/PDF, owner attention, shop health and an existing customer's original-dated ledger history. One transient health-read connection error recovered using the existing retry control. Smoke testing did not post records. The signed APK SHA-256 is recorded with the validation evidence and sidecar.
