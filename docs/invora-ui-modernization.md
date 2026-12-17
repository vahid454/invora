# Invora UI modernization

## Scope and baseline

The running application is Flutter (`invora-app/lib/retail`), with Firebase Auth, a server-authoritative Node/TypeScript Functions API and Firestore (`invora-cloud`). Angular, .NET and the older Expo implementations remain legacy. This project changes presentation only: no schema, endpoint, accounting, authorization, scanner decoding, backup, PDF or live-record changes.

Primary navigation is a retained, lazy IndexedStack (Overview, Stock, Sell, LenDen, Workspace). Detail screens use the existing Navigator. Workspace/ListModel retain filters, pagination and cached reads. ResourceView preserves content through refresh and blocks stale actions. Permissions remain in both frontend and backend. Existing validators, command idempotency and revision checks must remain unchanged.

Screen inventory: sign-in/registration/verification/password recovery; overview; inventory/model/device detail and editing; receive/opening stock and purchasing; barcode, label OCR and batch receiving; POS and invoice/return/detail; customers/suppliers/contact import; unified LenDen, receipts, allocation, promises, notes, corrections and recovery; payments, expenses, transfers, old phones and repairs; quotations; reports, finance reconciliation, closing/shifts; staff permissions/activity; owner review/attention; branches, shop/category settings; licensing; workbook connection and recovery health.

Existing inconsistencies: literal light colors, only one app theme, repeated oversized stacked summaries, narrow desktop content, full-page progress spinners and reports without a shared accessible chart vocabulary. Existing financial distinctions (sales versus receipts, current balances versus period movements, assignments versus payouts) must remain explicit.

Unrelated modified/untracked files are recorded in `artifacts/ui-modernization/worktree-before.txt`. A presentation source snapshot is retained there. No reset, data deletion or production test transactions are permitted.

## Incremental implementation plan

1. Establish analysis, Flutter/backend/emulator test and build baseline; generate demo-only before screenshots.
2. Centralize semantic light/dark colors, spacing, typography, tabular figures, focus/touch and motion tokens. Retain bundled Noto Sans to avoid runtime font downloads and missing rupee glyphs.
3. Refresh shared surfaces, headers, summary cards, lists, search/filter/pagination, loading/error/empty states. Add local light/dark/system preference.
4. Improve the existing mobile shell and add a collapsible permission-aware desktop navigation, retaining every destination and tab state.
5. Introduce a dependency-free Flutter chart vocabulary with exact-value accessible interaction and empty/zero/negative handling; connect only existing authorized report data.
6. Refine overview, stock, POS, scanning, contacts, purchases, LenDen, reports and management through the same components. Do not add unsupported metrics or optional simulation.
7. Run responsive, theme, permission and financial regression tests. Inspect screenshots, build signed Android/web artifacts, document limitations and rollback evidence.

## Validation and release evidence

Completed 13 December 2026 as Invora 3.14.0, Android build 40. Demo screenshots are synthetic test fixtures, never production financial evidence. Physical camera, Bluetooth/USB HID scanner, thermal printer and actual budget-phone performance require hardware and cannot be certified by widget tests.

## Implemented design system and components

`theme_system.dart` centralizes light/dark schemes, typography, surface/outline/status colors, 48-pixel touch targets, 8-pixel spacing, 16-pixel radii, a 1000-pixel desktop breakpoint, 1240-pixel management content and short theme motion. Device-local System/Light/Dark selection is exposed under Workspace → Your account → Appearance. Reduced-motion accessibility disables the root theme transition. The bundled Noto Sans font is retained; no remote font or chart dependency was added.

`design.dart` now exposes contextual semantic colors for shared panels, headers, fields, badges, financial key/value rows, information/error/empty states and management tiles. Forms stay narrower than management dashboards. Existing forms remain mounted when scrolled outside the viewport so fixed footer validation stays available; a full-scroll regression test covers this. No validation rule was relaxed.

`retail_components.dart` contains compact page introductions, equal-height responsive summary rows, static accessible loading skeletons, non-intercepting camera guides and desktop POS columns. `business_charts.dart` supplies line, signed bar and small-composition donut rendering. Touch/hover selection, previous/next keyboard-focusable controls and exact-value lists expose real labels and amounts. Signed composition falls back to bars; empty/all-zero states are explicit. Drawing is capped at 120 values and exact lists paginate by 20 without losing later values. No projected business figures are created.

`async_views.dart` retains existing caching, pagination, debounced queries and refresh semantics. It adds clear-search actions, skeletons on first load and opt-in desktop tables. Loading and failed-refresh table actions are blocked for pointer, keyboard and semantics just as the existing card actions are. Table columns consume the same DTO fields; unavailable cost values display a dash.

## Modernized screens and navigation

- Overview: compact shortcuts and responsive KPI cards replace the tall Statistics stack. Every available metric and period/invoice drill-down remains. Received money, finance assignments and current balances retain distinct captions.
- Reports: existing date/category/brand/provider/staff filters and exports remain. Growth adds signed sales comparisons; Payments adds receipt composition and existing method drill-downs; Stock adds current ageing and existing daily sales data. Profit appears only when returned by the authorized server response.
- Stock: individual device/model/quantity records have desktop tables with existing search, filter, opening and selection callbacks; grouped models retain their expandable controls. Mobile cards retain their details and permitted cost visibility.
- Billing: wide screens place customer/items next to payment, finance, exchange and invoice review. Narrow and enlarged-text screens retain the vertical workflow. The same Form, controllers, validators, quote/post commands and invoice actions are used.
- Customers, suppliers, purchases and quotations: desktop tables use existing records and detail routes; mobile cards remain. Phone long-press/copy is retained.
- LenDen: existing compact actions, original dates, source allocations, filters, page-size selection, notes/promises, safety statuses and recovery export remain. Shared surfaces and semantic positive/negative colors support dark mode. No accounting or contact-eligibility rule changed.
- Scanner/receiving: fixed, non-intercepting camera guides and clearer reviewed-device progress improve presentation. Camera lifecycle, callbacks, OCR, decoding, batch validation, duplicate rules, USB/Bluetooth keyboard input and manual fallback are unchanged.
- Workspace, repairs, expenses, shifts, closing, staff, settings, recovery and onboarding use the same shared typography/surfaces/controls. The five mobile destinations stay Overview, Stock, Sell, LenDen and Workspace. Desktop navigation is collapsible and preserves the active tab. Workspace access rules continue to gate all management tools.

Theme changes keep the same authenticated Workspace rather than recreating it. Tests verify selected tabs and workspace identity survive appearance changes. Existing state-preservation tests cover search, pagination, scroll, expansions and notes/promises/status returns.

## Before and after evidence

These are isolated DemoGateway fixtures, not live shop balances. Screenshots cover Overview, Stock, Billing, LenDen, Growth reports and Workspace at 320/390-pixel phone widths and 1440-pixel desktop width; dark captures cover phone and desktop. Additional existing screen tests exercise all supported modules at 360, 480, 800 and 1440 pixels with enlarged text.

- [Overview before](../artifacts/ui-modernization/before/overview-390.png) · [Overview after](../artifacts/ui-modernization/after/overview-390.png) · [Dark overview](../artifacts/ui-modernization/after/overview-390-dark.png)
- [Billing before](../artifacts/ui-modernization/before/billing-1440.png) · [Desktop billing after](../artifacts/ui-modernization/after/billing-1440.png)
- [Stock after](../artifacts/ui-modernization/after/stock-390.png) · [Dark LenDen](../artifacts/ui-modernization/after/lenden-390-dark.png) · [Dark reports](../artifacts/ui-modernization/after/reports-1440-dark.png)
- [Complete changed-file list](../artifacts/ui-modernization/changed-files.json) · [Validation record](../artifacts/ui-modernization/validation.json)

## Functional regression report

Baseline after environment repair: Flutter analysis clean, 221 Flutter tests (219 existing plus two screenshot fixtures), 104 backend unit tests, 128 isolated Auth/Firestore emulator tests and the web release build passed. Initial test attempts were blocked by sandbox sockets and generated package paths pointing to an expired temporary SDK. Restoring the checksum-verified official SDK and regenerating package paths with the locked dependencies resolved these environment failures. They were not application defects.

Final: Flutter analysis clean, **241 Flutter tests + 104 backend unit tests + 128 emulator integration/security tests = 473 passing tests**. Web release and signed Android release builds passed. Evidence logs are under `artifacts/ui-modernization` and `artifacts/mobile-release/invora-3.14.0-build40`.

The suite exercises login/session/password setup, routing, staff collection controls, stale-data blocking, tenant isolation, stock receiving and duplicate identities, label parsing/scanning, checkout/GST/discounts, invoice posting, allocated receipts, ledger original dates/corrections/notes/promises, refunds/returns, reports/exports, reviewed workbook operations and existing recovery/security paths. New tests cover dark-mode contrast, local preference persistence/failure rollback, selected-tab/workspace retention, chart empty/zero/negative/large data, exact-value pagination, large figures, scanner overlay hit testing, desktop stale-action blocking and form lifecycle through scrolling.

The first modernization full run found two regressions: the dashboard test located the replaced StatisticRow rather than its action label, and scrolling could dispose a staff Form before the footer Save action. The locator now targets the action label; the form is retained and validated. Focused reruns and the final full suite passed. No backend, API, rule, schema, dependency-lock or accounting-code change was made.

Published-browser smoke testing used only Explore demo shop: sign-in page showed 3.14.0, overview metrics rendered, New sale exposed the customer/GST/item/payment controls, returning restored the workspace, LenDen exposed original dates and collection controls, and Workspace destinations/appearance choices were visible. No real credentials or shop records were used. Dark mode and desktop layouts were verified through rendered Flutter screenshots and automated tests; an additional browser interaction with the off-screen appearance control was not completed because accessibility nodes changed during browser automation.

The JS bundle grew from 5,931,392 to 5,981,163 bytes (+49,771 bytes, approximately 0.84%). This is a build-size comparison, not a real-device performance benchmark. No new chart/font/network dependency or additional report-fetch contract was introduced. Existing static list pagination and debounced search remain.

## Delivery and limitations

Live sites are https://invora-shop.web.app and the compatible https://smartplaza-12656.web.app. Both publish 3.14.0 build 40. Hosting alone was deployed; backend, Firestore rules, backups and live shop records were not deployed or changed.

Signed Android package: `com.example.smart_plaza`, version 3.14.0, versionCode 40. Existing signing certificate is preserved. APK: `artifacts/mobile-release/Invora-Android-3.14.0-build40.apk` with adjacent SHA-256 sidecar and signature/package evidence. It updates compatible existing installations without uninstalling. It does not add an automatic APK updater.

Physical Android installation, actual device camera/OCR accuracy, USB/Bluetooth HID hardware, thermal/A4 printer output and budget-phone frame timing require hardware and remain unverified here. No iOS release was built. Existing macOS open_file, Android NDK/Kotlin migration and optional Wasm interop warnings remain; JavaScript web and Android release builds pass. Google workbook OAuth setup on the branded origin remains the separate pending console-sign-in task; existing workbook mirrors/fallback are preserved.

The optional profit simulator was intentionally omitted. There is no new global multi-entity search endpoint, no fabricated period comparison/net profit and no invented catalogue data. Existing authorized entity searches remain. Further enhancement of those features should be scoped separately from cosmetic modernization.

## Rollback

For web, use Firebase Console → Hosting → select each existing site → Release history → the successful release immediately before 3.14.0 → Roll back. Repeat for both sites if needed. Since no backend, schema or data changes were deployed, a UI rollback requires no database restore.

For source review, `artifacts/ui-modernization/presentation-before.tar.gz` contains the pre-change presentation files and pubspec. Extract it into a temporary review directory, compare only the files in `changed-files.json`, and restore selected presentation files deliberately. Do not blindly overwrite later work, signing material, environment configuration or data. Build any Android rollback as a new higher versionCode using the existing signing key; Android installations should not be uninstalled or downgraded to roll back a visual change.

## Next improvements

Test this release on the staff's actual phones/scanner/printer first. Then prioritize a user-confirmed update flow, measured low-end-device performance and the pending workbook connection setup. These remain separate follow-ups, not claims of completion in this release.
