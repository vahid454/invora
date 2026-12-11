# Invora 3.13.3 — stock navigation and screen recovery

Opening stock from Shop setup & health previously pushed the embedded stock body as a route without a Scaffold/AppBar. It produced Material/layout exceptions and offered no back action. Stock now opens as a complete screen by default. Only the retained main Stock tab explicitly uses embedded mode, preserving the existing five-tab workspace. The Owner attention stock shortcut uses the same fixed route. Search, grouping, stock filters, device details and selection remain available.

Catalog failures now show a recoverable error when opening inventory filters. The Add item screen can retry a failed catalog load without closing or discarding the form. Saving remains disabled until initialization succeeds. No failed load creates stock or a supplier invoice.

Shared list screens rebuild their data model and listener when their endpoint or workspace changes, instead of continuing to query the old source. Late results from the previous list are discarded. Shared resource loading catches synchronous failures in the normal error/retry view and ignores refresh callbacks after the page has been disposed.

Fifteen new widget regressions exercise actual navigation from setup to opening stock at 320 and 800 pixels with 1.3 text scale; entering the Add item form and returning; all six other setup links and health refresh on return; the Owner attention stock shortcut; endpoint/workspace changes and late responses; synchronous failure/retry; refresh after disposal; inventory filter failure/retry; and initial Add item catalog failure/retry. The original navigation regression failed before the stock page fix.

No production financial, customer, stock or workbook records are modified by these tests. Firebase emulator tests use the isolated demo-invora project. Backend authorization, calculations and database rules are unchanged. Real physical Android hardware/printer checks are not claimed. Existing macOS open_file plugin, Android NDK alignment and WebAssembly warnings are tracked separately; this release targets Android and JavaScript web.

Validation: 167 Flutter tests, 82 backend unit tests and 101 Firebase emulator integration tests passed (350 total); Flutter analysis and git diff --check are clean. Android release APK and JavaScript web release built successfully. Fifteen new navigation/loading regression tests pass. Hosting is deployed as 3.13.3+26; server calculations/rules/functions are unchanged.

Browser smoke test: the published site was signed out, so the disposable training shop was used to open Stock, enter Add item and return to the retained Stock tab. No form was submitted. All seven actual setup navigation targets were exercised by widget tests; a signed-in production-owner browser run and physical Android hardware run were not performed.

Signed APK: artifacts/mobile-release/Invora-Android-3.13.3.apk. SHA-256: `bdf0a1874857b4b0a6986c7280720a6b3e44eac56dfe609f5e18329ec1dc5806`. Its signer certificate matches 3.13.2. Evidence: artifacts/mobile-release/invora-3.13.3/validation.json.
