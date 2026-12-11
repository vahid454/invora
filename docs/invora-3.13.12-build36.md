# Invora 3.13.12 — build 36

## Public address

The primary website is https://invora-shop.web.app. The shorter invora.web.app name belongs to another Firebase project and could not be reserved. Both hosting sites use the same project, Auth users, shop isolation, authoritative Firestore, reporting mirrors and encrypted backups. The previous smartplaza-12656.web.app address remains available for installed-client compatibility and transitional Google workbook setup. Signing in once on the new browser origin opens the same shop; no data is copied or reset. Firebase authorized domains and API CORS include the two new Invora hosting origins. Checkout links and app workbook/privacy links use the branded address.

Google workbook OAuth still needs the existing Web client's JavaScript origins extended to https://invora-shop.web.app and https://invora-shop.firebaseapp.com. The account browser available to the assistant was signed out. Until the console setting is completed, linked workbook mirrors continue normally; new workbook setup shows a clear fallback to the previously authorized address instead of launching a failing OAuth popup. After the console change, set platform/workbooks.googleAllowedOrigins to include the two new origins alongside the original ones. No new client, secret, OAuth scope, IAM permission or database is required.

## Staff LenDen access

Workspace → Shop management → Staff & permissions → choose staff → Receive existing LenDen payments.

The collection switch defaults off. It saves an explicit lendenCollectionEnabled opt-in together with lenden.collect and prerequisite customer/payment permissions. Legacy hidden grants alone remain ineffective. Turning it off blocks the next server collection request even if an old screen remains open. Financial corrections, existing-note edits, customer payouts, contact-status changes, invoice returns and customer receipt reversals remain owner-only. Staff with customer management/ledger viewing rights may append notes, promises and call outcomes. Staff with new-entry/billing rights may create new LenDen and receive payment with a newly posted invoice.

No live staff permissions were changed by this release. The owner chooses each collector. Existing blocked-collection notifications and the Ask owner flow remain available without posting money.

## Owner workspace and history

Owner review, Owner attention, setup/health, staff permissions, team activity, shop details and recovery controls are grouped under Shop management. Team activity starts with shop members, including inactive staff, then opens one person's searchable, date-filtered actions with pagination. New transactional audit events contain safe business-field before/after values, readable action labels and resolved customer/item names. Credentials, tokens, bank details and integration secrets are excluded. Large operations have a bounded change preview. Historical events without snapshots are labelled explicitly; previous values are not reconstructed from current records.

Owner attention distinguishes LenDen entry/note corrections from product/device corrections and opens the appropriate customer/device/invoice/stock/recovery record. Correction reasons, actors and selected before/after fields are visible. Overdue promises include the current pending balance.

## Version and validation

The Android display version remains 3.13.12 as requested; its internal versionCode increases to 36 so the updated APK can replace build 35 and receive future updates normally. The package and signing identity are preserved. No archives, backups or shop transactions were deleted. Exact test, signature, deployment and checksum evidence is recorded under artifacts/mobile-release/invora-3.13.12-build36. Physical phone/printer acceptance and a real Google workbook consent flow are not performed by automated tests.


Validation completed: 214 Flutter tests, 103 backend unit tests and 127 Firebase Auth/Firestore emulator tests passed (444 distinct tests). A final focused rerun passed seven staff/owner UI tests, and the workbook fallback passed its three focused Flutter tests. Flutter analysis is clean. Web and signed APK builds passed. Browser smoke testing confirmed the branded address and people-first owner activity navigation; public HTTP checks confirmed both web versions and new-origin API CORS. No physical Android/printer test was performed.

The remaining Google setting is under Google Cloud → Google Auth Platform → Clients → **Invora shop workbooks** in project smartplaza-12656 (public client ID 716245733456-pq5vec0u03as3pgjn4lbvuh2jekgfqdf.apps.googleusercontent.com). Add the two new origins under **Authorized JavaScript origins**, preserve the existing origins/scopes, and save. Do not create or share a client secret. After the owner confirms the change, Invora support can append the same origins to platform/workbooks.googleAllowedOrigins so the app enables direct connection on the branded site. Until then the explicit fallback is shown and creates no pending setup lock.

Final APK SHA-256: `98f3a61f7de7a7b59c2c3aec499d97870120a980357df512c0b9d5d85016cc0b`. Package com.example.smart_plaza, versionName 3.13.12, versionCode 36; previous signing identity retained.

UI follow-up, build 37: removed the redundant Owner controls heading. Shop management remains the single heading; all authorization checks are unchanged. Display version remains 3.13.12.
