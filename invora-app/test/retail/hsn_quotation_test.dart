import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_plaza/retail/domain/hsn_suggestion.dart';
import 'package:smart_plaza/retail/domain/records.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/features/sales.dart';
import 'package:smart_plaza/retail/features/add_item.dart';
import 'package:smart_plaza/retail/features/inventory.dart';
import 'package:smart_plaza/retail/presentation/design.dart';

void main() {
  test('HSN uses item type and material, keeps unknown items unclassified', () {
    expect(suggestHsn(name: 'S25 FE', category: 'Mobile')?.code, '85171300');
    expect(
      suggestHsn(name: 'Nokia keypad', category: 'Mobile')?.code,
      '85171400',
    );
    expect(
      suggestHsn(name: 'AirPods', category: 'Accessories')?.code,
      '85183011',
    );
    expect(
      suggestHsn(
        name: 'AirPods',
        category: 'Accessories',
        type: 'Charger',
      )?.code,
      '8504',
    );
    expect(suggestHsn(name: 'Phone case', category: 'Accessories'), isNull);
    expect(
      suggestHsn(name: 'Silicone case', category: 'Accessories')?.code,
      '3926',
    );
    expect(suggestHsn(name: 'Random gadget', category: 'Electronics'), isNull);
  });
  testWidgets(
    'phone entry asks RAM before ROM and respects manually chosen HSN',
    (t) async {
      final w = Workspace(DemoGateway());
      await w.load();
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: AddItemPage(w: w),
        ),
      );
      await t.pumpAndSettle();
      Finder field(String label) => find.byWidgetPredicate(
        (x) => x is TextField && x.decoration?.labelText == label,
      );
      await t.ensureVisible(field('RAM'));
      expect(
        t.getTopLeft(field('RAM')).dy,
        lessThanOrEqualTo(t.getTopLeft(field('ROM / Storage')).dy),
      );
      await t.ensureVisible(field('HSN *'));
      await t.enterText(field('HSN *'), '8517');
      await t.ensureVisible(field('Item / model name *'));
      await t.enterText(field('Item / model name *'), 'Nokia keypad');
      await t.pumpAndSettle();
      expect(t.widget<TextField>(field('HSN *')).controller!.text, '8517');
      expect(t.takeException(), isNull);
      w.dispose();
    },
  );
  testWidgets(
    'quotation reuses billing and saves estimate without receiving payment',
    (t) async {
      final api = DemoGateway(), w = Workspace(DemoGateway());
      final work = Workspace(api);
      await work.load();
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: CheckoutPage(
            w: work,
            quotation: true,
            initial: StockSelection(
              Record(api.products.first),
              Record(api.units.first),
              'u1',
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Find by name / phone · Add new'));
      await t.pumpAndSettle();
      await t.tap(find.text('Vahid Mansuri'));
      await t.pumpAndSettle();
      expect(find.text('Cash received now'), findsNothing);
      await t.tap(find.text('Review total & GST'));
      await t.pumpAndSettle();
      expect(find.text('Save quotation'), findsOneWidget);
      await t.tap(find.text('Save quotation'));
      await t.pumpAndSettle();
      expect(api.quotations.length, 1);
      expect(api.sales, isEmpty);
      expect(api.units.first['status'], 'InStock');
      expect(find.text('Convert to sale · review first'), findsOneWidget);
      expect(t.takeException(), isNull);
      work.dispose();
      w.dispose();
    },
  );
}
