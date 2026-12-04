# Invora mobile · 1.1

Android and iPhone companion for the same Invora shop server, PostgreSQL database and customer ledger.

## The Expo demo on the phone

The original APK was built from the separate `invora/` starter folder. The real application is in **`invora-mobile/`**.

This project now uses the original EAS project ID (`d7d68458-f110-49a0-8c76-31f806d56a74`) and Android application ID (`com.vahidmansuri702.invora`). The old folder refuses to build, and this app verifies the real screens before a build starts. Retain the existing EAS Android signing key so the new APK can upgrade the old installation.

## Build the corrected Android APK

From the repository root:

```bash
cd invora-mobile
npm ci
npx eas-cli@latest login
npm run build:android -- --clear-cache
```

Or double-click `Build-Invora-Android.command` on Mac / `Build-Invora-Android.cmd` on Windows. If using the script, Node.js and the installed mobile dependencies must already be available.

The `preview` profile creates a signed APK with a higher version code. Install it from the EAS download link. **Building from the retired `invora/` folder is blocked.**

The shop address can be entered on the phone before sign-in, so an API URL does not need to be hardcoded into the APK. For a preconfigured shop, set `EXPO_PUBLIC_INVORA_API_URL` in the EAS preview or production environment. It is a public URL, never a database or Backblaze credential.

For iOS internal distribution:

```bash
npm run build:ios
```

Register the test iPhones with EAS and use your Apple Developer account when prompted. App Store / Google Play release packages use:

```bash
npx eas-cli@latest build --platform all --profile production
```

These commands upload the mobile source to your Expo project. They do not upload shop database records or server secrets.

## Update the server too

The mobile app requires the API changes from this repository. Deploy those changes before signing into the new APK. For the existing Docker deployment, from the repository root:

```bash
docker compose up -d --build api
```

There are no destructive database operations in this update. Database migrations are not required for these mobile endpoints.

Serve the shop's web/API gateway over HTTPS. The installed app connects to that gateway with the same owner/staff login. A phone's `localhost` is the phone itself; it cannot address the shop computer. The default Docker port binds to loopback, so remote phones require a properly configured HTTPS gateway or private network access. Use a real reachable address; `https://shop.example.com` is only an example.

For the existing local Docker installation, use [private phone access](../docs/phone-access.md).
Double-click `Configure-Invora-Phone.command` on Mac or `Configure-Invora-Phone.cmd`
on Windows to start the optional Tailscale HTTPS gateway and complete account sign-in.
The phone must also have Tailscale connected to the same private network.

## Included workflows

- Five clear tabs: Today, Sell, Stock, LenDen and More.
- Phone/device billing plus quantity accessories; inline customer creation; two contact numbers and address; barcode/QR scanning; GST-aware server quote; checkout discounts; split cash/UPI/card receipts; BAJAJ, HDBS, TVS, DMI, HomeCredit and Chola finance tagging.
- Separate agreed customer down payment and finance amount. Paid money and checkout discounts are deducted before the remaining customer balance enters LenDen.
- Invoice date/provider/customer filters; invoice PDF sharing and direct printing; partial/full item returns with the actual refund method. A selected refund, stock changes and credit note post in one server transaction.
- A shared receiving form for existing inventory and supplier purchases; individual phone IMEI/serial, RAM, ROM and colour rows; removal of accidental rows; quantity stock; product editing; audited device corrections; QR sticker sharing; supplier bills, payments and returns.
- One customer LenDen balance; original date, search/date filters, sorting, 20/50/100 page sizes, totals over all matching accounts, old dues, give/receive, promises, notes, running ledger statements, A4 collection sheets and CSV exports.
- Reminders include the shop name and phone and open WhatsApp for staff review. The server blocks reminder generation for internally flagged customers. Flag changes retain all money history.
- Customer/supplier contacts, expenses and corrections, branch transfers with physical receipt confirmation, sales/GST/stock reports, staff role templates, shop/GST/bank settings, branches and audit events.
- Protected routes, secure native token storage, rotating refresh credentials, rate-limited native authentication, optional biometric app lock, offline indication, request timeouts and retry-safe mutation keys.

## Data and financial safeguards

The phone does not hold a second financial database. PostgreSQL on the shop server remains the source of truth. Daily local and Backblaze recovery run on the server/shop computer under its existing backup policy. Changing phones does not delete server records.

Only sessions, the shop address, branch selection and pending-operation retry keys are stored in native secure storage. Browser previews keep sessions in memory. A temporary exported PDF/CSV is written to the app cache for the system share/print dialog; any copy deliberately shared or saved outside the app follows the destination app's storage policy.

The sale basket is an in-memory draft. Posted documents, draft invoices saved on the server and audited financial history survive device changes. The app records money only after the server acknowledges a successful operation. It does not queue offline financial writes or send WhatsApp messages automatically.

## Run and verify

```bash
npm run start
npm run typecheck
npm run lint
npm test
npx expo export --platform all
```

Browser smoke tests use synthetic API fixtures and never call your live shop:

```bash
EXPO_PUBLIC_INVORA_API_URL=https://mobile-test.invora.invalid npx expo start --web --port 8093
# In a second terminal:
npx playwright install chromium
npx playwright test
```

Keep real camera scans, biometric unlock, Bluetooth/printer behaviour, and installation/update checks on Android and iPhone in the release acceptance checklist; browser checks and native bundle compilation do not exercise device hardware.
