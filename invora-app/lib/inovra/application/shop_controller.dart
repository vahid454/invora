import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/shop_models.dart';
import '../domain/shop_repository.dart';

class ShopController extends ChangeNotifier {
  final ShopRepository repository;
  ShopIdentity? identity;
  ShopData data = const ShopData();
  String? error;
  bool loading = true, saving = false;
  StreamSubscription<ShopData>? _subscription;
  bool _closed = false;
  ShopController(this.repository);
  Future<void> start() async {
    loading = true;
    error = null;
    notifyListeners();
    await _subscription?.cancel();
    try {
      final profile = await repository.identity();
      if (_closed) return;
      identity = profile;
      _subscription = repository.watch().listen(
        (value) {
          if (_closed) return;
          data = value;
          loading = false;
          error = null;
          notifyListeners();
        },
        onError: (Object e) {
          if (_closed) return;
          loading = false;
          error = friendlyError(e);
          notifyListeners();
        },
      );
    } catch (e) {
      if (_closed) return;
      loading = false;
      error = friendlyError(e);
      notifyListeners();
    }
  }

  Future<bool> save(Future<void> Function() command) async {
    if (saving) return false;
    saving = true;
    error = null;
    notifyListeners();
    try {
      await command();
      return true;
    } catch (e) {
      error = friendlyError(e);
      return false;
    } finally {
      saving = false;
      if (!_closed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _closed = true;
    _subscription?.cancel();
    repository.dispose();
    super.dispose();
  }
}

String friendlyError(Object error) {
  if (error is FormatException) return error.message;
  final text = error.toString();
  if (text.contains('permission-denied')) {
    return 'Your account cannot access these records. Ask the shop owner to check access.';
  }
  if (text.contains('unavailable') || text.contains('network')) {
    return 'Could not reach the cloud. Check your connection and try again.';
  }
  if (error is StateError) return error.message;
  return 'This could not be completed. Your saved records are unchanged. Please try again.';
}
