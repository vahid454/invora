import 'package:material_ui/material_ui.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'firebase_options.dart';

import 'retail/retail_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    if(kIsWeb) await FirebaseAuth.instance.setPersistence(Persistence.SESSION);
  } catch (_) {
    // Keep the sign-in/help/demo surface available if device services fail.
    // No financial operation falls back to demo or a different database.
  }
  runApp(const RetailApp());
}
