import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_plaza/retail/data/api_gateway.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/domain/records.dart';
import 'package:smart_plaza/retail/presentation/design.dart';
import 'package:smart_plaza/retail/retail_app.dart';

import 'api_gateway_test.dart' show MemoryVault, session;

class TabSpy extends DemoGateway {
  final calls = <String>[];
  @override
  Future<Object?> get(String path, {Json query = const {}}) {
    calls.add(path);
    return super.get(path, query: query);
  }
}

void main() {
  test('identical simultaneous reads share one request but never retain a stale result', () async {
    final response = Completer<http.Response>();
    var reads = 0;
    final api = ApiGateway(
      endpoint: Uri.parse('https://shop.example'),
      vault: MemoryVault(),
      client: MockClient((r) async {
        if (r.method == 'GET') {
          reads++;
          return response.future;
        }
        return session();
      }),
    );
    await api.login('owner', 'pw');
    final a = api.get('/products', query: {'page': 1, 'branchId': 'main'}),
        b = api.get('/products', query: {'branchId': 'main', 'page': '1'});
    await Future<void>.delayed(Duration.zero);
    expect(reads, 1);
    response.complete(
      http.Response(
        jsonEncode({
          'items': [
            {'name': 'Phone'},
          ],
        }),
        200,
      ),
    );
    final values = await Future.wait([a, b]);
    (values.first as Map)['items'][0]['name'] = 'Changed locally';
    expect((values.last as Map)['items'][0]['name'], 'Phone');
    await api.get('/products', query: {'page': 1, 'branchId': 'main'});
    expect(reads, 2);
    api.dispose();
  });
  test('failed reads can retry and a write separates subsequent reads from an older in-flight request', () async {
    var reads = 0, fail = true;
    final pending = Completer<http.Response>();
    final api = ApiGateway(
      endpoint: Uri.parse('https://shop.example'),
      vault: MemoryVault(),
      client: MockClient((r) async {
        if (r.url.path.endsWith('/login')) return session();
        if (r.method != 'GET') return http.Response('"saved"', 200);
        reads++;
        if (fail) throw http.ClientException('offline');
        return pending.future;
      }),
    );
    await api.login('owner', 'pw');
    await expectLater(api.get('/products'), throwsException);
    fail = false;
    final old = api.get('/products');
    await Future<void>.delayed(Duration.zero);
    await api.send('/products', {'name': 'New'}, key: 'stable-write');
    final fresh = api.get('/products');
    await Future<void>.delayed(Duration.zero);
    expect(reads, 3);
    pending.complete(http.Response('[]', 200));
    await Future.wait([old, fresh]);
    api.dispose();
  });
  test('parallel catalog callers issue only one set of lookups', () async {
    final api = TabSpy(), w = Workspace(api);
    await w.load();
    await Future.wait([w.catalog(), w.catalog(), w.catalog()]);
    for (final path in ['/categories', '/brands', '/tax-rates']) {
      expect(api.calls.where((p) => p == path).length, 1);
    }
    w.dispose();
  });
  testWidgets(
    'tabs load lazily and reopening Stock preserves its loaded records',
    (t) async {
      final api = TabSpy(), w = Workspace(api);
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: ShopShell(w: w, onLogout: () async {}),
        ),
      );
      await t.pumpAndSettle();
      expect(api.calls.where((p) => p == '/inventory/groups'), isEmpty);
      await t.tap(find.text('Stock').last);
      await t.pumpAndSettle();
      final count = api.calls.where((p) => p == '/inventory/groups').length;
      expect(count, 1);
      await t.tap(find.text('Workspace').last);
      await t.pumpAndSettle();
      await t.tap(find.text('Stock').last);
      await t.pumpAndSettle();
      expect(api.calls.where((p) => p == '/inventory/groups').length, count);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'switching tabs dismisses the keyboard while preserving ledger search',
    (t) async {
      final w = Workspace(DemoGateway());
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: ShopShell(w: w, onLogout: () async {}),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('LenDen').last);
      await t.pumpAndSettle();
      final search = find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.labelText ==
                'Search name, phone, notes or entry ID',
      );
      await t.tap(search);
      await t.enterText(search, 'Bahadur');
      await t.pumpAndSettle();
      expect(t.testTextInput.isVisible, true);
      await t.tap(find.text('Workspace').last);
      await t.pumpAndSettle();
      expect(t.testTextInput.isVisible, false);
      await t.tap(find.text('LenDen').last);
      await t.pumpAndSettle();
      expect(t.widget<TextField>(search).controller?.text, 'Bahadur');
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets('retained lists revalidate after 15 seconds and on resume', (
    t,
  ) async {
    var now = DateTime(2026, 11, 30, 10);
    final api = TabSpy(), w = Workspace(api, clock: () => now);
    await t.pumpWidget(
      MaterialApp(
        theme: Pro.theme,
        home: ShopShell(w: w, onLogout: () async {}),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Stock').last);
    await t.pumpAndSettle();
    expect(api.calls.where((p) => p == '/inventory/groups').length, 1);
    await t.tap(find.text('Workspace').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Stock').last);
    await t.pumpAndSettle();
    expect(api.calls.where((p) => p == '/inventory/groups').length, 1);
    now = now.add(const Duration(seconds: 16));
    await t.tap(find.text('Workspace').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Stock').last);
    await t.pumpAndSettle();
    expect(api.calls.where((p) => p == '/inventory/groups').length, 2);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(api.calls.where((p) => p == '/inventory/groups').length, 3);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
}
