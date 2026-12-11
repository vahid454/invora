import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/domain/records.dart';
import 'package:smart_plaza/retail/features/inventory.dart';
import 'package:smart_plaza/retail/features/sales.dart';
import 'package:smart_plaza/retail/features/ledger.dart';
import 'package:smart_plaza/retail/presentation/design.dart';

void main() {
  testWidgets(
    'sale chooses a customer inline, reviews actual payment and posts one invoice',
    (t) async {
      final api = DemoGateway(), w = Workspace(DemoGateway());
      final workspace = Workspace(api);
      await workspace.load();
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: CheckoutPage(
            w: workspace,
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
      await t.tap(find.text('23 · Madhya Pradesh'));
      await t.pumpAndSettle();
      await t.tap(find.text('07 · Delhi').last);
      await t.pumpAndSettle();
      final cash = find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.labelText == 'Cash received now',
      );
      await t.scrollUntilVisible(
        cash,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await t.enterText(cash, '45999.00');
      await t.tap(find.text('Review total & GST'));
      await t.pumpAndSettle();
      expect(find.text('Issue invoice'), findsOneWidget);
      await t.tap(find.text('Issue invoice'));
      await t.pumpAndSettle();
      await t.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Issue invoice'),
        ),
      );
      await t.pumpAndSettle();
      expect(api.sales.length, 1);
      expect(api.sales.single['status'], 'Completed');
      expect(api.sales.single['supplyStateCode'], '07');
      expect(api.sales.single['interstate'], true);
      expect(api.sales.single['outstanding'], '0.00');
      expect(api.units.first['status'], 'Sold');
      expect(find.text('Open / print / share invoice'), findsOneWidget);
      expect(t.takeException(), isNull);
      workspace.dispose();
      w.dispose();
    },
  );
  testWidgets(
    'receive money reduces the same customer account instead of making a second register',
    (t) async {
      final api = DemoGateway();
      final w = Workspace(api);
      await w.load();
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: MoneyPage(w: w, person: Record(api.customers.first)),
        ),
      );
      await t.pumpAndSettle();
      await t.enterText(
        find.byWidgetPredicate(
          (widget) =>
              widget is TextField && widget.decoration?.labelText == 'Amount *',
        ),
        '1000',
      );
      await t.tap(find.text('Confirm entry'));
      await t.pumpAndSettle();
      expect(api.accounts.first['netBalance'], '5300.00');
      expect(api.payments.length, 1);
      expect(api.payments.single['autoAllocate'], true);
      expect(t.takeException(), isNull);
      w.dispose();
    },
  );
  testWidgets('follow-up note saves without a promised date', (t) async {
    final api = RecordingDemo(), w = Workspace(RecordingDemo());
    final workspace = Workspace(api);
    await workspace.load();
    await t.pumpWidget(
      MaterialApp(
        theme: Pro.theme,
        home: FollowUpPage(w: workspace, person: Record(api.customers.first)),
      ),
    );
    await t.pumpAndSettle();
    await t.enterText(
      find.byType(TextField).last,
      'Customer contacted, no payment date agreed',
    );
    await t.tap(find.text('Save follow-up'));
    await t.pumpAndSettle();
    expect(api.followups.single['kind'], 'Note');
    expect(api.followups.single['promiseDate'], isNull);
    expect(t.takeException(), isNull);
    workspace.dispose();
    w.dispose();
  });
  testWidgets('a promise without a date is stopped before any server write', (
    t,
  ) async {
    final api = RecordingDemo();
    final w = Workspace(api);
    await w.load();
    await t.pumpWidget(
      MaterialApp(
        theme: Pro.theme,
        home: FollowUpPage(w: w, person: Record(api.customers.first)),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Note'));
    await t.pumpAndSettle();
    await t.tap(find.text('Promise').last);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'Customer promise');
    await t.tap(find.text('Save follow-up'));
    await t.pumpAndSettle();
    expect(api.followups, isEmpty);
    expect(
      find.text(
        'Choose a promised payment date, or use Note when no date is agreed.',
      ),
      findsOneWidget,
    );
    w.dispose();
  });
  testWidgets(
    'an optional receipt promise records a usable note without posting money twice',
    (t) async {
      final api = RecordingDemo();
      final w = Workspace(api);
      await w.load();
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: MoneyPage(w: w, person: Record(api.customers.first)),
        ),
      );
      await t.pumpAndSettle();
      await t.enterText(
        find.byWidgetPredicate(
          (widget) =>
              widget is TextField && widget.decoration?.labelText == 'Amount *',
        ),
        '100',
      );
      final promiseButton = find.ancestor(
        of: find.text('Promise date (optional)'),
        matching: find.byType(OutlinedButton),
      );
      await t.drag(find.byType(ListView).first, const Offset(0, -360));
      await t.pumpAndSettle();
      await t.ensureVisible(promiseButton);
      await t.pumpAndSettle();
      await t.tap(promiseButton);
      await t.pumpAndSettle();
      await t.tap(find.text('OK').last);
      await t.pumpAndSettle();
      await t.tap(find.text('Confirm entry'));
      await t.pumpAndSettle();
      expect(api.payments.length, 1);
      expect(api.followups.length, 1);
      expect(
        api.followups.single['note'],
        'Payment promise recorded with this money entry.',
      );
      expect(api.followups.single['promiseDate'], isNotNull);
      expect(t.takeException(), isNull);
      w.dispose();
    },
  );
  testWidgets(
    'money form prevents editing while its exact request is being saved',
    (t) async {
      final api = DelayedDemo();
      final w = Workspace(api);
      await w.load();
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: MoneyPage(w: w, person: Record(api.customers.first)),
        ),
      );
      await t.pumpAndSettle();
      await t.enterText(
        find.byWidgetPredicate(
          (widget) =>
              widget is TextField && widget.decoration?.labelText == 'Amount *',
        ),
        '100',
      );
      await t.tap(find.text('Confirm entry'));
      await t.pump();
      expect(
        find.ancestor(
          of: find.byType(Form),
          matching: find.byWidgetPredicate(
            (w) => w is AbsorbPointer && w.absorbing,
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.ancestor(
          of: find.byType(Form),
          matching: find.byWidgetPredicate(
            (w) => w is FocusScope && w.canRequestFocus == false,
          ),
        ),
        findsOneWidget,
      );
      api.release.complete();
      await t.pumpAndSettle();
      expect(api.payments.single['amount'], '100.00');
      expect(t.takeException(), isNull);
      w.dispose();
    },
  );
}

class RecordingDemo extends DemoGateway {
  final List<Json> followups = [];
  @override
  Future<Object?> send(
    String path,
    Json body, {
    String method = 'POST',
    required String key,
  }) async {
    if (path == '/lenden/followups') followups.add(body);
    return super.send(path, body, method: method, key: key);
  }
}

class DelayedDemo extends DemoGateway {
  final release = Completer<void>();
  @override
  Future<Object?> send(
    String path,
    Json body, {
    String method = 'POST',
    required String key,
  }) async {
    if (path == '/payments') await release.future;
    return super.send(path, body, method: method, key: key);
  }
}
