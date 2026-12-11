import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/domain/records.dart';
import 'package:smart_plaza/retail/domain/gateway.dart';
import 'package:smart_plaza/retail/features/ledger_correction.dart';
import 'package:smart_plaza/retail/features/ledger.dart';
import 'package:smart_plaza/retail/presentation/design.dart';

class CorrectionGateway extends DemoGateway {
  Json? posted;
  bool stale = false, owner = true;
  @override
  RetailUser get user => RetailUser(
    id: 'owner',
    login: 'owner',
    name: 'Owner',
    owner: owner,
    permissions: ['ledger.adjust', 'customers.credit.view'],
    branches: ['main'],
  );
  @override
  Future<Object?> get(String path, {Json query = const {}}) async {
    if (path.endsWith('/corrections')) {
      return {
        'entry': {
          'id': 'origin',
          'kind': 'OpeningDue',
          'branchId': 'main',
          'businessDate': '2024-01-01',
          'debit': '1000',
          'credit': '0',
          'revision': 4,
          'note': 'Original note',
        },
        'customerName': 'Customer',
        'accountBalance': '2000',
        'accountRevision': 8,
        'remaining': '500',
        'applied': '500',
        'history': [],
      };
    }
    if (path.endsWith('/ledger')) {
      return {
        'items': [
          {
            'id': 'origin',
            'kind': 'OpeningDue',
            'businessDate': '2024-01-01',
            'debit': '1000',
            'credit': '0',
          },
        ],
        'totalItems': 1,
      };
    }
    return super.get(path, query: query);
  }

  @override
  Future<Object?> send(
    String path,
    Json body, {
    String method = 'POST',
    required String key,
  }) async {
    if (path.endsWith('/corrections')) {
      if (stale) {
        throw const RetailFailure(
          'This entry or customer balance changed. Reload and review the correction.',
          status: 409,
        );
      }
      posted = body;
      return {'id': 'origin'};
    }
    return super.send(path, body, method: method, key: key);
  }
}

Finder field(String label) => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == label,
);
Future<Workspace> open(WidgetTester t, CorrectionGateway api) async {
  final w = Workspace(api);
  await w.load();
  addTearDown(w.dispose);
  t.view.physicalSize = const Size(390, 2200);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      theme: Pro.theme,
      home: LedgerCorrectionPage(w: w, entry: const Record({'id': 'origin'})),
    ),
  );
  await t.pumpAndSettle();
  return w;
}

void main() {
  testWidgets(
    'owner correction requires reason, rejects paid amount reduction and sends revision checks',
    (t) async {
      final api = CorrectionGateway();
      await open(t, api);
      await t.tap(find.text('Save correction with reason'));
      await t.pumpAndSettle();
      expect(api.posted, isNull);
      await t.enterText(field('Reason for correction *'), 'Register mistake');
      await t.enterText(field('Amount given / due *'), '400');
      await t.tap(find.text('Save correction with reason'));
      await t.pumpAndSettle();
      expect(api.posted, isNull);
      expect(find.textContaining('amount cannot be lower'), findsOneWidget);
      await t.enterText(field('Amount given / due *'), '800');
      await t.enterText(field('Register note'), 'Corrected note');
      await t.tap(find.text('Save correction with reason'));
      await t.pumpAndSettle();
      expect(api.posted?['amount'], '800.00');
      expect(api.posted?['businessDate'], '2024-01-01');
      expect(api.posted?['reason'], 'Register mistake');
      expect(api.posted?['expectedRevision'], 4);
      expect(api.posted?['expectedAccountRevision'], 8);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'stale correction leaves entered amount and reason intact for review',
    (t) async {
      final api = CorrectionGateway()..stale = true;
      await open(t, api);
      await t.enterText(
        field('Reason for correction *'),
        'Verify source register',
      );
      await t.enterText(field('Amount given / due *'), '1200');
      await t.tap(find.text('Save correction with reason'));
      await t.pumpAndSettle();
      expect(find.textContaining('balance changed'), findsOneWidget);
      expect(
        t.widget<TextField>(field('Reason for correction *')).controller!.text,
        'Verify source register',
      );
      expect(
        t.widget<TextField>(field('Amount given / due *')).controller!.text,
        '1200',
      );
      expect(api.posted, isNull);
    },
  );
  testWidgets('staff have no correction action on the ledger timeline', (
    t,
  ) async {
    final api = CorrectionGateway()..owner = false, w = Workspace(api);
    await w.load();
    addTearDown(w.dispose);
    await t.pumpWidget(
      MaterialApp(
        theme: Pro.theme,
        home: LedgerTimeline(
          w: w,
          person: const Record({'id': 'c1', 'name': 'Customer'}),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Correct entry / history'), findsNothing);
    expect(t.takeException(), isNull);
  });
}
