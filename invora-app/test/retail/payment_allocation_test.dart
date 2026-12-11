import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/domain/records.dart';
import 'package:smart_plaza/retail/features/ledger.dart';
import 'package:smart_plaza/retail/presentation/design.dart';
import 'package:smart_plaza/retail/presentation/payment_allocation_picker.dart';

class AllocationGateway extends DemoGateway {
  Json? posted;
  bool fail = false;
  final dues = <Json>[
    {
      'id': 'old',
      'businessDate': '2024-01-01',
      'label': 'Old account',
      'originalAmount': '2000',
      'remaining': '1000',
    },
    {
      'id': 'new',
      'businessDate': '2025-06-06',
      'label': 'New account',
      'originalAmount': '1500',
      'remaining': '1000',
    },
  ];
  @override
  Future<Object?> get(String path, {Json query = const {}}) async {
    if (path.endsWith('/open-dues')) {
      if (fail) throw StateError('Cannot load dues');
      return {'items': dues};
    }
    return super.get(path, query: query);
  }

  @override
  Future<Object?> send(
    String path,
    Json body, {
    String method = 'POST',
    required String key,
  }) async {
    if (path == '/payments') {
      posted = body;
      return {'id': 'receipt'};
    }
    return super.send(path, body, method: method, key: key);
  }
}

Future<void> show(WidgetTester t, Widget child) async {
  t.view.physicalSize = const Size(390, 2200);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      theme: Pro.theme,
      home: Scaffold(body: child),
    ),
  );
  await t.pumpAndSettle();
}

// TextFormField's public decoration is represented by its inner TextField.
final allocationFields = find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == 'Apply to this entry',
);
void main() {
  testWidgets(
    'split receipt requires exact sum and posts selected entry IDs and balance snapshots',
    (t) async {
      final api = AllocationGateway(), w = Workspace(api);
      await w.load();
      addTearDown(w.dispose);
      await show(
        t,
        MoneyPage(
          w: w,
          person: const Record({
            'id': 'c1',
            'name': 'Customer',
            'phone': '9876500001',
          }),
        ),
      );
      await t.enterText(
        find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == 'Amount *',
        ),
        '1000',
      );
      await t.tap(find.text('Choose entries / split'));
      await t.pumpAndSettle();
      expect(find.textContaining('01/01/2024'), findsOneWidget);
      expect(find.textContaining('06/06/2025'), findsOneWidget);
      await t.enterText(allocationFields.at(0), '500');
      await t.enterText(allocationFields.at(1), '400');
      await t.tap(find.text('Confirm entry'));
      await t.pumpAndSettle();
      expect(api.posted, isNull);
      expect(
        find.text('Selected amounts must equal the total payment exactly.'),
        findsOneWidget,
      );
      await t.enterText(allocationFields.at(1), '500');
      await t.tap(find.text('Confirm entry'));
      await t.pumpAndSettle();
      expect(api.posted?['amount'], '1000.00');
      expect(api.posted?['autoAllocate'], false);
      expect(api.posted?['allocations'], [
        {'entryId': 'old', 'amount': '500.00', 'expectedRemaining': '1000.00'},
        {'entryId': 'new', 'amount': '500.00', 'expectedRemaining': '1000.00'},
      ]);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'selection can revert to automatic; overpayment is rejected and reload clears stale selections',
    (t) async {
      final api = AllocationGateway(), w = Workspace(api);
      await w.load();
      addTearDown(w.dispose);
      final amount = TextEditingController(text: '1000'),
          key = GlobalKey<PaymentAllocationPickerState>();
      addTearDown(amount.dispose);
      List<Json> selected = [];
      await show(
        t,
        PaymentAllocationPicker(
          key: key,
          w: w,
          customerId: 'c1',
          branchId: 'main',
          amount: amount,
          enabled: true,
          onChanged: (s) => selected = s,
        ),
      );
      await t.tap(find.text('Choose entries / split'));
      await t.pumpAndSettle();
      await t.enterText(allocationFields.first, '1001');
      expect(
        key.currentState!.validate(Money.parse('1000')),
        'An amount exceeds its remaining due.',
      );
      await t.enterText(allocationFields.first, '1000');
      expect(key.currentState!.validate(Money.parse('1000')), isNull);
      expect(selected.length, 1);
      await t.tap(find.text('Oldest first'));
      await t.pumpAndSettle();
      expect(selected, isEmpty);
      expect(key.currentState!.validate(Money.parse('1000')), isNull);
      await t.tap(find.text('Choose entries / split'));
      await t.pumpAndSettle();
      await t.tap(find.text('Reload outstanding entries'));
      await t.pumpAndSettle();
      expect(selected, isEmpty);
      expect(key.currentState!.validate(Money.parse('1000')), isNotNull);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'changing customer resets manual entries and failed loads cannot submit a split',
    (t) async {
      final api = AllocationGateway(), w = Workspace(api);
      await w.load();
      addTearDown(w.dispose);
      final amount = TextEditingController(text: '1000'),
          key = GlobalKey<PaymentAllocationPickerState>();
      addTearDown(amount.dispose);
      List<Json> selected = [];
      Widget picker(String id) => PaymentAllocationPicker(
        key: key,
        w: w,
        customerId: id,
        branchId: 'main',
        amount: amount,
        enabled: true,
        onChanged: (s) => selected = s,
      );
      await show(t, picker('c1'));
      await t.tap(find.text('Choose entries / split'));
      await t.pumpAndSettle();
      await t.enterText(allocationFields.first, '1000');
      api.fail = true;
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: Scaffold(body: picker('c2')),
        ),
      );
      await t.pumpAndSettle();
      expect(selected, isEmpty);
      expect(allocationFields, findsNothing);
      await t.tap(find.text('Choose entries / split'));
      await t.pumpAndSettle();
      expect(
        key.currentState!.validate(Money.parse('1000')),
        contains('Reload'),
      );
      expect(t.takeException(), isNull);
    },
  );
}
