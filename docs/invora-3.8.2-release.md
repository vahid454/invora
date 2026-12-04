# Invora 3.8.2 · 1 December 2026

Flutter Android/web **3.8.2+17**; Firebase retail API **3.8.2**. Workbook schema and backup policy are unchanged.

Device and quantity-item details now open the same thermal-label options dialog: paper size, 1–50 copies, optional selling price and PDF preview. The app follows the category's configured group: Accessories defaults to price on; Mobile/Electronics and unknown categories default off. The switch overrides the current print job without changing category or product data.

Labels include the shop name and keep their stable QR identities. Optional price comes from the current server-side selling price; purchase cost, margin and private notes are excluded. IMEI/serial/SKU is printed in full or the request fails with a paper-size explanation. Paper sizes are 50×30, 40×20 and 30×20 mm. Printing at actual size is required. Physical printer/scanner testing remains a hardware acceptance step.

Server validation now rejects unknown label kinds, ambiguous price flags and fractional/invalid copy counts. Repeated selected IDs are deduplicated. Existing per-shop authorization, export permission and branch checks remain enforced. Label generation does not post or alter financial records.

Validation: Flutter analysis; full Flutter suite; backend unit suite; isolated Firebase emulator suite including HTTP label generation, cross-shop access, branch/staff permissions and unchanged stock/revision checks. Four fictional sample PDFs were generated and all three paper sizes were rendered and visually inspected. Release build/deployment results are recorded after completion below.

Final local results: **114 Flutter tests**, **42 backend tests**, **77 Firebase emulator integration tests** and **2 web bootstrap regressions** pass; Flutter analysis and TypeScript compilation are clean. The APK is signed with versionCode 17 and its SHA-256 sidecar verifies. Browser reload retained the real shop session and Stock opened normally. That shop currently has no stock records, so no test stock was inserted to exercise its print action; the options dialog is covered by widget tests at 320 px with 1.3 text scaling, and real HTTP PDF generation is covered in the isolated emulator.

Deployment completed: existing retail function in asia-south1 and Firebase Hosting only. No Firestore rules, IAM bindings, scheduled workers, records or backup settings were changed. The public web version is 3.8.2+17; entrypoint `main.dart.39f3e8a2.js` matches the built bundle and requires cache revalidation.
