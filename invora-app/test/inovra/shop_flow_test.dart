import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_plaza/inovra/inovra_app.dart';
import 'package:smart_plaza/inovra/data/demo_shop_repository.dart';
import 'package:smart_plaza/inovra/domain/shop_models.dart';

class ReadOnlyLedgerDemo extends DemoShopRepository {
  @override
  bool get supportsLedgerPosting => false;
}

void main() {
  Future<void> fill(WidgetTester tester, String label, String text) async {
    final field = find.widgetWithText(TextFormField, label);
    await tester.ensureVisible(field);
    await tester.enterText(field, text);
    await tester.pump();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'receive accessories without IMEI and see physical units in stock',
    (tester) async {
      final repo = DemoShopRepository();
      await tester.pumpWidget(InovraApp(repository: repo));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NavigationDestination, 'Stock'));
      await tester.pumpAndSettle();
      await tap(tester, 'Receive stock');
      await tester.tap(
        find.widgetWithText(DropdownButtonFormField<String>, 'Category'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Accessories').last);
      await tester.pumpAndSettle();
      await fill(tester, 'Item / model name *', 'Test USB cable');
      await fill(tester, 'Purchase cost *', '100');
      await fill(tester, 'Selling price', '199');
      await fill(tester, 'Quantity *', '3');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tap(tester, 'Add to inventory');
      final data = await repo.watch().first;
      expect(data.stock.where((s) => s.name == 'Test USB cable'), hasLength(3));
      expect(
        data.stock
            .where((s) => s.name == 'Test USB cable')
            .every((s) => s.identity.isEmpty),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'checkout separates finance, discount and unpaid customer share',
    (tester) async {
      final repo = DemoShopRepository();
      await tester.pumpWidget(InovraApp(repository: repo));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NavigationDestination, 'Sell'));
      await tester.pumpAndSettle();
      await tap(tester, 'Galaxy S24 FE');
      await fill(tester, 'Customer name *', 'Test Customer');
      await fill(tester, 'Mobile number *', '9999999999');
      await fill(tester, 'Selling price *', '25500');
      await fill(tester, 'Discount', '300');
      final finance = find.widgetWithText(
        DropdownButtonFormField<String>,
        'Finance provider',
      );
      await tester.ensureVisible(finance);
      await tester.tap(finance);
      await tester.pumpAndSettle();
      await tester.tap(find.text('BAJAJ').last);
      await tester.pumpAndSettle();
      await fill(tester, 'Finance company amount', '22100');
      await fill(tester, 'Cash received', '2100');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tap(tester, 'Review & confirm sale');
      expect(find.text('Review this sale'), findsOneWidget);
      await tap(tester, 'Confirm sale');
      final data = await repo.watch().first;
      final sale = data.sales.first;
      expect(sale.settlement.total, Money.parse('25200'));
      expect(sale.finance, Money.parse('22100'));
      expect(sale.settlement.customerDue, Money.parse('1000'));
      expect(
        data.accounts
            .firstWhere((a) => a.customer.phone == '9999999999')
            .ledger
            .balance,
        Money.parse('1000'),
      );
      expect(data.stock.firstWhere((s) => s.id == 's1').sold, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('a disconnected ledger cannot pretend to post real money', (
    tester,
  ) async {
    await tester.pumpWidget(InovraApp(repository: ReadOnlyLedgerDemo()));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, 'LenDen'));
    await tester.pumpAndSettle();
    await tap(tester, 'Give money');
    await tester.ensureVisible(find.text('Record money given'));
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Record money given'),
    );
    expect(button.onPressed, isNull);
    expect(find.textContaining('cannot post money'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
