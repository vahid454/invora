import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_plaza/retail/domain/contact_import.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/features/contact_import.dart';
import 'package:smart_plaza/retail/features/billing_recipient.dart';

void main() {
  test('CSV preserves quoted address, leading zeros and normalizes phone country prefix', () {
    final rows = parseContactFile(
      'Name,Phone,Address\n"A, B",+91 98765 00001,"Shop 1, Market"\nOther,09876500002,Road',
    );
    expect(rows.first.valid, true);
    expect(rows.first.name, 'A, B');
    expect(rows.first.phone, '9876500001');
    expect(rows.first.data['address'], 'Shop 1, Market');
    expect(rows.last.phone, '9876500002');
  });
  test('Google Contacts and UTF8 folded vCards preserve names and multiple numbers', () {
    final csv = parseContactFile(
      'First Name,Last Name,Phone 1 - Value,Phone 2 - Value\nVahid,Mansuri,9876500001,9876500002',
    );
    expect(csv.single.name, 'Vahid Mansuri');
    expect(csv.single.data['alternatePhone'], '9876500002');
    final vcf = parseContactFile(
      'BEGIN:VCARD\nVERSION:3.0\nFN:Vahid \n Mansuri\nTEL;TYPE=CELL:+91 98765 00001\nTEL:9876500002\nEND:VCARD',
    );
    expect(vcf.single.name, 'Vahid Mansuri');
    expect(vcf.single.data['alternatePhone'], '9876500002');
  });
  test('duplicate and malformed records cannot be selected for import', () {
    final rows = prepareContacts([
      {
        'name': 'A',
        'phones': ['9876500001', '9876500002'],
      },
      {'name': 'B', 'phone': '+91 9876500002'},
      {'name': 'C', 'phone': '123'},
    ]);
    expect(rows.map((r) => r.valid), [true, false, false]);
    expect(
      () => parseContactFile('Name,Phone\n"Broken,123'),
      throwsFormatException,
    );
  });
  testWidgets(
    'phone import requires disclosure, review and confirmation before saving',
    (t) async {
      final api = DemoGateway(), w = Workspace(api);
      await w.load();
      await t.pumpWidget(
        MaterialApp(
          home: ContactImportPage(
            w: w,
            deviceReader: () async => [
              {
                'name': 'New contact',
                'phones': ['9876500099'],
              },
            ],
          ),
        ),
      );
      await t.tap(find.text('From phone'));
      await t.pumpAndSettle();
      expect(api.customers.length, 2);
      await t.tap(find.text('Read contacts'));
      await t.pumpAndSettle();
      expect(find.text('New contact'), findsOneWidget);
      expect(api.customers.length, 2);
      await t.tap(find.byType(Checkbox).first);
      await t.pumpAndSettle();
      await t.tap(find.text('Review 1 selected'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('Confirm customer import'), findsOneWidget);
      expect(api.customers.length, 2);
      await t.tap(find.text('Import 1 customers'));
      await t.pumpAndSettle();
      expect(api.customers.length, 3);
    },
  );
  testWidgets(
    'denied phone permission remains recoverable without uploading contacts',
    (t) async {
      final api = DemoGateway(), w = Workspace(api);
      await w.load();
      await t.pumpWidget(
        MaterialApp(
          home: ContactImportPage(
            w: w,
            deviceReader: () async => throw const FormatException(
              'Permission denied. Import a CSV instead.',
            ),
          ),
        ),
      );
      await t.tap(find.text('From phone'));
      await t.pumpAndSettle();
      await t.tap(find.text('Read contacts'));
      await t.pumpAndSettle();
      expect(find.textContaining('Permission denied'), findsOneWidget);
      expect(api.customers.length, 2);
    },
  );
  testWidgets(
    'billing recipient fits narrow screen and invalid saved state falls back safely',
    (t) async {
      t.view.physicalSize = const Size(360, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final w = Workspace(DemoGateway());
      await w.load();
      await t.pumpWidget(
        MaterialApp(
          home: BillingRecipientEditor(
            w: w,
            initial: {'name': 'Family member', 'stateCode': '', 'gstin':'23ABCDE1234F1Z5'},
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('Invoice billing recipient'), findsOneWidget);
    },
  );
}
