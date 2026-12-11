import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/domain/records.dart';
import 'package:smart_plaza/retail/features/add_item.dart';
import 'package:smart_plaza/retail/features/business_workspace.dart';
import 'package:smart_plaza/retail/features/inventory.dart';
import 'package:smart_plaza/retail/presentation/design.dart';

class SetupNavigationGateway extends DemoGateway {
  int healthLoads = 0;
  @override
  Future<Object?> get(String path, {Json query = const {}}) async {
    if (path == '/workspace-health') {
      healthLoads++;
      return {
        'shopName': 'Navigation Test Shop',
        'checks': [
          {'id': 'shop', 'title': 'Shop details', 'done': true},
          {'id': 'tax', 'title': 'GST configuration', 'done': true},
          {'id': 'staff', 'title': 'Staff access', 'done': false},
          {'id': 'stock', 'title': 'Opening stock', 'done': false},
          {'id': 'dues', 'title': 'Opening customer dues', 'done': false},
          {'id': 'sheet', 'title': 'Shop workbook', 'done': true},
          {'id': 'backup', 'title': 'Recovery backup', 'done': true},
        ],
        'status': {},
        'backupSchedule': 'Daily 9 PM',
      };
    }
    if (path == '/owner-alerts') {
      return {
        'items': [
          {
            'id': 'stock-alert',
            'title': 'Review stock',
            'detail': 'Check available devices',
            'target': 'stock',
          },
        ],
        'totalItems': 1,
        'page': 1,
        'pageSize': 20,
      };
    }
    return super.get(path, query: query);
  }
}

void main() {
  for (final width in [320.0, 800.0]) {
    testWidgets('opening stock from shop setup is a complete route at $width', (
      t,
    ) async {
      t.view.physicalSize = Size(width, 950);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final api = SetupNavigationGateway(), w = Workspace(api);
      await w.load();
      await w.catalog();
      addTearDown(w.dispose);
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(1.3)),
            child: child!,
          ),
          home: SetupHealthPage(w: w),
        ),
      );
      await t.pumpAndSettle();
      await t.scrollUntilVisible(find.text('Opening stock'), 200);
      await t.tap(find.text('Opening stock'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.widgetWithText(AppBar, 'Stock'), findsOneWidget);
      expect(find.byType(BackButton), findsOneWidget);
      await t.tap(find.widgetWithText(FilledButton, 'Add item'));
      await t.pumpAndSettle();
      expect(find.byType(AddItemPage), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pageBack();
      await t.pumpAndSettle();
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.text('Shop setup & health'), findsOneWidget);
      expect(api.healthLoads, 2);
      expect(t.takeException(), isNull);
    });
  }

  for (final check in [
    ('Shop details', 'Shop details'),
    ('GST configuration', 'Shop details'),
    ('Staff access', 'Staff & access'),
    ('Opening customer dues', 'Import your register'),
    ('Shop workbook', 'Data & recovery'),
    ('Recovery backup', 'Data & recovery'),
  ]) {
    testWidgets('setup ${check.$1} opens and returns without losing setup', (
      t,
    ) async {
      final api = SetupNavigationGateway(), w = Workspace(api);
      await w.load();
      addTearDown(w.dispose);
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: SetupHealthPage(w: w),
        ),
      );
      await t.pumpAndSettle();
      await t.scrollUntilVisible(find.text(check.$1), 200);
      await t.tap(find.text(check.$1));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.widgetWithText(AppBar, check.$2), findsOneWidget);
      expect(find.byType(BackButton), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.text('Shop setup & health'), findsOneWidget);
      expect(api.healthLoads, 2);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('stock owner alert also opens a complete stock screen', (
    t,
  ) async {
    final w = Workspace(SetupNavigationGateway());
    await w.load();
    addTearDown(w.dispose);
    await t.pumpWidget(
      MaterialApp(
        theme: Pro.theme,
        home: OwnerAlertsPage(w: w),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Open related records'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.byType(InventoryPage), findsOneWidget);
    expect(find.widgetWithText(AppBar, 'Stock'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('Owner attention'), findsOneWidget);
  });
}
