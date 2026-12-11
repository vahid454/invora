# Invora 3.13.9 — simpler staff access and handy LenDen actions

Staff access now has five simple groups: **Billing & customers**, **Stock & purchases**, **Repairs**, **Reports**, and **Expenses**. Role presets remain available; the long individual-permission list is collapsed under Advanced. Partially selected custom roles remain partial instead of being silently broadened. Shared view dependencies remain selected when another enabled group needs them. Existing permissions are preserved until the owner changes a group or role.

**Collect existing LenDen dues** is a separate switch. Billing staff can receive money with a new invoice and leave an unpaid customer amount in LenDen. Enabling billing, stock or reports does not grant collection, giving money, reversal or staff-administration rights. Collection remains off in the cashier preset. Owner-only entry corrections retain the previous release's checks.

## Staff account workflow

In Workspace → Staff & access → Add staff, the owner enters the employee's name, email, mobile number, temporary password, permissions and branch. New staff require a phone number; existing accounts continue using email and gain phone login after the owner saves a mobile number. Indian 10-digit numbers normalize to +91; international numbers use +country code. A staff login number is unique and cannot belong to another shop's staff account. Saving a changed number removes its old login alias atomically.

The employee signs in using **email or staff mobile number + password**. Their email must first be verified, using the existing verification/resend flow. A new temporary-password account then chooses a private password before shop records become accessible. Verification is not silently bypassed, and a staff account cannot create its own independent shop to escape its assignment. Restored sessions also respect password setup.

The owner can open a staff member and choose **Set new temporary password**. Existing passwords are never displayed. A reset requires an active staff account in the same shop, revokes Firebase refresh tokens, and gates shop operations until the employee signs in and changes the temporary password. Password updates are serialized with bounded leases; retries reuse an operation key and cannot reset a password a second time after completion. Staff cannot reset another user or the owner through this route. The employee's own password change checks their current password before replacing it.

Authentication stays in Firebase Auth. Phone sign-in uses a private, derived Firestore alias, checks current shop membership and verifies the password through the [official Firebase Auth REST interface](https://firebase.google.com/docs/reference/rest/auth#section-sign-in-email-password). The email is returned to the app only after the password succeeds, then the Firebase SDK creates its normal session. This uses no SMS provider. Wrong phone/password replies do not expose the associated email. Login attempts are throttled. The alias is routing metadata, not an additional credentials database; its canonical phone remains on the shop member record. Re-saving a staff member's phone can rebuild its alias during recovery.

Passwords are handled in memory over HTTPS and are excluded from business pending-command queues, command bodies, audit records, backups and journals. Only operation state is retained in CredentialOperations, now included in encrypted backup snapshots. Firebase manages its authentication credentials separately from shop data. Phone aliases and throttle documents are server-only; rules also deny direct member/status reads while temporary-password setup is required. No new IAM role, paid service or separate primary database was introduced.

## LenDen card

The compact action row is **Receive / Statement / Call / ⋯**. For billing staff without collection rights, Receive remains **Ask owner**. The menu contains **Give**, **Promise / notes**, **Review reminder / call**, and **Status**, according to existing rights. Normal-size cards keep the primary actions on one row; narrow layouts or larger text wrap safely.

Call opens the device's calling app, with a number chooser when two usable numbers exist. It does not place or automate a call. Flagged customers and contacts without usable numbers have Call disabled. Before opening a number, the app makes a fresh customer-status read so another device's newly applied contact block is respected. Reviewed reminder queues, long-press number copying, filter/page-size/scroll preservation and payment-allocation behavior remain covered by tests. Demo mode never opens a real call.

## Verification and release

202 Flutter tests, 101 backend unit tests and 120 Firebase emulator integration/security tests passed: **423 total**. Flutter analysis reports no issues; JavaScript web and signed Android builds passed. Tests cover phone aliases, duplicate/changed numbers, inactive and cross-shop denial, verification, password setup, owner resets, retry replay, credential exclusion from storage, direct Firestore setup enforcement, compact actions and preserved filter state. Existing production public Firebase configurations were checked with fictional nonexistent accounts; all returned the expected invalid-credentials response instead of an API-key restriction. No live staff/customer records or passwords were changed for testing.

Release: **3.13.9+32**, preserving the Android application ID and signing certificate. Signed APK: `artifacts/mobile-release/Invora-Android-3.13.9.apk`. SHA-256: `bebbc0e2195dc594b10f03e6430a85cf22a8b37afc9fea9430be26f900fe315e`. Deployment and smoke-test evidence is recorded in `artifacts/mobile-release/invora-3.13.9/validation.json`.

Physical Android hardware and a real telephone call were not tested. Existing dependency/toolchain warnings (open_file macOS plugin, Android NDK recommendation, Kotlin migration and Wasm dry-run) remain; release APK and JavaScript web builds pass. Store publishing remains deferred.

The existing retail API, nightly backup function, tightened Firestore rules and matching web build are deployed. A deployed-demo browser smoke test verified version 3.13.9, the mobile/email login label, staff mobile field, five grouped controls, the cashier collection switch staying off, collapsed Advanced rights, and Receive / Statement / Call with the requested secondary menu. No browser credential entry, account creation or live financial action was performed.
