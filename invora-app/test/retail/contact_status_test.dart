import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/domain/gateway.dart';
import 'package:smart_plaza/retail/domain/records.dart';
import 'package:smart_plaza/retail/features/ledger.dart';
import 'package:smart_plaza/retail/features/parties.dart';
import 'package:smart_plaza/retail/presentation/compact_ledger_card.dart';
import 'package:smart_plaza/retail/presentation/design.dart';

class ContactStatusGateway extends DemoGateway {
  bool readOnly = false, failSave = false;
  final updates = <Json>[];
  @override
  RetailUser? get user => readOnly
      ? const RetailUser(
          id: 'staff',
          login: 'staff',
          name: 'Staff',
          owner: false,
          permissions: ['customers.view', 'customers.credit.view'],
          branches: ['main'],
        )
      : super.user;
  @override
  Future<Object?> send(
    String path,
    Json body, {
    required String key,
    String method = 'POST',
  }) async {
    if (path.endsWith('/safety')) {
      updates.add({'path': path, 'method': method, ...body});
      if (failSave) {
        throw const RetailFailure('Connection interrupted for test');
      }
    }
    return super.send(path, body, key: key, method: method);
  }
}

Future<void> showLedger(WidgetTester t, Workspace w) async {
  t.view.physicalSize = const Size(430, 1500);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      theme: Pro.theme,
      home: Screen(
        title: 'LenDen',
        body: LiveLedgerPage(w: w),
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> setStatus(WidgetTester t, String value) async {
  final dropdown = find.byType(DropdownButtonFormField<String>);
  await t.ensureVisible(dropdown);
  await t.tap(dropdown);
  await t.pumpAndSettle();
  await t.tap(find.text(value).last);
  await t.pumpAndSettle();
}

void main() {
  for (final value in [
    ('Blocked', 'Blocked'),
    ('Do not contact', 'DoNotContact'),
    ('Defaulter', 'Defaulter'),
  ]) {
    testWidgets(
      'LenDen changes ${value.$1} in place, clears selections and preserves balance',
      (t) async {
        final api = ContactStatusGateway(), w = Workspace(api);
        await w.load();
        addTearDown(w.dispose);
        await showLedger(t, w);
        final all = find.byKey(const ValueKey('ledger-select-page'));
        await t.ensureVisible(all);
        await t.tap(all);
        await t.pumpAndSettle();
        expect(find.text('2 eligible · 2 selected'), findsOneWidget);
        final more = find.byTooltip(RegExp(r'^More actions for ')).first;
        await t.ensureVisible(more);
        await t.tap(more);
        await t.pumpAndSettle();
        await t.tap(find.text('Status').last);
        await t.pumpAndSettle();
        expect(find.text('Customer contact status'), findsOneWidget);
        await setStatus(t, value.$1);
        final reason = find.byWidgetPredicate(
          (v) =>
              v is TextField && v.decoration?.labelText == 'Internal reason *',
        );
        await t.enterText(reason, 'Owner reviewed contact request');
        final save = find.text('Save contact status');
        await t.ensureVisible(save);
        await t.tap(save);
        await t.pumpAndSettle();
        expect(find.text('Customer contact status'), findsNothing);
        expect(api.updates.single['status'], value.$2);
        expect(api.updates.single['method'], 'PUT');
        expect(api.updates.single['expectedStatus'], 'Clear');
        expect(api.accounts.first['netBalance'], '6300.00');
        expect(api.payments, isEmpty);
        expect(canQueueLedgerReminder(Record(api.accounts.first)), isFalse);
        expect(find.text('1 eligible · 0 selected'), findsOneWidget);
        expect(find.text('${value.$1} · reminders off'), findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'read-only staff cannot change a customer contact status from LenDen',
    (t) async {
      final api = ContactStatusGateway()..readOnly = true, w = Workspace(api);
      await w.load();
      addTearDown(w.dispose);
      await showLedger(t, w);
      expect(find.widgetWithText(TextButton, 'Status'), findsNothing);
      expect(api.updates, isEmpty);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'editor loads fresh status, requires a reason and retains a failed update for retry',
    (t) async {
      final api = ContactStatusGateway()..failSave = true, w = Workspace(api);
      await w.load();
      addTearDown(w.dispose);
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: SafetyPage(
            w: w,
            person: const Record({
              'id': 'c1',
              'name': 'Stale name',
              'safetyStatus': 'Fraud',
            }),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        t
            .widget<DropdownButtonFormField<String>>(
              find.byType(DropdownButtonFormField<String>),
            )
            .initialValue,
        'Clear',
      );
      await t.tap(find.text('Save contact status'));
      await t.pumpAndSettle();
      expect(api.updates, isEmpty);
      expect(
        find.text('Enter a reason for this internal change.'),
        findsOneWidget,
      );
      await setStatus(t, 'Blocked');
      final reason = find.byWidgetPredicate(
        (v) => v is TextField && v.decoration?.labelText == 'Internal reason *',
      );
      await t.enterText(reason, 'Requested by shop owner');
      await t.tap(find.text('Save contact status'));
      await t.pumpAndSettle();
      expect(find.text('Connection interrupted for test'), findsOneWidget);
      expect(api.customers.first['safetyStatus'], 'Clear');
      expect(
        t.widget<TextField>(reason).controller!.text,
        'Requested by shop owner',
      );
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'status sheet remains scrollable with keyboard and large text on a small phone',
    (t) async {
      t.view.physicalSize = const Size(320, 800);
      t.view.devicePixelRatio = 1;
      t.view.viewInsets = const FakeViewPadding(bottom: 280);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetViewInsets);
      final w = Workspace(ContactStatusGateway());
      await w.load();
      addTearDown(w.dispose);
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(1.5)),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                onPressed: () => editCustomerContactStatus(
                  c,
                  w,
                  const Record({'id': 'c1', 'name': 'Customer'}),
                ),
                child: const Text('Open status'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('Open status'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Save contact status'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.ensureVisible(find.byTooltip('Close contact status'));
      await t.tap(find.byTooltip('Close contact status'));
      await t.pumpAndSettle();
      expect(find.text('Customer contact status'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
}
