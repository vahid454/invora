import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_plaza/inovra/domain/shop_models.dart';
import 'package:smart_plaza/inovra/data/report_service.dart';
import 'package:smart_plaza/inovra/data/demo_shop_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const customer = ShopCustomer(
    id: 'c',
    name: 'Customer',
    phone: '9999999999',
    address: 'Market Road',
  );
  LedgerEntry entry(
    String id,
    String day,
    String amount,
    LedgerDirection direction,
  ) => LedgerEntry(
    id: id,
    originalDate: BusinessDate.parse(day),
    recordedAt: DateTime.parse(day),
    amount: Money.parse(amount),
    direction: direction,
    note: 'Reference $id',
  );
  final ledger = CustomerLedger.calculate([
    entry('old', '2024-01-01', '5000', LedgerDirection.give),
    entry('paid', '2024-02-01', '3000', LedgerDirection.receive),
    entry('new', '2025-06-06', '4000', LedgerDirection.give),
    entry('paid-again', '2025-06-08', '2500', LedgerDirection.receive),
  ]);
  test('date-filtered collection preserves receipts and exports only matching remaining origins', () {
    final all = [CustomerAccount(customer, ledger)];
    expect(ledger.balance, Money.parse('3500'));
    expect(ledger.oldestUnpaidDate!.iso, '2025-06-06');
    final filtered = LedgerFilter(
      from: DateTime(2025, 6, 1),
      to: DateTime(2025, 6, 30),
    ).apply(all);
    final report = ShopReportService().collection(filtered);
    expect(report.rows, hasLength(1));
    expect(report.rows.single[0], '2025-06-06');
    expect(report.rows.single[3], 'Market Road');
    expect(report.rows.single[5], '3500.00');
    expect(LedgerFilter(to: DateTime(2024, 12, 31)).apply(all), isEmpty);
  });
  test('same customer multiple unpaid dates stay separate without doubling the balance', () {
    final l = CustomerLedger.calculate([
      entry('one', '2024-01-01', '2000', LedgerDirection.give),
      entry('two', '2025-06-06', '4000', LedgerDirection.give),
      entry('receipt', '2025-06-08', '1000', LedgerDirection.receive),
    ]);
    final all = [CustomerAccount(customer, l)];
    final rows = ShopReportService().collection(all).rows;
    expect(rows.map((r) => r[0]), ['2024-01-01', '2025-06-06']);
    expect(rows.map((r) => r[5]), ['1000.00', '4000.00']);
    final filtered = LedgerFilter(from: DateTime(2025)).apply(all);
    expect(filtered.single.ledger.balance, Money.parse('4000'));
    expect(ShopReportService().collection(filtered).rows, hasLength(1));
    expect(
      l.balance,
      Money.parse('5000'),
    ); // Filtering never mutates the actual ledger.
  });
  test('name, amount, balance filters and ordering are deterministic', () {
    final accounts = sampleData().accounts;
    expect(
      const LedgerFilter(
        query: 'Meera',
        minimum: null,
      ).apply(accounts).single.customer.name,
      'Meera Patel',
    );
    expect(
      LedgerFilter(minimum: Money.parse('2100'))
          .apply(accounts)
          .single
          .customer
          .name,
      'Aarav Sharma',
    );
    expect(
      const LedgerFilter(sort: AccountSort.amount)
          .apply(accounts)
          .first
          .customer
          .name,
      'Aarav Sharma',
    );
  });
  test('CSV preserves phone numbers and neutralises spreadsheet formulas', () {
    final report = ReportDocument(
      'Test',
      ['Name', 'Phone'],
      [
        ['=HYPERLINK("bad")', '0987654321'],
      ],
      '',
    );
    final csv = utf8.decode(ShopReportService().csv(report));
    expect(csv, contains("'=HYPERLINK"));
    expect(csv, contains('0987654321'));
    expect(csv, contains('\r\n'));
  });
  test(
    'A4 report and invoice generate locally without downloading fonts',
    () async {
      final data = sampleData();
      const shop = ShopIdentity(
        userId: 'test',
        shopId: 'test',
        name: 'Owner',
        shopName: 'Test shop',
        role: 'owner',
      );
      final pdf = await ShopReportService().pdf(
        ShopReportService().collection(data.accounts),
        shop,
        demo: true,
      );
      final invoice = await ShopReportService().invoice(
        data.sales.first,
        shop,
        demo: true,
      );
      expect(ascii.decode(pdf.take(4).toList()), '%PDF');
      expect(ascii.decode(invoice.take(4).toList()), '%PDF');
      final directory = Directory('build/test-artifacts')
        ..createSync(recursive: true);
      await File('${directory.path}/collection.pdf').writeAsBytes(pdf);
      await File('${directory.path}/invoice.pdf').writeAsBytes(invoice);
    },
  );
  test(
    'phone identity is per physical item, accessories can be received together',
    () {
      StockDraft draft(String category, String identity, int quantity) =>
          StockDraft(
            commandId: 'x',
            name: 'Item',
            category: category,
            brand: '',
            identity: identity,
            color: '',
            storage: '',
            supplier: '',
            note: '',
            quantity: quantity,
            cost: Money.parse('100'),
            price: Money.parse('150'),
            date: DateTime(2026),
          );
      expect(
        () => draft('Mobiles', '350000000000001', 2).validate(),
        throwsFormatException,
      );
      expect(() => draft('Mobiles', '', 1).validate(), throwsFormatException);
      expect(() => draft('Accessories', '', 10).validate(), returnsNormally);
    },
  );
  test(
    'demo receipts update one ledger and repeated commands do not post twice',
    () async {
      final repo = DemoShopRepository();
      final customer = sampleData().customers.first;
      await repo.recordMoney(
        commandId: 'receipt',
        customer: customer,
        amount: Money.parse('500'),
        direction: LedgerDirection.receive,
        date: DateTime.now(),
        note: 'Part payment',
      );
      await repo.recordMoney(
        commandId: 'receipt',
        customer: customer,
        amount: Money.parse('500'),
        direction: LedgerDirection.receive,
        date: DateTime.now(),
        note: 'Part payment',
      );
      final data = await repo.watch().first;
      expect(
        data.accounts
            .firstWhere((a) => a.customer.id == customer.id)
            .ledger
            .balance,
        Money.parse('2000'),
      );
      repo.dispose();
    },
  );
}
