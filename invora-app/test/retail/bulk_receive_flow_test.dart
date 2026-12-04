import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_plaza/retail/scanning/batch_receive.dart';
import 'package:smart_plaza/retail/scanning/device_batch.dart';
import 'package:smart_plaza/retail/presentation/design.dart';
import 'package:smart_plaza/retail/features/operations.dart';

void main() {
  testWidgets(
    'owner can collect ten pasted phone identities in one reviewed batch without opening camera',
    (t) async {
      final batch = DeviceBatch(
        expected: 10,
        defaults: {
          'name': 'iPhone 18 Pro',
          'brand': 'Apple',
          'ram': '8 GB',
          'storage': '256 GB',
          'color': 'Black',
        },
      );
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: BatchReceivePage(model: 'iPhone 18 Pro', batch: batch),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Paste IMEIs'));
      await t.pumpAndSettle();
      await t.enterText(
        find.byType(TextField),
        List.generate(
          10,
          (i) => '3500000000000${i.toString().padLeft(2, '0')}',
        ).join('\n'),
      );
      await t.tap(find.text('Review identities'));
      await t.pumpAndSettle();
      expect(batch.items.length, 10);
      expect(batch.items.every((d) => d.get('storage') == '256 GB'), isTrue);
      expect(find.text('Use 10 / 10 reviewed devices'), findsOneWidget);
      expect(
        t
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Use 10 / 10 reviewed devices'),
            )
            .onPressed,
        isNotNull,
      );
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'operation dialogs retain their controllers until the closing route is disposed',
    (t) async {
      Map<String, String>? result;
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: Builder(
            builder: (c) => Scaffold(
              body: FilledButton(
                onPressed: () async {
                  result = await operationDialog(c, 'Review', {
                    'name': 'Customer name',
                  });
                },
                child: const Text('Open review'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('Open review'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'Customer');
      await t.tap(find.text('Confirm'));
      await t.pumpAndSettle();
      expect(result?['name'], 'Customer');
      expect(t.takeException(), isNull);
    },
  );
}
