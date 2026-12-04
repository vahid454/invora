# Free owner emails and extra trial days

These are platform-operator controls. Shop owners/staff cannot edit them through the app or direct Firestore requests. Paid purchase history and customer/shop money are unchanged.

## Free shop owners — Firebase console

Open the Firebase console for project **smartplaza-12656**, then **Firestore Database → Data**. Open collection `platformBilling`, document `config`.

Add/edit a field named **`freeOwnerEmails`**, type **array**, with one complete email string per entry:

```json
["vahidmansuri702@gmail.com", "vahidmansuri022@gmail.com"]
```

Do not replace the entire config document. Preserve `enabled`, gateway/UPI settings and existing grace dates. The emails use **gmail.com**, not gmail.cm. Matches ignore surrounding whitespace and case; they do not treat wildcards or partial addresses as free access.

The server resolves the active shop owner's Firebase Auth account and requires a verified, enabled email. It does not use the current staff member's email, an editable shop/customer contact email or a client-submitted exemption. The whole shop, including permitted staff, receives the complimentary license; role/branch restrictions still apply. Auth owner lookups can be cached for up to 60 seconds. Allowlist changes themselves are read fresh, so removing an entry stops that exemption on subsequent server requests. Auth lookup failures never grant complimentary access; normal paid/trial/grace access is evaluated independently.

While listed, the app shows **Complimentary / Free**, with no payment requirement. Existing paid dates/receipts remain intact. Removing a free entry falls back to any still-valid paid period, trial or migration grace; it does not delete data or create debt.

An operator CLI makes an audited, concurrency-protected update while preserving the other configuration fields:

```sh
python3 scripts/manage-invora-access.py --free-email vahidmansuri702@gmail.com vahidmansuri022@gmail.com
python3 scripts/manage-invora-access.py --remove-free-email customer@example.com
```

## Give one customer 14 more trial days

The recommended command resolves the **verified shop-owner email**, checks ownership and adds 14 days to the latest of now, the current migration grace deadline, any existing extra trial, or the paid expiry. Thus an expired customer gets 14 days from now, and an active customer does not lose unused time. It does not change the paid expiry or receipt.

```sh
python3 scripts/manage-invora-access.py --trial-email customer@example.com --days 14
```

Use the actual registered owner email. The command prints a request ID. If the result is uncertain, retry using the same ID to avoid adding the days twice:

```sh
python3 scripts/manage-invora-access.py --trial-email customer@example.com --days 14 --request-id THE_SAME_REQUEST_ID
```

A new request ID represents a new grant and adds the days again. Integer grants from 1 to 365 days are supported. Each grant is transactionally recorded in the shop's `licenseAudit` history. Repeated network callbacks/retries with the same ID return the original result.

## Set an exact trial deadline directly in Firebase

1. In Firebase **Authentication → Users**, find the registered owner email and copy its UID.
2. In Firestore, open `profiles/{UID}` and read `shopId`.
3. Open `shops/{shopId}/subscriptions/trial` (create the `trial` document if absent).
4. Set **`enabled`** to boolean **true** and **`trialUntilUtc`** to a future **timestamp**. An ISO UTC string such as `2026-12-31T18:30:00Z` is also supported.
5. Refresh **Workspace → License & renewal**. The app shows **Extended trial access** and the deadline.

Choose a deadline later than the current access deadline if extending it manually. The CLI is safer for “14 more days” because it performs this arithmetic and adds an audit entry. Console changes do not use the CLI's application audit entry. Do not edit `subscriptions/current.expiresAtUtc` to give a trial; that document records the paid period.

To stop a separately granted trial, set `subscriptions/trial.enabled` to **false**; keep the record/history. This leaves any valid paid license, complimentary owner exemption or migration grace intact. It does not delete shop records. Customer/staff permissions remain enforced during trials. Trial records and grant audits are included in existing encrypted shop backups.

No extra trial is granted automatically merely because someone asks; the platform operator chooses the customer and days. The two named free owner emails are complimentary independently of trial dates.


Read a registered owner's current license state without changing access:

```sh
python3 scripts/manage-invora-access.py --status-email vahidmansuri022@gmail.com
```

The operator tools reuse the existing short-lived Firebase CLI OAuth session in memory. They do not create a service-account key or write an access token to a file.
