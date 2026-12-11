import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/domain/records.dart';
import 'package:smart_plaza/retail/domain/gateway.dart';
import 'package:smart_plaza/retail/features/ledger.dart';
import 'package:smart_plaza/retail/presentation/async_views.dart';
import 'package:smart_plaza/retail/presentation/design.dart';

class ListSpy extends DemoGateway {
  final calls = <({String path, Json query})>[];
  final requests = <Completer<Object?>>[];
  @override
  Future<Object?> get(String path, {Json query = const {}}) {
    calls.add((path: path, query: Map.of(query)));
    if (path == '/test-records') {
      final c = Completer<Object?>();
      requests.add(c);
      return c.future;
    }
    return super.get(path, query: query);
  }
}

void main() {
  testWidgets(
    'lists wait for real totals, block stale actions after refresh failure and recover explicitly',
    (t) async {
      final api = ListSpy(), w = Workspace(api);
      await w.load();
      var taps = 0;
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: Scaffold(
            body: PagedRecords(
              workspace: w,
              path: '/test-records',
              row: (c, r, reload) =>
                  TextButton(onPressed: () => taps++, child: Text(r.name)),
            ),
          ),
        ),
      );
      await t.pump();
      expect(find.text('Loading records…'), findsOneWidget);
      expect(find.text('0 records'), findsNothing);
      api.requests[0].complete({
        'items': [
          {'id': 'a', 'name': 'Record A'},
        ],
        'totalItems': 1,
      });
      await t.pumpAndSettle();
      expect(find.text('1 records'), findsOneWidget);
      await t.tap(find.text('Record A'));
      expect(taps, 1);
      await t.tap(find.byTooltip('Refresh records'));
      await t.pump();
      await t.tap(find.text('Record A'), warnIfMissed: false);
      expect(taps, 1);
      api.requests[1].completeError(
        const RetailFailure('Offline for this test'),
      );
      await t.pumpAndSettle();
      expect(
        find.textContaining('Showing previously loaded records.'),
        findsOneWidget,
      );
      await t.tap(find.text('Record A'), warnIfMissed: false);
      expect(taps, 1);
      await t.tap(find.text('Retry loading records'));
      await t.pump();
      api.requests[2].complete({
        'items': [
          {'id': 'b', 'name': 'Record B'},
        ],
        'totalItems': 1,
      });
      await t.pumpAndSettle();
      expect(find.text('Record A'), findsNothing);
      await t.tap(find.text('Record B'));
      expect(taps, 2);
      expect(api.calls.last.query['pageSize'], 20);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      w.dispose();
    },
  );
  testWidgets(
    'collection focus reaches list and summary and manual refresh revalidates both',
    (t) async {
      t.view.physicalSize = const Size(430, 1700);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final api = ListSpy(), w = Workspace(api);
      await w.load();
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: Screen(
            title: 'LenDen',
            body: LiveLedgerPage(w: w),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Filters & tools'));
      await t.pumpAndSettle();
      final dropdown = find.byWidgetPredicate(
        (v) =>
            v is DropdownButtonFormField<String> &&
            v.decoration.labelText == 'Collection focus',
      );
      await t.tap(dropdown);
      await t.pumpAndSettle();
      await t.tap(find.text('Follow up today / earlier').last);
      await t.pumpAndSettle();
      expect(
        api.calls
            .lastWhere((c) => c.path == '/lenden/accounts')
            .query['collection'],
        'contact_due',
      );
      expect(
        api.calls
            .lastWhere((c) => c.path == '/lenden/summary')
            .query['collection'],
        'contact_due',
      );
      final before = api.calls.where((c) => c.path == '/lenden/summary').length;
      await t.ensureVisible(find.byTooltip('Refresh records'));
      await t.tap(find.byTooltip('Refresh records'));
      await t.pumpAndSettle();
      expect(
        api.calls.where((c) => c.path == '/lenden/summary').length,
        before + 1,
      );
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      w.dispose();
    },
  );
  testWidgets(
    'receive review previews remaining due and excess credit without posting automatically',
    (t) async {
      t.view.physicalSize = const Size(430, 1500);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final api = DemoGateway(), w = Workspace(api);
      await w.load();
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: MoneyPage(w: w, person: Record(api.customers.first)),
        ),
      );
      await t.pumpAndSettle();
      final amount = find.byWidgetPredicate(
        (v) => v is TextField && v.decoration?.labelText == 'Amount *',
      );
      await t.enterText(amount, '1000');
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Account review'));
      await t.pumpAndSettle();
      expect(find.text('Current customer due'), findsOneWidget);
      expect(find.text('Due after this entry'), findsOneWidget);
      expect(find.text('₹5,300.00'), findsOneWidget);
      await t.ensureVisible(amount);
      await t.enterText(amount, '7000');
      await t.pumpAndSettle();
      expect(find.text('Credit after this entry'), findsOneWidget);
      expect(find.text('₹700.00'), findsOneWidget);
      expect(api.payments, isEmpty);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      w.dispose();
    },
  );
}
