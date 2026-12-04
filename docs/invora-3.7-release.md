# Invora 3.7.0 · 30 November 2026

Flutter Android/web **3.7.0+14**; Firebase retail API package **3.7.0**.

The retail workspace follows the supplied mobile-shop references: a teal shop header, white content surfaces, compact coloured shortcut tiles, pastel statistics rows and stock cards with visible actions. Invora retains its five navigation destinations and adds a shop drawer; the drawer switches destinations without stacking duplicate workspaces. All pushed forms inherit the teal header.

Overview has Today, Yesterday, This week and This month selections. The dates appear alongside the statistics. Sales, purchases, actual receipts, expenses, finance and report drill-downs carry that selected period; current stock and customer/supplier balances remain clearly labelled current balances. Purchase value counts only completed purchases in the selected branch and period, and is returned only to owners or staff with purchase-view access. Gross profit retains server-calculated cost of sold items, rather than subtracting all purchases from sales.

Stock has All stock / In stock / Sold filters and per-model Sell / Add stock actions. Sell opens the available identities for that model before checkout. Add stock loads the complete saved model into the existing category-driven receiving form, preserving the IMEI requirements and bulk capture flow. Expanded devices remain inline and paginated. Access to actions still follows staff permissions.

Workspace uses the same compact shortcut grid, grouped into daily work and shop management. Tiles retain descriptive labels and adapt their column count to the active font, whole-word widths and larger text sizes. Narrow layouts use a balanced grid instead of splitting labels mid-word. The overview receipt/device metric pair retains equal intrinsic dimensions. No offline toggle, notification bell or placeholder action was introduced.

Validation: Flutter analysis reports no issues; 99 Flutter unit/widget tests, 34 backend unit tests, 74 isolated Firebase integration tests and two web-bootstrap tests passed. Tests cover period queries/drill-downs, device selection, preselected receiving models, drawer navigation, 319px layouts at normal, 1.5× and 2× text alongside existing 360/480/800px module coverage, completed purchase totals, branch/date isolation and permission filtering. Release verification results are recorded in `artifacts/mobile-release/invora-3.7.0/validation.json`.

No live records, original Sheets, archives or backups are deleted or reset. Firestore remains authoritative; the existing reporting mirror, backup schedule and recovery policy are unchanged. There is no new writable database or additional paid service.

Known limitations: physical camera/box-label acceptance and printer testing still require real devices. Existing Flutter plugin warnings for macOS file-opening, Android Kotlin/NDK migration and JavaScript-only web dependencies remain; this release targets Android and the JavaScript web build. New design checks do not constitute certification of every physical device or permission combination.

Final release verification: 30 live API checks passed in an isolated disposable shop, followed by cleanup of that shop and test login. The signed versionCode 14 APK installed and launched on the Android emulator. The deployed browser retained the existing authenticated session after reload; the corrected 319px grid, desktop Overview/Workspace and selected period were visually checked. The final public entrypoint is `main.dart.758976dd.js`.
