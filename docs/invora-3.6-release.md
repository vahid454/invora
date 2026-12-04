# Invora 3.6.0 · 29 November 2026

Flutter Android/web **3.6.0+13**; Firebase retail API **3.6.0**.

- Overview receipt and stock cards have equal widths and heights when side by side. Their intrinsic height grows with wrapped currency, captions and system text size; larger accessibility sizes stack naturally.
- LenDen search runs after full, branch-scoped ledger allocation. It covers names, primary/alternate/supporting phones, addresses, customer notes, original register references, original customer IDs, open-entry notes and follow-up notes. Search is case-insensitive, supports multiple words and formatted Indian phone pastes, and treats punctuation literally.
- Repayments are allocated against the complete ledger before selecting sources. Original-date ranges are inclusive and apply to individual outstanding borrowings. An old settled loan is never revived by a date filter. Search/date filters can select part of a customer's balance; matching totals are labelled, with the full customer balance shown separately. Filtering never writes the account or changes debts.
- Original dates are visible above results; sort direction, amount bounds, reset and clear controls are available. Server-side validation rejects invalid dates, reversed ranges, negative amounts and inverted amount limits. Pagination remains 20 by default, with 50/100 options.
- The search text restores correctly on navigation. Debounced responses retain generation protection. Reset cancels pending searches, and export uses the latest typed query even before the debounce finishes. Changing filters clears previously selected reminder contacts.
- A4 collection rows now contain original date, customer/contact/address, entry/notes, original amount and remaining amount. Repeat borrowings are separate rows, sorted globally by original date by default. CSV includes the same original/remaining source amounts and distinguishes them from the full customer balance. Both formats export all matching pages.
- Original amount means the original amount in the imported register, or the original debt recorded for a newly posted ledger source. It is not the financed invoice's total selling price. Imported historical receipt evidence is not replayed as new cash.
- Collection sheets exclude internally flagged accounts and shop-held customer credit. A negative customer account is not presented as money to collect. Very long notes flow into headed continuation pages without printing through amount columns or the footer.

## Evidence

Flutter analysis: no issues. **92 Flutter tests**, **34 backend unit tests** and **73 Firebase emulator integration tests** passed. New tests cover equal card geometry at 360/430/800 px with enlarged text, restored/debounced search, note/contact matching, source-date limits, partial repayments, filtered summaries/exports, original/remaining amounts, credit exclusion and long-note pagination.

Fictional multi-source A4/CSV samples are under `artifacts/mobile-release/invora-3.6.0/`. The normal report and a continuation page were rendered and visually inspected. The release APK is signed and has an adjacent SHA-256 file.

Existing customer records, balances, archives and the original Google Sheet are not reset or overwritten by this release. Emulator tests and live posting checks use isolated disposable shops only. The existing nightly backup policy is unchanged. Physical-camera and printer acceptance and documented pilot query limits still apply.

## Reliable web updates

Browser verification exposed an older cached Flutter client after deployment. Web builds now require Flutter 3.50+ and use `--web-content-hash`, with an inline custom bootstrap and revalidation headers for root/entry scripts. The bootstrap retires only the legacy `flutter_service_worker.js` registration; it does not clear authentication storage, Firestore persistence or pending financial commands. Two bootstrap regression tests pass, including failure fallback and preserving an unrelated messaging worker. This follows [Flutter web content hashing](https://docs.flutter.dev/deployment/web#web-content-hashing---web-content-hash) and [custom initialization](https://docs.flutter.dev/platform-integration/web/initialization).

The release passed 28 live API checks in an isolated disposable shop. Android installation/launch verified versionCode 13 and versionName 3.6.0, with no fatal app crash observed.

Final deployed-browser verification observed version 3.6.0 after an ordinary reload, equal overview card sizes, a formatted alternate-phone lookup returning one matching account with the correct total, and the expanded original/remaining entry details. The published hashed entrypoint matches the local bundle and the root response requires revalidation.
