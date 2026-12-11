import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/domain/records.dart';
import 'package:smart_plaza/retail/features/ledger.dart';
import 'package:smart_plaza/retail/features/operations.dart';
import 'package:smart_plaza/retail/presentation/design.dart';
import 'package:smart_plaza/retail/retail_app.dart';

import 'collection_permission_test.dart' show BillingGateway;

Future<void> show(WidgetTester t, Widget child) async {
  t.view.physicalSize = const Size(430, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      theme: Pro.theme,
      home: Scaffold(body: child),
    ),
  );
  await t.pumpAndSettle();
}

Finder field(String label) => find.byWidgetPredicate(
  (v) => v is TextField && v.decoration?.labelText == label,
);
void main() {
  testWidgets(
    'staff submits amount and note to Owner review without receiving money',
    (t) async {
      final api = BillingGateway(), w = Workspace(api);
      await w.load();
      addTearDown(w.dispose);
      final before = api.accounts.first['netBalance'];
      await show(
        t,
        Builder(
          builder: (c) => TextButton(
            onPressed: () => navigate(
              c,
              MoneyPage(
                w: w,
                receive: true,
                person: const Record({'id': 'c1', 'name': 'Customer'}),
              ),
            ),
            child: const Text('Request'),
          ),
        ),
      );
      await t.tap(find.text('Request'));
      await t.pumpAndSettle();
      expect(find.text('Payment method'), findsNothing);
      expect(find.text('Balance after this entry'), findsNothing);
      await t.enterText(field('Amount *'), '500');
      await t.enterText(
        field('Note for owner (optional)'),
        'Customer is ready to pay',
      );
      final submit = find.text('Send request');
      await t.ensureVisible(submit);
      await t.tap(submit);
      await t.pumpAndSettle();
      expect(api.approvals, hasLength(1));
      expect(api.approvals.single['amount'], '500.00');
      expect(api.approvals.single['requesterName'], 'Billing staff');
      expect(api.approvals.single['reason'], 'Customer is ready to pay');
      expect(api.payments, isEmpty);
      expect(api.accounts.first['netBalance'], before);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'owner sees collection attempt and acknowledges it without Approve or a money movement',
    (t) async {
      final api = BillingGateway()..owner = true, w = Workspace(api);
      await w.load();
      addTearDown(w.dispose);
      api.approvals.add({
        'id': 'attempt',
        'kind': 'CollectionAttempt',
        'status': 'Pending',
        'revision': 1,
        'requesterName': 'Rahul',
        'customerId': 'c1',
        'customerName': 'Customer X',
        'amount': '500.00',
        'createdAtUtc': '2026-12-08T10:00:00Z',
        'reason': 'Asked at the counter',
      });
      await show(t, OwnerReviewPage(w: w));
      expect(
        find.text('Rahul tried to receive ₹500.00 from Customer X'),
        findsOneWidget,
      );
      expect(find.textContaining('08/12/2026'), findsOneWidget);
      expect(find.text('Approve'), findsNothing);
      expect(find.text('Reject'), findsNothing);
      final action = find.text('Mark reviewed');
      await t.ensureVisible(action);
      await t.tap(action);
      await t.pumpAndSettle();
      await t.enterText(
        find.byType(TextField).last,
        'I will collect personally',
      );
      await t.tap(find.text('Confirm'));
      await t.pumpAndSettle();
      expect(api.approvals.single['status'], 'Reviewed');
      expect(api.payments, isEmpty);
      expect(
        find.text('Owner note: I will collect personally'),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'owner badge polls new pending reviews and stops polling while backgrounded',
    (t) async {
      final api = BillingGateway()..owner = true, w = Workspace(api);
      await show(t, ShopShell(w: w, onLogout: () async {}));
      expect(w.pendingOwnerReviews, 0);
      api.approvals.add({
        'id': 'attempt',
        'kind': 'CollectionAttempt',
        'status': 'Pending',
        'createdAtUtc': '2026-12-08T10:00:00Z',
      });
      await t.pump(const Duration(seconds: 30));
      await t.pumpAndSettle();
      expect(w.pendingOwnerReviews, 1);
      expect(find.byTooltip('Owner review · 1 pending'), findsOneWidget);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      api.approvals.clear();
      await t.pump(const Duration(seconds: 30));
      await t.pumpAndSettle();
      expect(w.pendingOwnerReviews, 1);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(w.pendingOwnerReviews, 0);
      await t.pumpWidget(const SizedBox());
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    },
  );
}
