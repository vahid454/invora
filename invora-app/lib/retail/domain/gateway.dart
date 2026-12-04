import 'dart:typed_data';

import 'records.dart';

abstract interface class RetailGateway {
  bool get isDemo;
  Uri? get endpoint;
  RetailUser? get user;
  Future<bool> restore();
  Future<void> login(String login, String password);
  Future<void> logout();
  Future<Object?> get(String path, {Json query = const {}});
  Future<Object?> preview(String path, Json body);
  Future<Object?> send(
    String path,
    Json body, {
    String method = 'POST',
    required String key,
  });
  Future<Uint8List> file(String path, {Json query = const {}});
  Future<List<Json>> pending();
  Future<Object?> retryPending(String id);
  void dispose();
}

class RetailFailure implements Exception {
  final String message;
  final int status;
  final Map<String, String> fields;
  final bool uncertain;
  const RetailFailure(
    this.message, {
    this.status = 0,
    this.fields = const {},
    this.uncertain = false,
  });
  @override
  String toString() => message;
}
