# Invora 3.13.12 — build 38

LenDen promises need only a valid date. The optional note may be omitted, empty or whitespace; owners and staff with follow-up access can save it. Normal notes and other follow-up kinds still require text. Missing promise dates return a clear error. A date-only promise does not change the account balance, erase earlier notes or grant collection permission. The newest promise date and previous nonempty note remain visible together.

Both the quick Promise screen and the full follow-up form label the note optional when Promise is selected. Saving returns to the same LenDen state; full-shell tests exercise a date-only save with the selected tab, search, page size, page, scroll and expanded customer preserved. Empty note text is not displayed as a blank line in note history.

Shop management is the single workspace heading. The redundant Owner controls heading was removed; authorization and tool visibility are unchanged. The staff collection switch and people-first activity improvements from [build 36](invora-3.13.12-build36.md) remain in place.

Validation: 216 Flutter tests, 104 backend unit tests and 128 Firebase Auth/Firestore emulator tests passed (448 total). New checks cover date-only promises by owner and staff, missing dates, normal-note validation, unchanged balances and preserved earlier notes. Flutter analysis is clean. Builds, deployment, signature and checksum evidence are stored under artifacts/mobile-release/invora-3.13.12-build38. No live transactions, staff access grants, archives or backups were changed for these follow-ups. Physical Android/printer testing was not performed.

Website: https://invora-shop.web.app. The Android display version remains 3.13.12 and the internal build number is 38. The Google console handoff remains pending: direct workbook connection on the branded origin requires the existing Web client to authorize the two Invora origins, then the matching platform allowlist update. Existing workbook mirrors and the compatible old-origin setup fallback remain available.

Signed APK SHA-256: `f19cfd210016e81b5f94add4465c998712dd7070cbcc3d7da3c7a5ad0433eeae`. Package com.example.smart_plaza and signing identity preserved.

Backend and both hosting addresses are deployed. Public version checks confirm 3.13.12 build 38 at each address.
