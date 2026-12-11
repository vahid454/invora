import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/domain/gateway.dart';
import 'package:smart_plaza/retail/domain/records.dart';
import 'package:smart_plaza/retail/features/inventory.dart';
import 'package:smart_plaza/retail/features/add_item.dart';
import 'package:smart_plaza/retail/presentation/async_views.dart';
import 'package:smart_plaza/retail/presentation/design.dart';

class LifecycleGateway extends DemoGateway {
  final calls = <String>[];
  final requests = <Completer<Object?>>[];
  bool catalogFails = false;
  @override
  Future<Object?> get(String path, {Json query = const {}}) {
    calls.add(path);
    if (path.startsWith('/test/')) {
      final request = Completer<Object?>();
      requests.add(request);
      return request.future;
    }
    if (path == '/catalog/lookups' && catalogFails) {
      throw const RetailFailure('Catalog unavailable for test');
    }
    return super.get(path, query: query);
  }
}

Object rows(String name) => {
  'items': [
    {'id': name, 'name': name},
  ],
  'totalItems': 1,
};

Widget records(Workspace w, String path) => MaterialApp(
  theme: Pro.theme,
  home: Scaffold(
    body: PagedRecords(
      key: const ValueKey('shared-record-screen'),
      workspace: w,
      path: path,
      row: (c, r, reload) => Text(r.name),
    ),
  ),
);

void main() {
  testWidgets(
    'changing a list endpoint drops late results from the old screen',
    (t) async {
      final api = LifecycleGateway(), w = Workspace(api);
      await w.load();
      addTearDown(w.dispose);
      await t.pumpWidget(records(w, '/test/old'));
      await t.pump();
      await t.pumpWidget(records(w, '/test/new'));
      await t.pump();
      expect(api.calls.where((p) => p.startsWith('/test/')), [
        '/test/old',
        '/test/new',
      ]);
      api.requests[1].complete(rows('New screen record'));
      await t.pumpAndSettle();
      api.requests[0].complete(rows('Old screen record'));
      await t.pumpAndSettle();
      expect(find.text('New screen record'), findsOneWidget);
      expect(find.text('Old screen record'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('switching workspaces removes the old list and its listener', (
    t,
  ) async {
    final first = LifecycleGateway(), second = LifecycleGateway();
    final a = Workspace(first), b = Workspace(second);
    await a.load();
    await b.load();
    addTearDown(a.dispose);
    addTearDown(b.dispose);
    await t.pumpWidget(records(a, '/test/records'));
    await t.pump();
    first.requests.single.complete(rows('Previous shop'));
    await t.pumpAndSettle();
    await t.pumpWidget(records(b, '/test/records'));
    await t.pump();
    expect(find.text('Previous shop'), findsNothing);
    second.requests.single.complete(rows('Current shop'));
    await t.pumpAndSettle();
    a.changed();
    await t.pumpAndSettle();
    expect(first.requests, hasLength(1));
    expect(second.requests, hasLength(1));
    expect(find.text('Current shop'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('synchronous page-load errors show a retryable error screen', (
    t,
  ) async {
    var attempts = 0;
    await t.pumpWidget(
      MaterialApp(
        theme: Pro.theme,
        home: Scaffold(
          body: ResourceView(
            load: () {
              if (++attempts == 1) {
                throw const RetailFailure('Test connection interrupted');
              }
              return Future.value('Recovered screen');
            },
            builder: (c, value, reload) => Text('$value'),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Test connection interrupted'), findsOneWidget);
    await t.tap(find.text('Try again'));
    await t.pumpAndSettle();
    expect(find.text('Recovered screen'), findsOneWidget);
    expect(attempts, 2);
    expect(t.takeException(), isNull);
  });

  testWidgets('late child-route refresh cannot update a disposed resource', (
    t,
  ) async {
    late VoidCallback refresh;
    var loads = 0;
    await t.pumpWidget(
      MaterialApp(
        home: ResourceView(
          load: () async => ++loads,
          builder: (c, value, reload) {
            refresh = reload;
            return Text('$value');
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.pumpWidget(const SizedBox());
    refresh();
    await t.pumpAndSettle();
    expect(loads, 1);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'stock catalog failure leaves stock usable and filters retryable',
    (t) async {
      final api = LifecycleGateway()..catalogFails = true;
      final w = Workspace(api);
      await w.load();
      addTearDown(w.dispose);
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: InventoryPage(w: w),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Filters'));
      await t.pumpAndSettle();
      expect(find.text('Catalog unavailable for test'), findsOneWidget);
      expect(find.text('Filter inventory'), findsNothing);
      expect(t.takeException(), isNull);
      api.catalogFails = false;
      await t.tap(find.byTooltip('Filters'));
      await t.pumpAndSettle();
      expect(find.text('Filter inventory'), findsOneWidget);
      await t.tap(find.text('Apply filters'));
      await t.pumpAndSettle();
      expect(find.text('Filter inventory'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'opening item form can recover a catalog failure without reopening',
    (t) async {
      final api = LifecycleGateway()..catalogFails = true;
      final w = Workspace(api);
      await w.load();
      addTearDown(w.dispose);
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: AddItemPage(w: w),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Catalog unavailable for test'), findsOneWidget);
      expect(
        t
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Add item to stock'),
            )
            .onPressed,
        isNull,
      );
      api.catalogFails = false;
      await t.tap(find.text('Retry loading item form'));
      await t.pumpAndSettle();
      expect(find.text('Catalog unavailable for test'), findsNothing);
      expect(find.text('Scan full box label · fill details'), findsOneWidget);
      expect(
        t
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Add item to stock'),
            )
            .onPressed,
        isNotNull,
      );
      expect(api.products, hasLength(2));
      expect(api.units, hasLength(1));
      expect(t.takeException(), isNull);
    },
  );
}
