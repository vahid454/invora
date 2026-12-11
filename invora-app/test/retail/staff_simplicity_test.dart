import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/domain/records.dart';
import 'package:smart_plaza/retail/domain/staff_access.dart';
import 'package:smart_plaza/retail/features/settings_staff.dart';
import 'package:smart_plaza/retail/presentation/compact_ledger_card.dart';
import 'package:smart_plaza/retail/presentation/design.dart';

void main() {
  test('simple access groups never silently grant existing-dues collection or reversals', () {
    for (final g in staffPermissionGroups.values) {
      expect(g.contains('lenden.collect'), false);
      expect(g.contains('ledger.adjust'), false);
      expect(g.contains('payments.reverse'), false);
      expect(g.contains('users.manage'), false);
    }
    final selected = <String>{};
    changePermissionGroup(selected, 'Billing & customers', true);
    changePermissionGroup(selected, 'Stock & purchases', true);
    changePermissionGroup(selected, 'Stock & purchases', false);
    expect(selected.contains('inventory.view'), true);
    expect(
      permissionGroupValue(
        selected,
        staffPermissionGroups['Billing & customers']!,
      ),
      true,
    );
    final custom = {'sales.view', 'inventory.cost.view'};
    expect(
      permissionGroupValue(
        custom,
        staffPermissionGroups['Billing & customers']!,
      ),
      isNull,
    );
    expect(custom, {'sales.view', 'inventory.cost.view'});
  });
  testWidgets(
    'staff setup asks mobile number and hides detailed permission list by default',
    (t) async {
      final w = Workspace(DemoGateway());
      await w.load();
      addTearDown(w.dispose);
      t.view.physicalSize = const Size(390, 1800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: StaffEditor(w: w),
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is TextField &&
              w.decoration?.labelText == 'Staff mobile number',
        ),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(CheckboxListTile, 'Manage staff and access'),
        findsNothing,
      );
      await t.scrollUntilVisible(
        find.text('Advanced · individual permissions'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Advanced · individual permissions'), findsOneWidget);
      await t.scrollUntilVisible(
        find.widgetWithText(CheckboxListTile, 'Billing & customers'),
        -300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.widgetWithText(CheckboxListTile, 'Billing & customers'),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'ledger exposes receive statement call and keeps secondary actions in its menu',
    (t) async {
      var calls = 0, status = 0;
      t.view.physicalSize = const Size(360, 1000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: Scaffold(
            body: CompactLedgerCard(
              account: const Record({
                'id': 'c',
                'name': 'Customer',
                'phone': '9876500001',
                'netBalance': '1000',
              }),
              selected: false,
              onReceive: () {},
              onStatement: () {},
              onCall: () => calls++,
              onGive: () {},
              onNotes: () {},
              onPromise: () {},
              onEditNotes: () {},
              onRemind: () {},
              onContactStatus: () => status++,
            ),
          ),
        ),
      );
      expect(find.text('Receive'), findsOneWidget);
      expect(find.text('Statement'), findsOneWidget);
      expect(find.text('Call'), findsOneWidget);
      expect(find.text('Status'), findsNothing);
      expect(find.text('Give'), findsNothing);
      await t.tap(find.text('Call'));
      expect(calls, 1);
      await t.tap(find.byTooltip('More actions for Customer'));
      await t.pumpAndSettle();
      expect(find.text('Give'), findsOneWidget);
      expect(find.text('Add note'), findsOneWidget);
      expect(find.text('Promise'), findsOneWidget);
      expect(find.text('View / edit notes'), findsOneWidget);
      expect(find.text('Review reminder / call'), findsOneWidget);
      await t.tap(find.text('Status'));
      await t.pumpAndSettle();
      expect(status, 1);
      expect(t.takeException(), isNull);
    },
  );
}
