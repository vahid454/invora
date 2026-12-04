import 'package:flutter_test/flutter_test.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/domain/records.dart';

void main() {
  test('checkout preserves agreed downpayment, exact receipts and discount for server quote', () {
    final order = SaleOrder(
      branchId: 'b',
      customerId: 'c',
      date: '2026-11-27',
      supplyState: '23',
      lines: [
        SaleCartLine(
          product: const Record({'id': 'p'}),
          price: Money.parse('25500'),
        ),
      ],
      cash: Money.parse('2100'),
      upi: Money.zero,
      card: Money.zero,
      discount: Money.parse('300'),
      provider: 'BAJAJ',
      downPayment: Money.parse('2400'),
    );
    final json = order.toJson('23');
    expect(json['finance']['customerDownPayment'], '2400.00');
    expect(json['checkoutDiscount'], '300.00');
    expect(json['payments'][0]['amount'], '2100.00');
    expect(json['interstate'], false);
  });
  test('identified devices can never be sold with quantity two', () {
    final line = SaleCartLine(
      product: const Record({'id': 'p'}),
      unitId: 'unit',
      quantity: 2,
      price: Money.parse('100'),
    );
    expect(line.toJson, throwsFormatException);
  });
  test('cross-state invoice payload is explicit and missing place of supply is rejected', () {
    final order = SaleOrder(
      branchId: 'b',
      customerId: 'c',
      date: '2026-11-27',
      supplyState: '07',
      lines: [
        SaleCartLine(
          product: const Record({'id': 'p'}),
          price: Money.parse('118'),
        ),
      ],
      cash: Money.zero,
      upi: Money.zero,
      card: Money.zero,
      discount: Money.zero,
    );
    expect(order.toJson('23')['interstate'], true);
    expect(() => order.toJson(''), throwsFormatException);
  });
  test('training finance example leaves no discounted downpayment in customer register', () async {
    final api = DemoGateway();
    final quote = Record(
      jsonOf(
        await api.preview('/sales/quote', {
          'items': [
            {'unitPrice': '25500.00', 'quantity': 1},
          ],
          'checkoutDiscount': '300.00',
          'payments': [
            {'amount': '2100.00', 'method': 1},
          ],
          'finance': {'customerDownPayment': '2400.00'},
          'supplyStateCode': '23',
          'interstate': false,
        }),
      ),
    );
    expect(quote.money('total'), Money.parse('25200'));
    expect(quote.money('financePending'), Money.parse('23100'));
    expect(quote.money('outstanding'), Money.zero);
  });
  test('reminder recipient comes from the fresh server response and uses a full dialling prefix', () {
    final draft = ReminderDraft.fromApi(
      const Record({'phone': '09876500009', 'message': 'Current due ₹100.00'}),
    );
    expect(draft.whatsapp.path, '/919876500009');
    expect(draft.whatsapp.queryParameters['text'], 'Current due ₹100.00');
    expect(draft.call.path, '+919876500009');
  });
  test('reminder cannot fall back to a stale contact when the server omits the recipient', () {
    expect(
      () =>
          ReminderDraft.fromApi(const Record({'message': 'A balance exists'})),
      throwsFormatException,
    );
  });
}
