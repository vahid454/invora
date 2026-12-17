import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/domain/records.dart';
import 'package:smart_plaza/retail/features/add_item.dart';
import 'package:smart_plaza/retail/features/inventory.dart';
import 'package:smart_plaza/retail/features/reports.dart';
import 'package:smart_plaza/retail/features/sales.dart';
import 'package:smart_plaza/retail/presentation/design.dart';
import 'package:smart_plaza/retail/presentation/workspace_views.dart';
import 'package:smart_plaza/retail/retail_app.dart';

class PeriodSpy extends DemoGateway {
  final queries = <Json>[];
  @override
  Future<Object?> get(String path, {Json query = const {}}) {
    if (path == '/dashboard/summary') queries.add(Map.of(query));
    return super.get(path, query: query);
  }
}

void main() {
  testWidgets('statistics period updates actual query and invoice drill-down', (
    t,
  ) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final api = PeriodSpy(), w = Workspace(api);
    await w.load();
    await t.pumpWidget(
      MaterialApp(
        theme: Pro.theme,
        home: Scaffold(
          body: OverviewPage(w: w, sell: () {}, ledger: () {}, stock: () {}),
        ),
      ),
    );
    await t.pumpAndSettle();
    final firstPeriod = t.getRect(find.widgetWithText(ChoiceChip, 'Today'));
    final lastPeriod = t.getRect(find.widgetWithText(ChoiceChip, 'Month'));
    expect(firstPeriod.top, lastPeriod.top);
    expect(lastPeriod.right, lessThanOrEqualTo(390));
    expect(api.queries.last['from'], today());
    final yesterday = find.widgetWithText(ChoiceChip, 'Yesterday');
    await t.ensureVisible(yesterday);
    await t.tap(yesterday);
    await t.pumpAndSettle();
    final expected = day(DateTime.now().subtract(const Duration(days: 1)));
    expect(api.queries.last['from'], expected);
    expect(api.queries.last['to'], expected);
    final sales = find.text('Net sales');
    await t.ensureVisible(sales);
    await t.tap(sales);
    await t.pumpAndSettle();
    final invoice = t.widget<InvoicesPage>(find.byType(InvoicesPage));
    expect(invoice.initialFrom, expected);
    expect(invoice.initialTo, expected);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    w.dispose();
  });

  testWidgets(
    'Add stock on model opens the same validated IMEI receiving form',
    (t) async {
      final w = Workspace(DemoGateway());
      await w.load();
      await w.catalog();
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: Scaffold(body: InventoryPage(w: w)),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(OutlinedButton, 'Add stock').first);
      await t.pumpAndSettle();
      final page = t.widget<AddItemPage>(find.byType(AddItemPage));
      expect(page.initialProduct?.id, 'p1');
      expect(page.initialProduct?.flag('serialized'), true);
      expect(find.textContaining('IMEI'), findsWidgets);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      w.dispose();
    },
  );

  testWidgets('model Sell requests individual stock before starting checkout', (
    t,
  ) async {
    final w = Workspace(DemoGateway());
    await w.load();
    await t.pumpWidget(
      MaterialApp(
        theme: Pro.theme,
        home: Scaffold(body: InventoryPage(w: w)),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Sell').first);
    await t.pumpAndSettle();
    final selection = t
        .widgetList<InventoryPage>(find.byType(InventoryPage))
        .last;
    expect(selection.choosing, true);
    expect(selection.initialProductId, 'p1');
    expect(find.byType(CheckoutPage), findsNothing);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    w.dispose();
  });

  testWidgets(
    'shop drawer switches navigation without stacking the workspace',
    (t) async {
      final w = Workspace(DemoGateway());
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: ShopShell(w: w, onLogout: () async {}),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Open navigation menu'));
      await t.pumpAndSettle();
      final workspace = find.descendant(
        of: find.byType(Drawer),
        matching: find.widgetWithText(ListTile, 'Workspace'),
      );
      await t.tap(workspace);
      await t.pumpAndSettle();
      expect(find.byType(WorkspaceMenu), findsOneWidget);
      expect(find.byType(ShopIdentity), findsOneWidget);
      expect(find.byType(ShopShell), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
  );

  for (final scale in [1.0, 1.5, 2.0]) {
    testWidgets(
      'reference shortcuts and statistics fit 319px at text scale $scale',
      (t) async {
        t.view.physicalSize = const Size(319, 900);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        await t.pumpWidget(
          MaterialApp(
            theme: Pro.theme,
            home: Scaffold(
              body: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: BodyList(
                  children: [
                    ShopIdentity(
                      name: 'Example Mobile and Electronics Store',
                      detail: 'Owner · Main branch',
                    ),
                    ShortcutGrid(
                      actions: [
                        for (final label in [
                          'Bulk stock',
                          'Reports',
                          'Customers',
                          'Invoices',
                        ])
                          ShopShortcut(label, Icons.storefront, () {}),
                      ],
                    ),
                    StatisticRow(
                      label: 'Sales value',
                      value: '₹1,23,45,678.00',
                      detail: '24 invoices · This branch',
                      icon: Icons.point_of_sale,
                      tint: Pro.amber,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        final label = t.renderObject<RenderParagraph>(find.text('Customers'));
        expect(
          label
              .getBoxesForSelection(
                const TextSelection(baseOffset: 0, extentOffset: 9),
              )
              .map((box) => box.top)
              .toSet()
              .length,
          1,
          reason: 'Shortcut labels must not split inside a word',
        );
        expect(t.takeException(), isNull);
      },
    );
  }
}
