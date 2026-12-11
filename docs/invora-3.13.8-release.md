# Invora 3.13.8 — allocated receipts and owner LenDen corrections

Receive money now offers **Oldest first** and **Choose entries / split** for an authorized customer collector. A ₹1,000 receipt can apply ₹500 to each of two dues under the same customer and selected branch. The form shows original dates, descriptions, original amounts and current remaining amounts, with an exact allocated/unallocated total. Customer or branch changes clear the previous selection. Reloading clears stale amounts. Supplier payments, payouts and invoice checkout do not accept selected old-dues allocations.

The server validates each original ledger entry ID inside the posting transaction. It rejects duplicate targets, other customers/branches, unavailable dues, stale balances, amounts above a remaining due, and splits that differ from the receipt total. One payment retains its total and allocation snapshots; separate ledger lines carry each applied amount. Shared import batch IDs do not combine distinct loans. Automatic collection retains FIFO/advance behavior. Explicit targets survive date ordering, including backdated receipts. Reversing a split receipt restores the source dues. If a target is subsequently voided, its released receipt becomes ordinary customer credit rather than disappearing. Invoice outstanding balances, collection sheets and reporting use the same source calculation.

Payment history and the ledger timeline expose allocation details. Payment receipts include the receipt total followed by individual original-date allocations and the balances immediately after that receipt. Those are historical balances, not today's live dues. A fictional sample receipt was rendered and visually inspected during validation.

Long press a customer in Customers, the contact chooser, a LenDen card, or the contact panel to copy the phone number. A customer with two distinct numbers opens a number chooser. Missing numbers leave the clipboard unchanged. The profile also has an explicit Copy phone action. Copying never triggers receipt posting, reminders or navigation.

## Owner corrections

In **LenDen → Statement → Correct entry / history**, the owner can correct a manual opening due or money-given entry's original date, amount and register note. A nonblank reason is required. The screen shows the existing date/amount, applied payments and projected customer balance. It retains entered values after a failed correction, with an explicit reload action for stale data.

The server checks the current owner's membership and compares both entry and account revisions. It rejects stale edits, reversed entries, nonpositive amounts, reductions below payments already applied, staff access and records outside the shop. Posted invoices and received payments keep their return/reversal workflows; this editor cannot rewrite them or change customer/branch identity. Date changes can reassign automatic FIFO repayments; explicit allocations remain attached to their entry IDs.

A correction atomically updates the live manual ledger entry and customer account. A money-given correction also aligns its linked outgoing payment's date, amount and note. The shop-scoped Corrections collection retains the reason, actor, time and complete before/after entry and payment snapshots. For imported openings, historical receipts stay counted once; changing the opening remaining due adjusts the displayed original amount by the same difference. Before snapshots and the original reference workbook/archive are retained. Repeated successful commands with the same key reuse the saved result.

Firestore remains authoritative. The existing outbox carries corrected ledger/accounts/payments and Corrections records into the reporting mirror; existing encrypted backups include them. This release does not add another writable database, change backup schedules or permissions, or delete live data. Live shop records were not changed for testing.

## Validation

Flutter: 197 tests passed. Backend: 99 unit tests passed. Isolated Firebase Auth/Firestore emulators: 117 tests passed. Total: 413. Coverage includes split sums, exact source IDs, stale/concurrent receipts, invoice-specific settlement, reversals, owner correction revisions, imported history, staff/tenant denial, phone-copy gestures and retained form state. Flutter analysis and build results, deployment evidence, APK checksum and hardware limits are recorded in `artifacts/mobile-release/invora-3.13.8/validation.json`.

This release preserves the existing Android application ID and signing identity. Store-listing work remains deferred. Physical Android hardware and thermal printing were not exercised during this change.

Release builds and both Firebase deployments passed. The deployed demo browser smoke test verified version 3.13.8, original-due selection, rejection of an incomplete split, the owner correction review form, a two-number chooser, and copying a single phone followed by pasting it into LenDen search to find the correct customer. No live financial command was submitted.

Signed APK: `artifacts/mobile-release/Invora-Android-3.13.8.apk` (build 31). SHA-256: `3cb4595dd9cb58464ad2ec7de106d36251b7f3f63226ddae70f56c139ba71c9a`. The certificate matches the previous release. Flutter analysis reports no issues; `git diff --check` is clean. Known dependency/toolchain warnings remain recorded in validation evidence.
