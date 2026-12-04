# Invora phone and web

This is the current Flutter application. Android and the responsive browser workspace share the same screens and Firebase shop account. The former Expo apps and Angular/PostgreSQL shop are retained as legacy source; they are not this app's entry point.

Use email/password sign-in, verified shop registration and owner-controlled staff accounts. Customers never enter a shop-server URL or install Docker. Firebase Auth manages passwords; trusted Cloud Functions in `../invora-cloud` post stock, GST, money and the unified customer ledger to Firestore.

```sh
flutter pub get --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --release --no-pub
flutter build web --release --no-pub
```

Use the Flutter/Dart version required by `pubspec.yaml`. Android release signing uses the private, ignored `android/key.properties`; no debug-signing fallback is allowed. The Android package stays `com.example.smart_plaza` to update existing Flutter installs; the visible name is **Invora**. The retired Expo package is a different app.

Deployment, recovery and operating limits: [Firebase SaaS runbook](../docs/firebase-saas.md). Support: vahidmansuri702@gmail.com.
