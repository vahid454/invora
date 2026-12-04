import 'money.dart';

/// A display/validation model. The hosted server must recalculate at posting.
final class SaleSettlement {
  final Money total;
  final Money actualReceipts;
  final Money financeReceivable;
  final Money customerDue;
  final Money customerCredit;
  const SaleSettlement._(
    this.total,
    this.actualReceipts,
    this.financeReceivable,
    this.customerDue,
    this.customerCredit,
  );

  factory SaleSettlement.calculate({
    required Money subtotal,
    required Money discount,
    required Money cash,
    required Money upi,
    required Money card,
    Money financeReceivable = Money.zero,
    String? financeProvider,
  }) {
    for (final value in [
      subtotal,
      discount,
      cash,
      upi,
      card,
      financeReceivable,
    ]) {
      if (value.isNegative) {
        throw const FormatException('Sale amounts must be nonnegative.');
      }
    }
    if (discount.compareTo(subtotal) > 0) {
      throw const FormatException('Discount cannot exceed the item total.');
    }
    final total = subtotal - discount;
    if (financeReceivable.compareTo(total) > 0) {
      throw const FormatException(
        'Finance amount cannot exceed the discounted total.',
      );
    }
    if (financeReceivable.isPositive &&
        (financeProvider?.trim().isEmpty ?? true)) {
      throw const FormatException('Choose the finance provider.');
    }
    final receipts = cash + upi + card;
    final customerBalance = total - financeReceivable - receipts;
    return SaleSettlement._(
      total,
      receipts,
      financeReceivable,
      customerBalance.positive,
      Money.fromPaise(-customerBalance.paise).positive,
    );
  }
}
