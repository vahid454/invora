import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:crypto/crypto.dart';

import '../domain/gateway.dart';
import '../domain/records.dart';
import 'token_vault.dart';
import '../application/form_draft.dart';

Object? _copyResponse(Object? value) => switch (value) {
  Map<String, dynamic> fields => fields.map(
    (key, entry) => MapEntry(key, _copyResponse(entry)),
  ),
  List<dynamic> items => items.map(_copyResponse).toList(),
  _ => value,
};

/// Native bearer sessions. Never writes tokens, passwords or customer data to
/// plain preferences. Monetary requests use the API's decimal-string contract.
class ApiGateway implements RetailGateway, DraftGateway {
  @override
  final Uri endpoint;
  final http.Client client;
  final TokenVault vault;
  final Duration timeout;
  final bool allowTestHttp;
  void Function()? onSessionExpired;

  /// Firebase sessions supply fresh SDK-managed ID tokens. Neither a token nor
  /// a customer-facing server URL is copied into preferences.
  Future<String?> Function(bool forceRefresh)? externalToken;
  void acceptExternalUser(RetailUser value) {
    invalidateReads();
    _user = value;
  }

  String? _access;
  RetailUser? _user;
  Future<bool>? _refreshing;
  Future<void> _queueLock = Future.value();
  final _reads = <String, Future<Object?>>{};
  int _readEpoch = 0;
  void invalidateReads() {
    _readEpoch++;
    _reads.clear();
  }

  ApiGateway({
    required this.endpoint,
    required this.vault,
    http.Client? client,
    this.timeout = const Duration(seconds: 30),
    this.allowTestHttp = false,
  }) : client = client ?? http.Client() {
    if ((!allowTestHttp && endpoint.scheme != 'https') ||
        endpoint.host.isEmpty ||
        endpoint.userInfo.isNotEmpty ||
        endpoint.hasQuery ||
        endpoint.hasFragment) {
      throw const FormatException(
        'Use the HTTPS shop address supplied by Invora.',
      );
    }
    if (!allowTestHttp &&
        (endpoint.host == 'localhost' ||
            endpoint.host == '127.0.0.1' ||
            endpoint.host == '::1')) {
      throw const FormatException(
        'A phone needs the hosted HTTPS shop address, not localhost.',
      );
    }
  }
  String get _scope => sha256
      .convert(
        utf8.encode(
          '${endpoint.origin}${endpoint.path.replaceFirst(RegExp(r"/$"), "")}',
        ),
      )
      .toString();
  String get _refreshKey => '$_scope.refresh';
  String get _pendingKey => '$_scope.pending.${_user?.id ?? ''}';
  @override
  bool get isDemo => false;
  @override
  RetailUser? get user => _user;
  Uri uri(String path, Json query) {
    if (!path.startsWith('/') || path.contains('://') || path.contains('..')) {
      throw const FormatException('Invalid API route.');
    }
    return endpoint.replace(
      path: '${endpoint.path.replaceFirst(RegExp(r'/$'), '')}/api/v1$path',
      queryParameters: {
        for (final e in query.entries)
          if (e.value != null && e.value.toString().isNotEmpty)
            e.key: e.value.toString(),
      },
    );
  }

  Future<http.Response> _raw(
    String method,
    String path, {
    Json query = const {},
    Json? body,
    bool authenticated = true,
    String? key,
  }) async {
    final request = http.Request(method, uri(path, query));
    request.headers.addAll({
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    });
    final token = authenticated && externalToken != null
        ? await externalToken!(false)
        : _access;
    if (authenticated && token != null) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    if (key != null) request.headers['Idempotency-Key'] = key;
    if (body != null) request.body = jsonEncode(body);
    // A financial POST is never automatically retried after a timeout. The
    // encrypted pending command is retried only with the same body and key.
    return http.Response.fromStream(await client.send(request).timeout(timeout))
        .timeout(timeout);
  }

  Future<void> _accept(http.Response response) async {
    invalidateReads();
    final data = jsonOf(_decode(response));
    if (data['refreshToken'] is! String ||
        data['accessToken'] is! String ||
        data['user'] is! Map) {
      throw const RetailFailure('The shop returned an invalid session.');
    }
    await vault.write(_refreshKey, data['refreshToken'] as String);
    _access = data['accessToken'] as String;
    _user = RetailUser.from(jsonOf(data['user']));
  }

  Object? _decode(http.Response r) {
    Object? body;
    try {
      body = r.bodyBytes.isEmpty ? null : jsonDecode(utf8.decode(r.bodyBytes));
    } on FormatException {
      if (r.statusCode >= 200 && r.statusCode < 300) {
        throw const RetailFailure('The shop response could not be read.');
      }
    }
    if (r.statusCode >= 200 && r.statusCode < 300) return body;
    final p = jsonOf(body);
    final fields = <String, String>{};
    for (final e in jsonOf(p['errors']).entries) {
      fields[e.key] = e.value is List
          ? (e.value as List).join(' ')
          : e.value.toString();
    }
    throw RetailFailure(
      p['detail']?.toString() ??
          p['title']?.toString() ??
          (r.statusCode == 401
              ? 'Your session expired. Please sign in again.'
              : r.statusCode == 403
              ? 'Your role does not allow this action.'
              : 'The shop could not complete this request.'),
      status: r.statusCode,
      fields: fields,
    );
  }

  @override
  Future<void> login(String login, String password) async {
    try {
      await _accept(
        await _raw(
          'POST',
          '/auth/mobile/login',
          body: {'login': login.trim(), 'password': password},
          authenticated: false,
        ),
      );
    } on TimeoutException {
      throw const RetailFailure(
        'Connection timed out. Check your internet and shop address.',
      );
    } on http.ClientException {
      throw const RetailFailure(
        'Cannot reach your shop. Check your internet connection.',
      );
    }
  }

  Future<bool> _refresh() => _refreshing ??= (() async {
    try {
      final token = await vault.read(_refreshKey);
      if (token == null) return false;
      await _accept(
        await _raw(
          'POST',
          '/auth/mobile/refresh',
          body: {'refreshToken': token},
          authenticated: false,
        ),
      );
      return true;
    } on RetailFailure catch (e) {
      if (e.status == 401) {
        _access = null;
        _user = null;
        await vault.remove(_refreshKey);
        onSessionExpired?.call();
      }
      rethrow;
    } finally {
      _refreshing = null;
    }
  })();
  @override
  Future<bool> restore() async {
    try {
      return await _refresh();
    } on RetailFailure catch (e) {
      if (e.status == 401) return false;
      rethrow;
    } on TimeoutException {
      throw const RetailFailure(
        'Could not reconnect. Your session and queued records are retained.',
      );
    } on http.ClientException {
      throw const RetailFailure('No connection. Reconnect to open your shop.');
    }
  }

  Future<http.Response> _authorized(
    String method,
    String path, {
    Json query = const {},
    Json? body,
    String? key,
  }) async {
    if (externalToken != null) {
      var response = await _raw(
        method,
        path,
        query: query,
        body: body,
        key: key,
      );
      if (response.statusCode == 401) {
        await externalToken!(true);
        response = await _raw(method, path, query: query, body: body, key: key);
        if (response.statusCode == 401) onSessionExpired?.call();
      }
      return response;
    }
    final sentWith = _access;
    var response = await _raw(method, path, query: query, body: body, key: key);
    if (response.statusCode == 401 &&
        ((sentWith != _access && _access != null) || await _refresh())) {
      response = await _raw(method, path, query: query, body: body, key: key);
    }
    return response;
  }

  @override
  Future<Object?> get(String path, {Json query = const {}}) async {
    final entries =
        query.entries
            .where((e) => e.value != null && e.value.toString().isNotEmpty)
            .toList()
          ..sort((a, b) => a.key.compareTo(b.key));
    final readKey = jsonEncode([
      _user?.id,
      _readEpoch,
      path,
      {for (final e in entries) e.key: e.value.toString()},
    ]);
    var request = _reads[readKey];
    if (request == null) {
      request = _get(path, query);
      _reads[readKey] = request;
    }
    try {
      final value = await request;
      return _copyResponse(value);
    } finally {
      if (identical(_reads[readKey], request)) _reads.remove(readKey);
    }
  }

  Future<Object?> _get(String path, Json query) async {
    try {
      return _decode(await _authorized('GET', path, query: query));
    } on TimeoutException {
      throw const RetailFailure('The shop is taking too long. Please retry.');
    } on http.ClientException {
      throw const RetailFailure(
        'No connection. Reconnect to refresh these records.',
      );
    }
  }

  @override
  Future<Object?> preview(String path, Json body) async {
    try {
      return _decode(await _authorized('POST', path, body: body));
    } on TimeoutException {
      throw const RetailFailure(
        'Could not calculate this quote. Reconnect and review again; no transaction was posted.',
      );
    } on http.ClientException {
      throw const RetailFailure(
        'No connection. Reconnect to calculate the server quote.',
      );
    }
  }

  Future<T> _locked<T>(Future<T> Function() action) {
    final result = Completer<T>();
    _queueLock = _queueLock.catchError((Object _) {}).then((_) async {
      try {
        result.complete(await action());
      } catch (e, s) {
        result.completeError(e, s);
      }
    });
    return result.future;
  }

  Future<void> _savePending(Json command) => _locked(() async {
    final rows = await pending();
    final previous = rows.where((r) => r['id'] == command['id']).firstOrNull;
    if (previous != null &&
        (previous['payload'] != command['payload'] ||
            previous['path'] != command['path'] ||
            previous['method'] != command['method'])) {
      throw const RetailFailure(
        'This request has an unresolved result. Retry its original values from Pending actions before creating another entry.',
      );
    }
    await vault.write(
      _pendingKey,
      jsonEncode([...rows.where((r) => r['id'] != command['id']), command]),
    );
  });
  Future<void> _removePending(String id) => _locked(() async {
    final rows = await pending();
    await vault.write(
      _pendingKey,
      jsonEncode(rows.where((r) => r['id'] != id).toList()),
    );
  });
  @override
  Future<List<Json>> pending() async {
    final text = await vault.read(_pendingKey);
    return text == null ? [] : (jsonDecode(text) as List).map(jsonOf).toList();
  }

  @override
  Future<Object?> send(
    String path,
    Json body, {
    String method = 'POST',
    required String key,
  }) async {
    if (_user == null) {
      throw const RetailFailure('Please sign in before recording this action.');
    }
    if (path == '/auth/change-password') {
      return _decode(await _authorized(method, path, body: body));
    }
    invalidateReads();
    await _savePending({
      'id': key,
      'path': path,
      'method': method,
      'payload': jsonEncode(body),
      'created': DateTime.now().toUtc().toIso8601String(),
    });
    try {
      final response = await _authorized(method, path, body: body, key: key);
      if (response.statusCode >= 500) {
        throw const RetailFailure(
          'The result is not confirmed. Use Pending actions to retry this exact request.',
          uncertain: true,
        );
      }
      final result = _decode(response);
      await _removePending(key);
      invalidateReads();
      return result;
    } on RetailFailure catch (e) {
      if (!e.uncertain && e.status >= 400 && e.status < 500) {
        await _removePending(key);
      }
      rethrow;
    } on TimeoutException {
      throw const RetailFailure(
        'Connection interrupted. The result may already be saved. Retry from Pending actions; do not create a second entry.',
        uncertain: true,
      );
    } on http.ClientException {
      throw const RetailFailure(
        'Connection interrupted. Your exact request is retained in Pending actions for a safe retry.',
        uncertain: true,
      );
    }
  }

  @override
  Future<Object?> retryPending(String id) async {
    final row = (await pending()).where((r) => r['id'] == id).firstOrNull;
    if (row == null) {
      throw const RetailFailure('This pending action was already resolved.');
    }
    return send(
      row['path'] as String,
      jsonOf(jsonDecode(row['payload'] as String)),
      method: row['method'] as String,
      key: id,
    );
  }

  @override
  Future<Uint8List> file(String path, {Json query = const {}}) async {
    final response = await _authorized('GET', path, query: query);
    if (response.statusCode != 200) _decode(response);
    return response.bodyBytes;
  }

  @override
  String get draftOwner => _user?.id ?? '';
  String draftKey(String key) {
    if (_user == null) {
      throw const RetailFailure('Sign in before opening drafts.');
    }
    return '$_scope.drafts.${_user!.id}.$key';
  }

  @override
  Future<Json?> loadDraft(String key) async {
    final value = await vault.read(draftKey(key));
    return value == null ? null : jsonOf(jsonDecode(value));
  }

  @override
  Future<void> saveDraft(String key, Json value) async {
    final encoded = jsonEncode(value);
    if (utf8.encode(encoded).length > 192 * 1024) {
      throw const RetailFailure('Draft exceeds device recovery limit.');
    }
    await vault.write(draftKey(key), encoded);
  }

  @override
  Future<void> clearDraft(String key) => vault.remove(draftKey(key));

  @override
  Future<void> logout() async {
    invalidateReads();
    final token = await vault.read(_refreshKey);
    if (token != null) {
      final r = await _raw(
        'POST',
        '/auth/mobile/logout',
        body: {'refreshToken': token},
        authenticated: false,
      );
      if (r.statusCode != 401) _decode(r);
    }
    await vault.remove(_refreshKey);
    _access = null;
    _user = null;
  }

  @override
  void dispose() {
    invalidateReads();
    client.close();
  }
}
