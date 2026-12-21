import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/domain/records.dart';
import 'package:smart_plaza/retail/features/reports.dart';
import 'package:smart_plaza/retail/features/ledger.dart';
import 'package:smart_plaza/retail/presentation/design.dart';

class _SlowDashboard extends DemoGateway {
  final summary = Completer<Object?>();
  int reviewCount = 0;

  @override
  Future<Object?> get(String path, {Json query = const {}}) {
    if (path == '/dashboard/summary') return summary.future;
    if (path == '/approvals/status') {
      return Future.value({'pending': reviewCount});
    }
    return super.get(path, query: query);
  }
}

class _CombinedLedger extends DemoGateway {
  int summaryCalls = 0;
  @override
  Future<Object?> get(String path, {Json query = const {}}) {
    if (path == '/lenden/accounts') {
      return Future.value({
        'items': [],
        'totalItems': 24,
        'summary': {'accounts': 24, 'lenaHai': '537.00', 'denaHai': '0.00'},
      });
    }
    if (path == '/lenden/summary') summaryCalls++;
    return super.get(path, query: query);
  }
}

void main() {
  testWidgets(
    'uses filtered totals from the ledger response without a second fetch',
    (t) async {
      final api = _CombinedLedger();
      final w = Workspace(api);
      addTearDown(w.dispose);
      await w.load();
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: LiveLedgerPage(w: w)),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('₹537.00'), findsOneWidget);
      expect(find.textContaining('24 accounts'), findsOneWidget);
      expect(api.summaryCalls, 0);
    },
  );

  test('initial badge avoids a second reload but new approvals refresh the workspace', () async {
    final api = _SlowDashboard()..reviewCount = 2;
    final w = Workspace(api);
    addTearDown(w.dispose);
    await w.load();
    final revision = w.refreshRevision;
    await w.refreshOwnerReviews();
    expect(w.pendingOwnerReviews, 2);
    expect(w.refreshRevision, revision);
    api.reviewCount++;
    await w.refreshOwnerReviews();
    expect(w.refreshRevision, revision + 1);
    await w.refreshOwnerReviews();
    expect(w.refreshRevision, revision + 1);
  });

  testWidgets('new sale stays usable while statistics load and if they fail', (
    t,
  ) async {
    final api = _SlowDashboard();
    final w = Workspace(api);
    addTearDown(w.dispose);
    await w.load();
    var opened = 0;
    await t.pumpWidget(
      MaterialApp(
        theme: Pro.theme,
        home: Scaffold(
          body: OverviewPage(
            w: w,
            sell: () {
              opened++;
            },
            stock: () {},
            ledger: () {},
          ),
        ),
      ),
    );
    await t.pump();
    expect(find.text('SALES TODAY'), findsNothing);
    await t.tap(find.text('New sale'));
    expect(opened, 1);
    api.summary.completeError(TimeoutException('slow network'));
    await t.pumpAndSettle();
    expect(find.text('Try again'), findsOneWidget);
    await t.tap(find.text('New sale'));
    expect(opened, 2);
  });
}
