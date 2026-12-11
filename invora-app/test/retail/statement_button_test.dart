import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_plaza/retail/domain/records.dart';
import 'package:smart_plaza/retail/presentation/compact_ledger_card.dart';
import 'package:smart_plaza/retail/presentation/design.dart';

void main() {
  for (final scale in [1.0, 1.25, 1.8]) {
    testWidgets(
      'statement stays on one line inside its button at phone text scale $scale',
      (t) async {
        t.view.physicalSize = const Size(360, 1000);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        var opened = 0;
        await t.pumpWidget(
          MaterialApp(
            theme: Pro.theme,
            home: Scaffold(
              body: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: CompactLedgerCard(
                    account: const Record({
                      'id': 'c',
                      'name': 'Customer',
                      'phone': '9876500001',
                      'netBalance': '1000',
                    }),
                    selected: false,
                    onReceive: () {},
                    onStatement: () => opened++,
                    onCall: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        final label = find.text('Statement'),
            button = find.ancestor(
              of: label,
              matching: find.byType(OutlinedButton),
            );
        final outer = t.getRect(button), inner = t.getRect(label);
        expect(inner.left, greaterThanOrEqualTo(outer.left));
        expect(inner.right, lessThanOrEqualTo(outer.right));
        expect(inner.top, greaterThanOrEqualTo(outer.top));
        expect(inner.bottom, lessThanOrEqualTo(outer.bottom));
        expect(t.widget<Text>(label).maxLines, 1);
        await t.tap(button);
        expect(opened, 1);
        expect(t.takeException(), isNull);
      },
    );
  }
}
