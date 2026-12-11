# Invora 3.13.11 — owner corrections and staff view-only LenDen

The owner can update an existing LenDen note instead of appending another follow-up. In LenDen, open a customer's Promise / notes menu, then choose Edit existing note for a saved follow-up or Edit entry notes for ledger annotations. Add note / promise remains a separate action. Manual old dues and money-given entries also retain their Edit entry / Correct entry flow for original date, amount and note corrections.

Every edit requires a reason and the current record revision. Firestore transactions preserve the before/after snapshots, actor and time in the shop's corrections history. Concurrent stale edits are rejected. Legacy imported records without a revision can be corrected using revision zero. Note-only changes leave money, account balances, original dates and issued invoice snapshots intact. Manual financial corrections retain the existing applied-amount checks and linked payment/account reconciliation.

Existing customer LenDen is now owner-only for collections, changes to notes/promises/contact status, manual corrections, customer payment reversals, standalone payouts and posted invoice returns. Saved legacy collection or ledger-adjust grants cannot bypass this boundary. The staff-access screen no longer offers the collection override. Owners can still assign the simplified Billing & customers group, which permits viewing existing LenDen and creating new entries and invoices. New manual entries can include their own reason/note; new invoices can include their own note and payment. Staff cannot attach a later note or edit old records. Ask owner sends the existing review request without posting money.

Staff need customer viewing and payment-creation rights plus new-LenDen or new-sale rights to create an advance. Viewing balances/statements still needs customers.credit.view and branch access. Customer contact editing is owner-only once the customer has ledger history; new customer creation and separate invoice billing recipients remain available according to role. Supplier payments are unchanged.

When adding a note/promise or updating an existing follow-up from a LenDen card, saving returns directly to the same LenDen list. Search, filters, current page/page size, expanded customer and scroll position remain in place. Opening an editor or status sheet dismisses the prior input focus so returning cannot pull the list back to an old search field. New regression tests exercise all four actions through the full shop shell on page two, including preserved expansion and navigation selection. A filter that deliberately excludes the updated customer still removes that row; the nearest valid page is retained if the last page disappears.

## Validation

- 212 Flutter tests passed, including existing-note editing, required correction reasons, staff view-only notes and staff new-entry notes.
- 102 backend unit tests and 124 Firebase Auth/Firestore emulator tests passed. Coverage includes legacy permission bypass attempts, shop isolation, stale revisions, imported entries without revisions, unchanged balances and unchanged posted invoice snapshots.
- Flutter analysis reports no issues. Web and Android release builds are recorded with signature/checksum evidence under artifacts/mobile-release/invora-3.13.11.
- No live customers, transactions, staff passwords, archives or backups were modified for tests.

Physical Android hardware is not available in this environment. Owner note editing uses the existing shop-scoped Firestore/outbox/Sheets/backup pipeline; this release does not introduce another primary database or change backup schedules. Dependency warnings for macOS open_file, Android NDK/Kotlin recommendations and optional Wasm compatibility remain separate from the successful JS web and Android APK builds.

Web and retail backend are deployed. A published-site demo smoke test confirmed that saving a follow-up returns directly to the LenDen tab at the customer list. The signed APK uses version 3.13.11, build 34 and the previous signing certificate. SHA-256: `cb7ef7edc02711eb2972192d0dcadac8230a38bb8294233a269d9049880a4871`. All 438 automated tests passed.
