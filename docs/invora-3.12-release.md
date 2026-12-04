# Invora 3.12.0 · 4 December 2026

Flutter Android/web 3.12.0+21 and Firebase functions 3.12.0 add operator-controlled complimentary owners and individual trial extensions. The existing INR 499 annual plan and all payment/customer/stock history are preserved.

## Complimentary owner access

The server-only `platformBilling/config.freeOwnerEmails` array controls free access for selected owners. The requested entries are `vahidmansuri702@gmail.com` and `vahidmansuri022@gmail.com`. Matching resolves the active registered owner and checks their enabled, verified Firebase Auth email; staff email/contact settings cannot make a shop free. Verification can be cached for 60 seconds; the allowlist itself is read fresh. Removing an entry falls back to any valid paid/trial/grace period. No expiry, receipt or customer balance is overwritten.

The app shows **Complimentary / Free**, removes the payment requirement and hides checkout controls. Server checkout also rejects new charges for complimentary shops. Staff roles and branch restrictions continue to apply.

## Extra trial days

The operator can grant an individual shop 14 more days, or an integer 1–365 days. The extension starts from the latest of now, migration grace, current extra trial or paid expiry, preserving unused time. `subscriptions/trial` is separate from the paid subscription. A stable request ID makes a network retry idempotent; a new ID represents a new deliberate grant. Each CLI grant records a license audit entry. Disabling a trial leaves paid/complimentary/migration access intact. Records, reads, exports and scheduled recovery remain available after expiry under the existing policy.

Firebase console paths and the operator commands are documented in [complimentary access and trials](complimentary-access-and-trials.md). No hypothetical customer receives an extension automatically; the operator supplies the actual owner email and days. Trial records/audits are included in existing encrypted backups.

## Verification

134 Flutter tests, 57 backend unit tests, 95 isolated Firebase integration/rules tests, two config round-trip tests and two web bootstrap tests pass. Flutter analysis and TypeScript compilation are clean. Tests cover owner/staff distinction, unverified email denial, immediate allowlist removal, paid-expiry preservation, concurrent/retried trial grants, trial disablement and per-shop isolation. Config serialization preserves arrays and existing gateway/migration values.

No new cloud IAM permissions or paid service is introduced. Razorpay merchant setup remains pending. Final deployment/signature/smoke evidence is recorded in `artifacts/mobile-release/invora-3.12.0/validation.json`.


Final deployment: the four existing functions and Hosting deployed successfully. Public 3.12.0+21 uses `main.dart.4dbe4124.js`, matching the tested build. The requested two .com emails were added transactionally with an access audit entry; payment/UPI settings and grace dates were preserved. A read-only operator check of the registered shop owner `vahidmansuri022@gmail.com` confirmed `Complimentary` with write access. No example customer trial was granted. The signed APK signature and checksum were verified; SHA-256 is `b3051005dd82a7448db4b143cf472693fee0132383e3128884775897a995260d`. Physical-device full workflow testing for this version was not performed.
