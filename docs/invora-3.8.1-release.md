# Invora 3.8.1 · 30 November 2026

Android and web client **3.8.1+16**. Firebase API/functions remain **3.8.0** and workbook schema remains **3.8**; this update changes no financial data, server permissions or backup configuration.

LenDen search now has visible **Paste** and **Copy** buttons below the full-width input. Native long-press selection and keyboard copy/paste remain available. Paste reads the clipboard only when pressed, replaces the search and searches immediately. It collapses surrounding/multiline whitespace and preserves formatted phone numbers for the existing phone search. An older debounced query cannot replace the pasted query. A clipboard read that finishes after a newer edit cannot overwrite that edit.

Empty, blocked and over-200-character clipboard values leave the existing search untouched. Browser clipboard permission failures explain how to use long press or Ctrl/Cmd+V. Copy uses the current input without changing filters or searching again. Clipboard content is not logged or persisted separately.

Flutter analysis is clean and all **111 Flutter tests pass**, including six clipboard regressions covering formatted phone paste, pending debounce cancellation, copying, empty/blocked/long input and delayed clipboard reads. Clipboard tests mock the platform channel; they do not read or overwrite the user's real clipboard. Backend tests are unchanged because this release contains no backend changes.

The signed release APK builds with versionCode 16; its APK signature and SHA-256 sidecar verify. The web release is deployed to the existing Firebase Hosting site. Browser smoke testing confirmed that the authenticated session survives reload, the Paste/Copy buttons fit the narrow mobile layout, Copy enables when text is entered, and typing/clearing searches refreshes results. Two existing web bootstrap regression tests also pass. A physical Android clipboard smoke test remains unperformed; the platform-channel behavior is covered by widget tests.
