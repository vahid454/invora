import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/records.dart';

abstract final class DeviceContacts {
  static bool get available =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static const channel = MethodChannel('com.invora/customer_contacts');
  static Future<List<Json>> read() async {
    if (!available) {
      throw const FormatException('Import a CSV or vCard file on this device.');
    }
    try {
      final rows = await channel.invokeMethod<List<dynamic>>('readContacts');
      return (rows ?? []).map((v) => jsonOf(v)).toList();
    } on PlatformException catch (e) {
      throw FormatException(
        e.message ?? 'Contacts could not be read. You can import a CSV or vCard instead.',
      );
    }
  }
}
