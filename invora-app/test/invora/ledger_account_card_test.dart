import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_plaza/invora/domain/ledger.dart';
import 'package:smart_plaza/invora/domain/money.dart';
import 'package:smart_plaza/invora/presentation/invora_theme.dart';
import 'package:smart_plaza/invora/presentation/ledger_account_card.dart';

void main() {
  testWidgets(
    'narrow phone at large text retains safe give/receive and original date',
    (tester) async {
      tester.view.physicalSize = const Size(360, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var receives = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: InvoraTheme.light,
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
              child: SingleChildScrollView(
                child: LedgerAccountCard(
                  name: 'A customer with a longer name',
                  phone: '98765 43210',
                  balance: Money.parse('3500'),
                  originalDate: '06 Jun 2025',
                  safety: CustomerSafety.fraudConcern,
                  onGive: () {},
                  onReceive: () => receives++,
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Original date · 06 Jun 2025'), findsOneWidget);
      expect(
        tester
            .widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Give'))
            .onPressed,
        isNull,
      );
      await tester.ensureVisible(find.text('Receive'));
      await tester.tap(find.text('Receive'));
      expect(receives, 1);
      expect(find.text('Internally flagged · Do not contact'), findsOneWidget);
    },
  );

  testWidgets(
    'shop credit has an explicit direction and no negative payment display',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: InvoraTheme.light,
          home: Scaffold(
            body: LedgerAccountCard(
              name: 'Customer',
              phone: '98765 43210',
              balance: Money.parse('-2000', allowNegative: true),
            ),
          ),
        ),
      );
      expect(find.text('₹2000.00'), findsOneWidget);
      expect(find.text('Dena hai · Shop owes customer'), findsOneWidget);
      expect(find.text('₹-2000.00'), findsNothing);
    },
  );
}
