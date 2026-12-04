# Invora licensing and payments

Invora costs **INR 499 per shop for 12 calendar months**, shared by that shop's permitted staff and devices. There is no automatic bank debit. Early renewals extend the current expiry; a renewal after expiry starts when payment is verified. Leap-day expiry clamps to the final valid date in February.

## Payment options

**UPI QR, available first:** receiving UPI ID `8109300454@ybl`, receiving name **Vahid Kha Mansuri**, amount INR 499. The authenticated owner opens Workspace → License & renewal → UPI QR. The QR and generic UPI intent carry the receiving address, name, INR amount and a unique transaction reference. The owner must confirm the receiving name in their payment app. Bank/provider restrictions and real-device UPI behavior still require acceptance testing. Copying the UPI ID supports payment from a separate device.

After paying, the owner submits the **12-digit UPI reference/UTR**, not a PIN or bank password. This creates a Pending request, without activating access or posting customer cash/LenDen. A shop can have one pending request at a time. References cannot be reused across shops. The app hides repeat payment controls while review is pending. Merchant-side verification compares the actual receiving bank transaction, amount, UTR and intended buyer/shop. A screenshot, payment-app success label or submitted reference is not proof of receipt.

**Razorpay, prepared but unavailable until merchant activation:** orders are created by the server for exactly 49,900 paise in INR. Checkout uses a short-lived, scoped HTTPS link; no Firebase token or Razorpay secret is embedded. The server verifies callback/webhook HMAC signatures, fetches payment/order data from Razorpay and requires a matching captured payment. Duplicate/concurrent callbacks cannot add extra years. Reconciliation can recover after a closed browser. Test payments never activate a live license. Full refunds recompute entitlement and preserve receipts/audit history; partial refunds do not prorate access automatically.

References: [Razorpay integration](https://razorpay.com/docs/payments/payment-gateway/web-integration/standard/integration-steps/), [Razorpay account setup](https://razorpay.com/docs/payments/create-account/), [Google's generic UPI intent guidance](https://developers.google.com/pay/india/api/android/in-app-payments).

## Operator QR review

The existing Firebase CLI operator account is used locally. No new public admin endpoint or cross-shop shop-owner permission is introduced. Compile `invora-cloud` first if operating from a fresh checkout. Listing does not change records:

```sh
python3 scripts/review-invora-licenses.py --list
```

Verify the real receiving bank record and buyer/shop before running an approval. Replace the placeholders with the reviewed request and bank UTR:

```sh
python3 scripts/review-invora-licenses.py --approve CLAIM_ID --shop SHOP_ID --received-utr BANK_UTR --amount 499 --confirm-bank-receipt
```

Approvals are transactional and idempotent. This command records verified receipt; it does not check the bank automatically or move money. It adds one annual license and preserves a license receipt and audit entry. These are separate from the shop's sales, customer payments and LenDen.

Reject an unverified/incorrect claim using `--reject CLAIM_ID --shop SHOP_ID --reason 'Reason for the buyer'`. For an already approved payment, first make and verify any actual refund outside Invora, then use `--mark-refunded CLAIM_ID --shop SHOP_ID --confirm-bank-refund --refund-reference BANK_REF --reason 'Reason'`. The tool never transfers or refunds money itself. A refunded claim cannot be reused to activate access.

## Migration and expiry

The approved policy requires a license for new shops. Existing shops receive **14 days from the first licensing enablement**. Re-running setup preserves the original deadline. After expiry, server financial/stock/customer writes are blocked; existing authorized views, exports, encrypted recovery export and scheduled backups remain available. Saved idempotent command responses can still be recovered without reposting. Shop data is not deleted. There is no device-specific license lock and no customer-debt entry for the software subscription.

The policy is stored in server-only `platformBilling/config`. Tenant entitlement lives in `shops/{shop}/subscriptions/current`. `licenseOrders`, `licensePayments`, `licenseAudit`, `manualLicenseRequests` and subscription records are included in existing encrypted shop backups. The protected global manual-claim index prevents cross-shop UTR reuse. It is operator metadata, not a customer ledger or another primary database. A production restoration must reconcile license evidence/global reference claims with merchant records; tenants cannot self-import a license file or alter expiry.

## Razorpay setup when the merchant account is ready

Create and activate the merchant account, publish the required genuine business/contact/policy details, and generate API keys locally. Never paste secrets, passwords or verification links into chat or client `.env` files. Gateway fees follow the merchant agreement; INR 499 is the customer's license charge, not a guaranteed net payout.

The setup script defaults to a dry run:

```sh
python3 scripts/configure-invora-licensing.py
python3 scripts/configure-invora-licensing.py --status
```

`--enable-qr` applies the already approved recipient/amount/migration policy. It does not enable Razorpay, create gateway secrets, or change IAM. It archives the preceding policy locally with owner-only permissions and uses an update-time precondition to avoid overwriting a concurrent configuration change.

Configuring Razorpay requires explicit approval for runtime `roles/secretmanager.secretAccessor` on **only** `INVORA_RAZORPAY_KEY_SECRET` and `INVORA_RAZORPAY_WEBHOOK_SECRET`. This release does not create or grant them. Once approved, use the hidden Terminal prompts:

```sh
python3 scripts/configure-invora-licensing.py --configure test --test-shop INTERNAL_SHOP_ID --grant-runtime-secret-access
```

After QR licensing is enabled, only that internal shop can open test checkout; other shops keep the real UPI QR option. Register this webhook with the identical locally saved webhook secret:

`https://smartplaza-12656.web.app/api/v1/licensing/webhook`

Subscribe to `payment.captured`, `order.paid`, `payment.refunded`; enable automatic payment capture. Complete an actual sandbox checkout and verify that a signed captured test webhook reaches Invora. The script requires this evidence before accepting live configuration:

```sh
python3 scripts/configure-invora-licensing.py --configure live --grant-runtime-secret-access
```

The key pair is checked against Razorpay before it is stored. Existing QR access policy and grace dates are preserved. Test-mode and real merchant payment acceptance remain prerequisites for claiming end-to-end gateway operation.

## Distribution

This APK is for direct distribution. External license checkout is hidden in Android builds made with `--dart-define=INVORA_DISTRIBUTION=play`. The backend entitlement remains enforced. A Google Play release requires a compliant billing implementation or approved applicable program; this code does not constitute that approval. See [Google Play payments policy](https://support.google.com/googleplay/android-developer/answer/9858738).


## Complimentary access and extra trials

Platform operators can manage verified free-owner emails and individual trial extensions in Firebase or through the access CLI. See [free owner emails and extra trial days](complimentary-access-and-trials.md). These controls never alter customer debt or paid receipts.
