# Invora 3.10.0 · 3 December 2026

Flutter Android/web **3.10.0+19**, Firebase functions **3.10.0**, reporting mirror schema **3.10**. Posted shop records, source spreadsheets and backups are preserved. The current Flutter/Firebase architecture and established visual design remain in use.

## LenDen and collections

Collection focus filters select all matching accounts, overdue promises, contacts due today or earlier, customers without an agreed payment date, or flagged accounts for internal review. These combine with name/phone/notes search, original dates, amount limits, sort order and visible page-size controls. Next-contact dates now persist on the server; a contact can be rescheduled or explicitly cleared. A completed Contacted/Call entry without a new contact date clears the earlier next-contact schedule. Clearing a promise no longer resurrects it in owner alerts. Promise and contact dates remain independent.

Flagged customers remain excluded from contact queues and reminder actions on the server. Internal review preserves their records without sending a message. Reminders remain human-reviewed and use respectful payment-arrangement wording. The displayed outcome is the last recorded conversation outcome; it does not imply a message was sent or money was collected.

Customer timelines show each entry's running balance. Search/date filtering and pagination are applied after calculating the complete permitted branch history, so the first matching row never starts from a false zero. LenDen account processing indexes parties, ledger entries and follow-ups once instead of repeatedly scanning the entire register for each customer.

Give/Receive includes a live account review with the current due/credit and estimated balance after the entered amount. It shows credit held when a receipt exceeds the current due. The server remains authoritative; concurrent entries can change the final result. The preview never posts money automatically, and a saved receipt awaiting follow-up retry is not subtracted twice.

## App-wide list reliability and privacy

Paged screens now provide explicit refresh, last successful refresh time, accurate initial loading text, and a retry action after failures. Previously loaded records remain readable after a failed refresh, with a visible explanation. Their row actions are disabled until loading succeeds, preventing actions against stale results. Pull-to-refresh also refreshes LenDen totals. The standard page size stays 20, with 50/100 available.

Customer profile APIs no longer return account balances or private collection notes to staff without `customers.credit.view`. Ledger/follow-up actions enforce the same permission on the server and are hidden in the profile when unavailable. Profile reads skip financial lookups when permission is absent. Existing branch and shop boundaries remain enforced.

## Documents, mirror and recovery

A4 collection sheets and CSV include active promise date, next contact and last outcome alongside original date, original amount, remaining source amount, customer contacts/address and notes. Existing source-level repayments and export filters are preserved. The reporting workbook Collections tab gains next-contact and outcome columns; schema 3.10 forces a fresh mirror even if no financial revision changed. Firestore remains authoritative; editing Sheets does not post transactions.

Follow-up dates are included in the existing encrypted snapshots. An isolated emulator restore drill verifies the dates survive restoration. The nightly 9 PM India-time schedule and backup providers are unchanged. The pending permission for immediate mirror invocation is not applied by this release; the scheduled retry remains the fallback. Automatic physical-disk copies still require the configured desktop backup pull or an explicit encrypted recovery export.

## Verification and remaining limits

127 Flutter tests, 49 backend unit tests, 88 Firebase integration/rules tests and two web-bootstrap tests pass. Flutter analysis and TypeScript compilation are clean. Tests cover stale-list action protection/recovery, collection queries and totals, overpayment previews, clearing promises/contact dates, source allocation, running balances, restricted profile responses, shop isolation and an isolated recovery drill. A fictional multi-page A4 collection sheet is rendered and visually reviewed. Final release and smoke evidence is recorded in `artifacts/mobile-release/invora-3.10.0/validation.json`.

Full operational testing on physical phones, scanners and thermal printers remains device-specific. An idle backend may cold-start. Large reports retain the existing 10,000-record pilot bound. These checks do not guarantee flawless operation or absolute security.


Final delivery: the four existing functions and Firebase Hosting deployed successfully. The signed APK SHA-256 is `fbd74e309f042a17635a717eb594dde8947607c5b6e3366c7bdaa97aa4a1096c`. Android version 3.10.0/build 19 installed and remained running in the isolated emulator with no app-process error entries. The deployed web sign-in screen, all five primary tabs, collection menu, receipt balance preview and Business pulse were smoke-tested using the isolated demo. The previous authenticated browser session was unavailable, so signed-in live-shop operations were not claimed as tested. Demo data was cleared by reload; no production records were posted or deleted. The client entrypoint is `main.dart.ca5f1689.js`.
