import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/features/add_item.dart';
import 'package:smart_plaza/retail/features/inventory.dart';
import 'package:smart_plaza/retail/presentation/design.dart';

void main() {
  testWidgets(
    'one item form switches IMEI and quantity requirements with category including custom Mobile groups',
    (t) async {
      final api = DemoGateway();
      api.categories.add({
        'id': 'budget',
        'name': 'Budget phones',
        'group': 'Mobile',
        'requiresImei': false,
      });
      final w = Workspace(api);
      await w.load();
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: AddItemPage(w: w),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('IMEI · 15 digits *'), findsOneWidget);
      expect(find.text('IMEI (optional)'), findsNothing);
      await t.tap(find.byType(DropdownButtonFormField<String>).first);
      await t.pumpAndSettle();
      await t.tap(find.text('Accessories').last);
      await t.pumpAndSettle();
      expect(find.text('IMEI · 15 digits *'), findsNothing);
      expect(find.text('Quantity *'), findsOneWidget);
      await t.tap(find.byType(DropdownButtonFormField<String>).first);
      await t.pumpAndSettle();
      await t.tap(find.text('Budget phones').last);
      await t.pumpAndSettle();
      expect(find.text('IMEI · 15 digits *'), findsOneWidget);
      expect(find.text('Quantity *'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'stock defaults to all devices and accessories without separate entry buttons',
    (t) async {
      final w = Workspace(DemoGateway());
      await w.load();
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: Scaffold(body: InventoryPage(w: w)),
        ),
      );
      await t.pumpAndSettle();
      expect(find.textContaining('Galaxy S24 FE'), findsOneWidget);
      expect(find.text('USB-C Charger 25W'), findsOneWidget);
      expect(find.text('Add item'), findsOneWidget);
      expect(find.text('Receive stock'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'a received phone returns its tracked identity to the sale chooser',
    (t) async {
      final api = DemoGateway(), w = Workspace(DemoGateway());
      final workspace = Workspace(api);
      await workspace.load();
      StockSelection? selection;
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  selection = await Navigator.push<StockSelection>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => AddItemPage(
                        w: workspace,
                        initialCode: '353333333333333',
                      ),
                    ),
                  );
                },
                child: const Text('Start'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('Start'));
      await t.pumpAndSettle();
      Future<void> fill(String label, String value) async {
        final f = find.byWidgetPredicate(
          (x) => x is TextField && x.decoration?.labelText == label,
        );
        await t.ensureVisible(f);
        await t.enterText(f, value);
      }

      await fill('Item / model name *', 'Counter phone');
      await fill('Purchase cost / item (₹) *', '100');
      await fill('Selling price incl. GST (₹) *', '118');
      await t.tap(find.text('Add item to stock'));
      await t.pumpAndSettle();
      expect(selection, isNotNull);
      expect(selection!.unitId, isNotNull);
      expect(
        selection!.stock.strings('identifiers'),
        contains('IMEI: 353333333333333'),
      );
      workspace.dispose();
      w.dispose();
    },
  );
}
