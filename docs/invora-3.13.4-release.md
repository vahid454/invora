# Invora 3.13.4 — LenDen contact controls and collection printing

LenDen customer cards now provide a **Status** action for staff with customer-view and customer-management rights. It opens a compact, keyboard-aware sheet with Contact allowed, Do not contact, Blocked, Defaulter and Fraud concern. A private reason is required, the latest customer status is loaded before editing, and conflicting edits must reload before saving. Successful changes refresh the ledger and clear previously selected reminder recipients.

Do not contact suppresses reminders and call/collection queues while still allowing in-person dealings. Blocked, Defaulter and Fraud concern also prevent new credit, sales and device/repair intake for that customer. Receiving repayments remains allowed. Changing a status preserves balances, original dates and transaction history. Contact allowed restores normal eligibility, subject to existing reminder and permission checks. These are internal shop labels; no message is sent when they change.

The server enforces status changes, shop boundaries, customer-management permission and dealing restrictions. Status updates record the reason, time and acting staff identity through the existing transaction/audit/mirror pipeline. Replayed requests retain the existing idempotency protection. No additional writable database or new service is introduced.

App-generated A4 collection PDFs now show the shop/title and column headings only on the first page. Later pages continue the table without repeating those headings. Page numbers and long-note continuation remain intact. Stock reports and other PDFs retain their existing header behavior. Existing Google Sheets Recovery Print settings are unchanged.

The existing teal design and five-tab navigation are preserved. The new status action stays on the customer card; its editor supports small screens, larger system text, keyboard insets, loading, retry and failed-save recovery. No production customer or financial record was modified for testing.

## Validation and delivery

173 Flutter tests, 92 backend unit tests and 103 Firebase emulator integration tests passed (368 total). Added coverage checks all three requested flags, reason validation, stale edits, cross-shop isolation, staff authorization, reminder/call-sheet exclusion, unchanged ledger entries and permitted repayment. Widget checks exercise the inline action, selection clearing, failed saves and the status sheet at 320 pixels with 1.5 text scaling and an open keyboard.

A five-page fictional A4 collection report was generated and visually inspected on pages one and two. Text assertions checked that title/shop/column headings occur only on the first page, the final customer remains present, all pages are A4, and a separate stock control report still repeats its headings. No physical printer or physical Android device run is claimed.

Flutter analysis and `git diff --check` are clean. The release web build and signed Android APK built successfully. Firebase Hosting and the existing retail function are deployed; the published version endpoint reports 3.13.4+27. A browser smoke test in the disposable demo shop verified the Status action, all five choices, selecting Do not contact and cancelling back to an unchanged ledger. No live form was submitted.

Signed APK: `artifacts/mobile-release/Invora-Android-3.13.4.apk`. Its signer certificate matches 3.13.3. SHA-256: `4988bec81cfcfb634d21047cd4272743fe61eddc1331864fb71ea208ffdb66a7`. Build, deployment and test evidence is recorded in `artifacts/mobile-release/invora-3.13.4/validation.json`. Update the Android app or reload the web app to receive these controls. Existing macOS plugin, Android NDK/KGP and WebAssembly warnings remain outside this Android/JavaScript web release.
