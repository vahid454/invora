import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/records.dart';
import '../domain/gateway.dart';
import '../../inovra/domain/shop_models.dart' show newCommandId;

class Workspace extends ChangeNotifier {
  final RetailGateway api;
  Record business = const Record({}),
      billing = const Record({}),
      license = const Record({});
  List<Record> branches = [],
      states = [],
      categories = [],
      brands = [],
      taxes = [];
  String branchId = '';
  bool loading = true, closed = false;
  String? error;
  int revision = 0, refreshRevision = 0;
  int pendingOwnerReviews = 0;
  String _reviewSignature = '';
  Future<void>? _reviewLoading;
  Future<void> refreshOwnerReviews() async {
    if (closed || loading || error != null || api.user?.owner != true) return;
    if (_reviewLoading != null) return _reviewLoading;
    final request = _loadOwnerReviews();
    _reviewLoading = request;
    try {
      await request;
    } finally {
      if (identical(_reviewLoading, request)) _reviewLoading = null;
    }
  }

  Future<void> _loadOwnerReviews() async {
    try {
      final scope = branchId;
      final row = Record(
        jsonOf(await api.get('/approvals/status', query: query())),
      );
      if (closed || scope != branchId) return;
      final signature =
          '$scope-${row.integer('pending')}-${row.text('latestAtUtc')}';
      if (_reviewSignature != signature) {
        // The initial badge arrives alongside the first page load.
        // Only subsequent changes invalidate already-displayed reviews.
        if (_reviewSignature.isNotEmpty) refreshRevision++;
        _reviewSignature = signature;
        pendingOwnerReviews = row.integer('pending');
        notifyListeners();
      }
    } catch (_) {
      /* Retain the last confirmed count; the review page has retry controls. */
    }
  }

  final DateTime Function() clock;
  DateTime? _lastRevalidation;
  Workspace(this.api, {DateTime Function()? clock})
    : clock = clock ?? DateTime.now;
  void revalidate({bool force = false}) {
    if (closed || loading || error != null) return;
    final now = clock();
    if (!force &&
        _lastRevalidation != null &&
        now.difference(_lastRevalidation!) < const Duration(seconds: 15)) {
      return;
    }
    _lastRevalidation = now;
    refreshRevision++;
    unawaited(refreshLicense());
    notifyListeners();
  }

  RetailUser get user => api.user!;
  bool can(String code) => api.user?.can(code) == true;
  bool get canCollectCustomerDues =>
      user.owner ||
      (user.lendenCollectionEnabled &&
          [
            'lenden.collect',
            'payments.create',
            'customers.view',
            'customers.credit.view',
          ].every(can));
  bool get canFollowUpLenDen =>
      user.owner || (can('customers.manage') && can('customers.credit.view'));
  bool get canCreateLenDen =>
      user.owner ||
      (can('payments.create') &&
          can('customers.view') &&
          (can('lenden.create') || can('sales.create')));
  String get branchName =>
      branches.where((b) => b.id == branchId).firstOrNull?.name ??
      'Select branch';
  Json query([Json extra = const {}]) => {'branchId': branchId, ...extra};
  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final values = jsonOf(await api.get('/workspace/bootstrap'));
      if (closed) return;
      business = Record(jsonOf(values['business']));
      license = Record(jsonOf(values['license']));
      branches = recordsOf(values['branches']);
      billing = Record(jsonOf(values['billing']));
      states = recordsOf(values['states']);
      if (branches.isEmpty) {
        throw const RetailFailure(
          'Your account has no active branch. Ask the owner to enable branch access.',
        );
      }
      if (!branches.any((b) => b.id == branchId)) branchId = branches.first.id;
      _lastRevalidation = clock();
    } catch (e) {
      error = failureMessage(e);
    } finally {
      loading = false;
      if (!closed) notifyListeners();
    }
  }

  void setLicense(Record value) {
    if (closed) return;
    license = value;
    notifyListeners();
  }

  Future<void> refreshLicense() async {
    try {
      final value = Record(jsonOf(await api.get('/licensing/status')));
      if (!closed) setLicense(value);
    } catch (_) {
      /* A failed status refresh never grants access; the server checks each write. */
    }
  }

  Future<void>? _catalogLoading;
  Future<void> catalog({bool force = false}) async {
    if (_catalogLoading != null) {
      if (!force) return _catalogLoading;
      await _catalogLoading;
      return catalog(force: true);
    }
    final request = _loadCatalog(force: force);
    _catalogLoading = request;
    try {
      await request;
    } finally {
      if (identical(_catalogLoading, request)) _catalogLoading = null;
    }
  }

  Future<void> _loadCatalog({bool force = false}) async {
    if (categories.isNotEmpty && taxes.isNotEmpty && !force) return;
    final result = jsonOf(await api.get('/catalog/lookups'));
    if (closed) return;
    categories = recordsOf(result['categories']);
    brands = (result['brands'] as List? ?? [])
        .map((e) => e is String ? Record({'name': e}) : Record(jsonOf(e)))
        .toList();
    taxes = recordsOf(result['taxes']);
    notifyListeners();
  }

  void selectBranch(String id) {
    if (branches.any((b) => b.id == id)) {
      branchId = id;
      changed();
    }
  }

  void changed() {
    revision++;
    if (!closed) notifyListeners();
  }

  Future<Record> detail(
    String path, {
    bool scoped = true,
    Json extra = const {},
  }) async =>
      Record(jsonOf(await api.get(path, query: scoped ? query(extra) : extra)));
  Future<Object?> command(
    String path,
    Json payload, {
    String? key,
    String method = 'POST',
  }) async {
    final result = await api.send(
      path,
      payload,
      key: key ?? newCommandId(),
      method: method,
    );
    changed();
    unawaited(refreshOwnerReviews());
    return result;
  }

  @override
  void dispose() {
    closed = true;
    super.dispose();
  }
}

String failureMessage(Object error) {
  if (error is RetailFailure) {
    return [error.message, ...error.fields.values].join('\n');
  }
  if (error is FormatException) return error.message;
  return 'Could not complete this action. Please retry. If the result is uncertain, check Pending actions before creating another entry.';
}

/// Query generation prevents a slow old search from replacing a newer result.
class ListModel extends ChangeNotifier {
  final Workspace workspace;
  final String path;
  Json filters;
  PageResult data = const PageResult([], 1, 20, 0);
  int page = 1, size = 20, _generation = 0;
  bool loading = true, _closed = false, hasLoaded = false;
  DateTime? lastLoadedAt;
  Future<void> lastLoad = Future.value();
  String? error;
  Timer? _search;
  ListModel(this.workspace, this.path, {this.filters = const {}});
  Future<void> load() => _closed ? Future.value() : lastLoad = _load();
  Future<void> _load() async {
    final generation = ++_generation;
    final requestedPage = page, requestedSize = size;
    loading = true;
    error = null;
    if (!_closed) notifyListeners();
    try {
      final result = await workspace.api.get(
        path,
        query: workspace.query({
          ...filters,
          'page': requestedPage,
          'pageSize': requestedSize,
        }),
      );
      if (_closed || generation != _generation) return;
      final next = PageResult.from(result);
      final lastPage = ((next.total + requestedSize - 1) ~/ requestedSize)
          .clamp(1, 1 << 31);
      if (requestedPage > lastPage) {
        // A payment or status filter may remove the final row on the last page.
        // Stay as close as possible to the current page instead of showing an
        // empty, out-of-range page or returning every edit to page one.
        page = lastPage;
        await _load();
        return;
      }
      data = next;
      hasLoaded = true;
      lastLoadedAt = DateTime.now();
    } catch (e) {
      if (!_closed && generation == _generation) error = failureMessage(e);
    } finally {
      if (!_closed && generation == _generation) {
        loading = false;
        notifyListeners();
      }
    }
  }

  void search(String value) {
    _search?.cancel();
    _search = Timer(const Duration(milliseconds: 300), () {
      setFilter('search', value);
    });
  }

  void setFilter(String key, Object? value) {
    filters = {...filters, key: value};
    page = 1;
    load();
  }

  void paginate(int value) {
    page = value;
    load();
  }

  void pageSize(int value) {
    size = value;
    page = 1;
    load();
  }

  @override
  void dispose() {
    _closed = true;
    _generation++;
    _search?.cancel();
    super.dispose();
  }
}
