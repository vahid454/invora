import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_plaza/retail/domain/records.dart';
import 'package:smart_plaza/retail/presentation/customer_phone.dart';
import 'package:smart_plaza/retail/presentation/compact_ledger_card.dart';
import 'package:smart_plaza/retail/presentation/design.dart';
import 'package:smart_plaza/retail/features/parties.dart';
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';

void main() {
  String? copied;
  setUp(() {
    copied = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null),
  );
  testWidgets(
    'long pressing ledger customer copies a single phone without invoking payment actions',
    (t) async {
      var payments = 0;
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
              onReceive: () => payments++,
              onStatement: () => payments++,
            ),
          ),
        ),
      );
      await t.longPress(find.text('Customer'));
      await t.pumpAndSettle();
      expect(copied, '9876500001');
      expect(payments, 0);
    },
  );
  testWidgets(
    'multiple phones offer a chooser and copy only the chosen number',
    (t) async {
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: Scaffold(
            body: CustomerPhoneCopy(
              person: const Record({
                'name': 'Customer',
                'phone': '9876500001',
                'alternatePhone': '9876500002',
              }),
              child: const Text('Contact'),
            ),
          ),
        ),
      );
      await t.longPress(find.text('Contact'));
      await t.pumpAndSettle();
      expect(copied, isNull);
      await t.tap(find.text('9876500002'));
      await t.pumpAndSettle();
      expect(copied, '9876500002');
    },
  );
  testWidgets('missing phone preserves clipboard and shows feedback', (
    t,
  ) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CustomerPhoneCopy(
            person: Record({'name': 'Customer'}),
            child: Text('Contact'),
          ),
        ),
      ),
    );
    await t.longPress(find.text('Contact'));
    await t.pumpAndSettle();
    expect(copied, isNull);
    expect(
      find.text('No phone number saved for this customer.'),
      findsOneWidget,
    );
  });
  testWidgets(
    'customer list long press offers numbers without navigating to profile',
    (t) async {
      final w = Workspace(DemoGateway());
      await w.load();
      addTearDown(w.dispose);
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: PartiesPage(w: w),
        ),
      );
      await t.pumpAndSettle();
      await t.longPress(find.text('Vahid Mansuri'));
      await t.pumpAndSettle();
      await t.tap(find.text('9876500001').last);
      await t.pumpAndSettle();
      expect(copied, '9876500001');
      expect(find.byType(PartyProfile), findsNothing);
    },
  );
}
