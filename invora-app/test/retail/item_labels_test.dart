import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_plaza/retail/domain/records.dart';
import 'package:smart_plaza/retail/presentation/item_labels.dart';
import 'package:smart_plaza/retail/presentation/design.dart';

void main() {
  const categories = [
    Record({'name': 'Cables', 'group': 'Accessories'}),
    Record({'name': 'Audio', 'group': 'Electronics'}),
  ];
  test('only accessory categories default to showing price, including custom groups', () {
    for (final category in ['Accessories', 'Cables']) {
      expect(
        accessoryPriceDefault(Record({'category': category}), categories),
        true,
      );
    }
    for (final category in ['Mobile', 'Electronics', 'Audio', 'Unknown']) {
      expect(
        accessoryPriceDefault(Record({'category': category}), categories),
        false,
      );
    }
  });
  Future<void> open(
    WidgetTester t, {
    required bool price,
    required ValueChanged<Json?> done,
  }) async {
    await t.pumpWidget(
      MaterialApp(
        theme: Pro.theme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(1.3)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => done(
                await showDialog<Json>(
                  context: context,
                  builder: (_) => ItemLabelOptions(
                    item: const Record({
                      'id': 'p',
                      'name': 'USB-C charger',
                      'sellingPrice': '399.00',
                    }),
                    shopName: 'SMART PLAZA',
                    showPriceInitially: price,
                  ),
                ),
              ),
              child: const Text('Print'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Print'));
    await t.pumpAndSettle();
  }

  testWidgets(
    'mobile label options fit small screens with text scaling and explicit price opt-in',
    (t) async {
      t.view.physicalSize = const Size(320, 740);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      Json? result;
      await open(t, price: false, done: (v) => result = v);
      expect(
        t.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        false,
      );
      await t.ensureVisible(find.text('Show price on label'));
      await t.tap(find.text('Show price on label'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Preview labels'));
      await t.tap(find.text('Preview labels'));
      await t.pumpAndSettle();
      expect(result, {'size': '50x30', 'copies': 1, 'showPrice': 'true'});
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'accessory price can be hidden, copies validate and cancel creates no request',
    (t) async {
      Json? result;
      await open(t, price: true, done: (v) => result = v);
      expect(t.widget<SwitchListTile>(find.byType(SwitchListTile)).value, true);
      await t.enterText(find.byType(TextFormField), '1.5');
      await t.tap(find.text('Preview labels'));
      await t.pumpAndSettle();
      expect(find.text('Enter a whole number from 1 to 50.'), findsOneWidget);
      expect(result, isNull);
      await t.enterText(find.byType(TextFormField), '10');
      await t.tap(find.text('Show price on label'));
      await t.pumpAndSettle();
      await t.tap(find.text('Preview labels'));
      await t.pumpAndSettle();
      expect(result, {'size': '50x30', 'copies': 10, 'showPrice': 'false'});
      result = null;
      await t.tap(find.text('Print'));
      await t.pumpAndSettle();
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(result, isNull);
    },
  );
}
