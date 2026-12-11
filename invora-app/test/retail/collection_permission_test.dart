import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/domain/records.dart';
import 'package:smart_plaza/retail/features/ledger.dart';
import 'package:smart_plaza/retail/features/parties.dart';
import 'package:smart_plaza/retail/features/settings_staff.dart';
import 'package:smart_plaza/retail/presentation/compact_ledger_card.dart';
import 'package:smart_plaza/retail/presentation/design.dart';

class BillingGateway extends DemoGateway {
  bool collector = false, owner = false, enabled = false;
  @override
  RetailUser get user => RetailUser(
    id: 'billing',
    login: 'billing',
    name: 'Billing staff',
    owner: owner,
    lendenCollectionEnabled: enabled,
    permissions: [
      'sales.view',
      'sales.create',
      'inventory.view',
      'customers.view',
      'customers.manage',
      'customers.credit.view',
      'payments.create',
      if (collector) 'lenden.collect',
    ],
    branches: ['main'],
  );
}

Future<void> page(WidgetTester t, Widget child) async {
  t.view.physicalSize = const Size(430, 1600);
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

void main() {
  testWidgets(
    'billing staff see LenDen; legacy collection grants still require the owner',
    (t) async {
      final api = BillingGateway(), w = Workspace(api);
      await w.load();
      addTearDown(w.dispose);
      await page(t, LiveLedgerPage(w: w));
      expect(w.can('sales.create'), isTrue);
      expect(w.can('customers.manage'), isTrue);
      expect(w.can('payments.create'), isTrue);
      expect(w.canCollectCustomerDues, isFalse);
      expect(
        t
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Request').first,
            )
            .onPressed,
        isNotNull,
      );
      final card = t.widget<CompactLedgerCard>(
        find.byType(CompactLedgerCard).first,
      );
      expect(card.onReceive, isNotNull);
      expect(card.requestOwnerCollection, isTrue);
      expect(
        find.text(
          'Existing collections are disabled for your role. Ask the owner; payments with a new invoice remain allowed.',
        ),
        findsOneWidget,
      );
      api.collector = true;
      w.changed();
      await t.pumpAndSettle();
      expect(w.canCollectCustomerDues, isFalse);
      expect(
        t
            .widget<CompactLedgerCard>(find.byType(CompactLedgerCard).first)
            .requestOwnerCollection,
        isTrue,
      );
      expect(
        t
            .widget<CompactLedgerCard>(find.byType(CompactLedgerCard).first)
            .onNotes,
        isNotNull,
      );
      expect(
        t
            .widget<CompactLedgerCard>(find.byType(CompactLedgerCard).first)
            .onContactStatus,
        isNull,
      );
      final updatedCard = t.widget<CompactLedgerCard>(
        find.byType(CompactLedgerCard).first,
      );
      expect(updatedCard.onPromise, isNotNull);
      expect(updatedCard.onEditNotes, isNull);
      api.enabled = true;
      w.changed();
      await t.pumpAndSettle();
      expect(w.canCollectCustomerDues, isTrue);
      expect(
        t
            .widget<CompactLedgerCard>(find.byType(CompactLedgerCard).first)
            .requestOwnerCollection,
        isFalse,
      );
      expect(w.canCreateLenDen, isTrue);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'billing staff can create new entries from the profile but existing collection needs owner',
    (t) async {
      final w = Workspace(BillingGateway());
      await w.load();
      addTearDown(w.dispose);
      await page(
        t,
        PartyProfile(
          w: w,
          person: const Record({'id': 'c1', 'name': 'Customer'}),
        ),
      );
      final receive = find.widgetWithText(FilledButton, 'Request');
      await t.ensureVisible(receive);
      await t.pumpAndSettle();
      expect(t.widget<FilledButton>(receive).onPressed, isNotNull);
      expect(
        t
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Give money'),
            )
            .onPressed,
        isNotNull,
      );
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'billing-only direct entry offers notification instead of a payment',
    (t) async {
      final w = Workspace(BillingGateway());
      await w.load();
      addTearDown(w.dispose);
      await page(
        t,
        MoneyPage(
          w: w,
          receive: true,
          person: const Record({'id': 'c1', 'name': 'Customer'}),
        ),
      );
      expect(
        t
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Send request'),
            )
            .onPressed,
        isNotNull,
      );
      expect(
        find.text(
          'Enter the amount you were asked to collect. This notifies Owner review only; no payment or balance change is posted. The owner must collect personally.',
        ),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'cashier preset supports new entries but offers no staff collection override',
    (t) async {
      final w = Workspace(DemoGateway());
      await w.load();
      addTearDown(w.dispose);
      await page(t, StaffEditor(w: w));
      final preset = find.widgetWithText(OutlinedButton, 'Cashier');
      await t.ensureVisible(preset);
      await t.pumpAndSettle();
      await t.tap(preset);
      await t.pumpAndSettle();
      expect(
        find.widgetWithText(SwitchListTile, 'Collect existing LenDen dues'),
        findsNothing,
      );
      final billing = find.widgetWithText(
        CheckboxListTile,
        'Billing & customers',
      );
      await t.ensureVisible(billing);
      await t.pumpAndSettle();
      expect(t.widget<CheckboxListTile>(billing).value, isTrue);
      expect(t.takeException(), isNull);
    },
  );
  test(
    'owners retain collection access without an explicit staff permission',
    () {
      final api = BillingGateway()..owner = true, w = Workspace(api);
      expect(w.canCollectCustomerDues, isTrue);
      w.dispose();
    },
  );
}
