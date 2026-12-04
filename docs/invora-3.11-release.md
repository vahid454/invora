# Invora 3.11.0 · 4 December 2026

Flutter Android/web 3.11.0+20 and Firebase backend 3.11.0 add the INR 499 annual shop license. The established Flutter/Firebase app and all shop records are preserved.

Workspace → License & renewal shows price, expiry, payment/review history and renewal actions. The first available payment channel is the confirmed UPI QR for **Vahid Kha Mansuri — 8109300454@ybl**. Owners submit a 12-digit UPI reference for manual bank verification; it cannot activate a license itself. Pending requests prevent repeat-payment controls and cross-shop reference reuse. An operator-only review tool records receipt, rejection or externally completed refund, with an immutable audit trail. QR/license receipts never enter customer LenDen or shop sales totals.

Razorpay order creation, signed callbacks/webhooks, server-side capture verification, recovery reconciliation and refund recalculation are implemented. Actual merchant setup is still required; there are no live gateway keys or new Secret Manager grants in this release. Test payments cannot grant live entitlements. A configured internal test shop can test Razorpay without offering test checkout to other shops.

The approved launch policy requires licenses for new shops and gives existing shops 14 days from first enablement. Server writes check expiry. Existing records, views, exports, recovery files and nightly backups remain available after expiry. Renewals use 12 calendar months and preserve unused paid time. No recurring debit is created. Existing grace deadlines are not extended by re-running setup.

License orders/receipts, manual requests, reviews and entitlement records join existing encrypted backups. Direct client writes to them and global merchant settings are denied. No live financial/customer/inventory records are cleared and no legacy application is modified. Operational setup and limits are documented in [licensing payments](licensing-payments.md).

Release verification and exact deployment evidence are recorded in `artifacts/mobile-release/invora-3.11.0/validation.json`. Sandbox/live merchant payment acceptance, physical UPI-app scanning and Google Play billing approval are not claimed as completed.


Final validation: **132 Flutter tests, 55 backend unit tests, 93 Firebase integration/rules tests and two web-bootstrap tests pass**. Flutter analysis and TypeScript compilation are clean. The four existing functions and Hosting were deployed; no new IAM grants or paid service were added. The signed Android v20 APK installed and launched on the isolated emulator; its UPI visibility declaration, signature and SHA-256 were checked. Public web version 3.11.0+20 uses `main.dart.5d75f175.js`, matching the tested local build. Browser demo smoke verified the new licensing navigation, price, two disabled training payment options and responsive layout, with no browser errors. No signed-in live payment was performed.

The confirmed QR policy was enabled on **4 December 2026 at 9:47 AM IST**. Existing shops' grace ends **18 December 2026 at 9:47 AM IST**. Razorpay remains disabled pending merchant account setup. The authenticated operator review queue was checked without approving or changing production claims. The APK checksum is `3e204652ba92cdc6a8e21fa3d30d66e691228905d18b1a1c2c5b91d34fa5eeea`.
