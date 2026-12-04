import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class TokenVault {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> remove(String key);
}

class DeviceVault implements TokenVault {
  final FlutterSecureStorage storage;
  const DeviceVault({this.storage = const FlutterSecureStorage()});
  @override
  Future<String?> read(String key) => storage.read(key: 'inovra.v2.$key');
  @override
  Future<void> write(String key, String value) =>
      storage.write(key: 'inovra.v2.$key', value: value);
  @override
  Future<void> remove(String key) => storage.delete(key: 'inovra.v2.$key');
}
