import 'package:flutter_test/flutter_test.dart';
import 'package:smart_plaza/invora/domain/money.dart';
import 'package:smart_plaza/invora/domain/ledger.dart';
import 'package:smart_plaza/invora/domain/settlement.dart';

LedgerEntry entry(
  String id,
  String date,
  String amount,
  LedgerDirection direction,
) => LedgerEntry(
  id: id,
  originalDate: BusinessDate.parse(date),
  recordedAt: DateTime.utc(2026, 11, 25),
  direction: direction,
  amount: Money.parse(amount),
);

void main() {
  group('Exact paise', () {
    test('arithmetic does not accumulate floating point error', () {
      var amount = Money.zero;
      for (var i = 0; i < 1000; i++) {
        amount = amount + Money.parse('0.10');
      }
      expect(amount.decimal, '100.00');
      expect((Money.parse('0.10') + Money.parse('0.20')).paise, 30);
    });
    test('rejects malformed, negative payment and excessive precision', () {
      for (final text in [
        '-1',
        '1.001',
        'NaN',
        'Infinity',
        '1e6',
        '',
        '1,000',
        '₹25',
        '1000000000000',
      ]) {
        expect(() => Money.parse(text), throwsFormatException, reason: text);
      }
    });
    test('range is enforced after arithmetic and exact tax rounding', () {
      expect(
        () => Money.fromPaise(Money.maxPaise) + Money.parse('0.01'),
        throwsFormatException,
      );
      final gross = Money.parse('84999');
      final taxable = gross.ratio(100, 118);
      expect(taxable.decimal, '72033.05');
      expect((gross - taxable).decimal, '12965.95');
      expect(
        Money.fromPaise(Money.maxPaise).ratio(100, 100).paise,
        Money.maxPaise,
      );
    });
  });
  group('Customer and finance separation', () {
    test('discounted down payment does not become customer debt', () {
      final result = SaleSettlement.calculate(
        subtotal: Money.parse('25500'),
        discount: Money.parse('300'),
        cash: Money.parse('2100'),
        upi: Money.zero,
        card: Money.zero,
        financeReceivable: Money.parse('23100'),
        financeProvider: 'BAJAJ',
      );
      expect(result.total.decimal, '25200.00');
      expect(result.customerDue, Money.zero);
      expect(result.financeReceivable.decimal, '23100.00');
    });
    test('only unpaid customer share enters LenDen', () {
      final result = SaleSettlement.calculate(
        subtotal: Money.parse('25000'),
        discount: Money.zero,
        cash: Money.parse('1000'),
        upi: Money.zero,
        card: Money.zero,
        financeReceivable: Money.parse('23000'),
        financeProvider: 'BAJAJ',
      );
      expect(result.customerDue.decimal, '1000.00');
      expect(result.actualReceipts.decimal, '1000.00');
    });
    test(
      'split payments and excess receipts preserve real customer credit',
      () {
        final result = SaleSettlement.calculate(
          subtotal: Money.parse('1000'),
          discount: Money.zero,
          cash: Money.parse('400'),
          upi: Money.parse('500'),
          card: Money.parse('300'),
        );
        expect(result.customerDue, Money.zero);
        expect(result.customerCredit.decimal, '200.00');
      },
    );
    test('invalid discount and untagged finance are rejected', () {
      expect(
        () => SaleSettlement.calculate(
          subtotal: Money.parse('100'),
          discount: Money.parse('101'),
          cash: Money.zero,
          upi: Money.zero,
          card: Money.zero,
        ),
        throwsFormatException,
      );
      expect(
        () => SaleSettlement.calculate(
          subtotal: Money.parse('100'),
          discount: Money.zero,
          cash: Money.zero,
          upi: Money.zero,
          card: Money.zero,
          financeReceivable: Money.parse('50'),
        ),
        throwsFormatException,
      );
    });
  });
  group('One ledger and true unpaid dates', () {
    test('settled old borrowing does not age a new borrowing incorrectly', () {
      final ledger = CustomerLedger.calculate([
        entry('new', '2025-06-06', '3000', LedgerDirection.give),
        entry('old', '2024-01-01', '2000', LedgerDirection.give),
        entry('receipt', '2024-02-01', '2000', LedgerDirection.receive),
      ]);
      expect(ledger.lenaHai.decimal, '3000.00');
      expect(ledger.oldestUnpaidDate?.iso, '2025-06-06');
    });
    test('partial receipts preserve each unpaid original amount', () {
      final ledger = CustomerLedger.calculate([
        entry('one', '2024-01-01', '2000', LedgerDirection.give),
        entry('two', '2025-06-06', '3000', LedgerDirection.give),
        entry('pay', '2025-06-10', '2500', LedgerDirection.receive),
      ]);
      expect(ledger.lenaHai.decimal, '2500.00');
      expect(ledger.unpaidOrigins.single.entryId, 'two');
      expect(ledger.unpaidOrigins.single.remaining.decimal, '2500.00');
    });
    test('advance receipt is consumed before creating a later due', () {
      final ledger = CustomerLedger.calculate([
        entry('advance', '2026-01-01', '3000', LedgerDirection.receive),
        entry('charge', '2026-02-01', '2000', LedgerDirection.give),
      ]);
      expect(ledger.denaHai.decimal, '1000.00');
      expect(ledger.oldestUnpaidDate, isNull);
    });
    test('duplicate identities and invalid calendar dates are rejected', () {
      final one = entry('same', '2026-01-01', '20', LedgerDirection.give);
      expect(() => CustomerLedger.calculate([one, one]), throwsFormatException);
      for (final value in [
        '2026-02-30',
        '2025-02-29',
        '2026-13-01',
        '01/01/2024',
      ]) {
        expect(() => BusinessDate.parse(value), throwsFormatException);
      }
    });
    test('flagged customers cannot enter the contact queue', () {
      expect(canContactCustomer(CustomerSafety.clear), isTrue);
      expect(canContactCustomer(CustomerSafety.blocked), isFalse);
      expect(canContactCustomer(CustomerSafety.fraudConcern), isFalse);
    });
  });
}
