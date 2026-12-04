import 'dart:math';

import '../../invora/domain/ledger.dart';
import '../../invora/domain/money.dart';
import '../../invora/domain/settlement.dart';

export '../../invora/domain/money.dart';
export '../../invora/domain/ledger.dart';
export '../../invora/domain/settlement.dart';

const productCategories = ['Mobiles', 'Electronics', 'Accessories'];
const financeProviders = ['BAJAJ', 'HDBS', 'TVS', 'DMI', 'HomeCredit', 'Chola'];

class ShopIdentity {
  final String userId, shopId, name, shopName, role, email;
  const ShopIdentity({
    required this.userId,
    required this.shopId,
    required this.name,
    required this.shopName,
    required this.role,
    this.email = '',
  });
  bool get isOwner => role == 'owner';
}

class StockItem {
  final String id,
      name,
      category,
      brand,
      identity,
      color,
      storage,
      supplier,
      note;
  final DateTime? purchaseDate;
  final Money cost, price;
  final int quantity;
  final bool sold;
  const StockItem({
    required this.id,
    required this.name,
    this.category = 'Mobiles',
    this.brand = '',
    this.identity = '',
    this.color = '',
    this.storage = '',
    this.supplier = '',
    this.note = '',
    this.purchaseDate,
    required this.cost,
    required this.price,
    this.quantity = 1,
    this.sold = false,
  });
  String get details =>
      [brand, storage, color].where((s) => s.isNotEmpty).join(' · ');
  Money get stockValue => sold ? Money.zero : cost.ratio(quantity, 1);
  bool matches(String query) => '$name $brand $identity $color $storage'
      .toLowerCase()
      .contains(query.trim().toLowerCase());
}

class ShopCustomer {
  final String id,
      name,
      phone,
      otherPhone,
      address,
      companionName,
      companionPhone;
  final CustomerSafety safety;
  const ShopCustomer({
    required this.id,
    required this.name,
    required this.phone,
    this.otherPhone = '',
    this.address = '',
    this.companionName = '',
    this.companionPhone = '',
    this.safety = CustomerSafety.clear,
  });
  bool matches(String query) => '$name $phone $otherPhone'
      .toLowerCase()
      .contains(query.trim().toLowerCase());
}

class AccountEntry {
  final String customerId;
  final LedgerEntry entry;
  final DateTime? promiseDate;
  const AccountEntry(this.customerId, this.entry, {this.promiseDate});
}

class SaleRecord {
  final String id, number, itemId, itemName, identity, customerId, customerName;
  final String phone, address, financeProvider;
  final DateTime date;
  final Money subtotal, discount, cash, upi, card, finance;
  final int quantity;
  const SaleRecord({
    required this.id,
    required this.number,
    required this.itemId,
    required this.itemName,
    this.identity = '',
    required this.customerId,
    required this.customerName,
    this.phone = '',
    this.address = '',
    required this.date,
    required this.subtotal,
    required this.discount,
    required this.cash,
    required this.upi,
    required this.card,
    required this.finance,
    this.financeProvider = '',
    this.quantity = 1,
  });
  SaleSettlement get settlement => SaleSettlement.calculate(
    subtotal: subtotal,
    discount: discount,
    cash: cash,
    upi: upi,
    card: card,
    financeReceivable: finance,
    financeProvider: financeProvider,
  );
}

class CustomerAccount {
  final ShopCustomer customer;
  final CustomerLedger ledger;
  const CustomerAccount(this.customer, this.ledger);
}

class ShopData {
  final List<StockItem> stock;
  final List<SaleRecord> sales;
  final List<ShopCustomer> customers;
  final List<AccountEntry> entries;
  const ShopData({
    this.stock = const [],
    this.sales = const [],
    this.customers = const [],
    this.entries = const [],
  });
  List<CustomerAccount> get accounts => customers
      .map(
        (c) => CustomerAccount(
          c,
          CustomerLedger.calculate(
            entries.where((e) => e.customerId == c.id).map((e) => e.entry),
          ),
        ),
      )
      .where((a) => a.ledger.entries.isNotEmpty)
      .toList();
  Money get stockValue => stock.fold(Money.zero, (s, i) => s + i.stockValue);
  Money get salesValue =>
      sales.fold(Money.zero, (s, i) => s + i.settlement.total);
  Money get receivable =>
      accounts.fold(Money.zero, (s, a) => s + a.ledger.lenaHai);
  Money get credit => accounts.fold(Money.zero, (s, a) => s + a.ledger.denaHai);
}

class StockDraft {
  final String commandId,
      name,
      category,
      brand,
      identity,
      color,
      storage,
      supplier,
      note;
  final int quantity;
  final Money cost, price;
  final DateTime date;
  const StockDraft({
    required this.commandId,
    required this.name,
    required this.category,
    required this.brand,
    required this.identity,
    required this.color,
    required this.storage,
    required this.supplier,
    required this.note,
    required this.quantity,
    required this.cost,
    required this.price,
    required this.date,
  });
  void validate() {
    if (name.trim().isEmpty ||
        quantity < 1 ||
        quantity > 10000 ||
        cost.isNegative ||
        price.isNegative) {
      throw const FormatException(
        'Enter an item name, quantity and valid prices.',
      );
    }
    if (category == 'Mobiles' &&
        (!RegExp(r'^\d{15}$').hasMatch(identity) || quantity != 1)) {
      throw const FormatException(
        'Add each phone separately with its 15-digit IMEI.',
      );
    }
    if (identity.isNotEmpty && quantity != 1) {
      throw const FormatException('Each identified item must have quantity 1.');
    }
  }
}

class SaleDraft {
  final String commandId, itemId;
  final ShopCustomer customer;
  final Money subtotal, discount, cash, upi, card, finance;
  final String financeProvider;
  final int quantity;
  final DateTime date;
  const SaleDraft({
    required this.commandId,
    required this.itemId,
    required this.customer,
    required this.subtotal,
    required this.discount,
    required this.cash,
    required this.upi,
    required this.card,
    required this.finance,
    required this.financeProvider,
    required this.quantity,
    required this.date,
  });
  SaleSettlement get settlement => SaleSettlement.calculate(
    subtotal: subtotal,
    discount: discount,
    cash: cash,
    upi: upi,
    card: card,
    financeReceivable: finance,
    financeProvider: financeProvider,
  );
}

enum AccountSort { oldest, newest, name, amount }

class LedgerFilter {
  final String query, balance;
  final DateTime? from, to;
  final Money? minimum, maximum;
  final AccountSort sort;
  const LedgerFilter({
    this.query = '',
    this.balance = 'To collect',
    this.from,
    this.to,
    this.minimum,
    this.maximum,
    this.sort = AccountSort.oldest,
  });
  List<CustomerAccount> apply(Iterable<CustomerAccount> accounts) {
    final result = <CustomerAccount>[];
    for (final original in accounts) {
      if (!original.customer.matches(query)) continue;
      var account = original;
      if (from != null || to != null) {
        // Filter the remaining origins, after applying receipts across the full
        // ledger. Filtering raw transactions first would erase old payments.
        final origins = original.ledger.unpaidOrigins.where(
          (o) =>
              (from == null ||
                  o.originalDate.iso.compareTo(isoDate(from!)) >= 0) &&
              (to == null || o.originalDate.iso.compareTo(isoDate(to!)) <= 0),
        );
        final entries = origins.map((o) {
          final source = original.ledger.entries.firstWhere(
            (e) => e.id == o.entryId,
          );
          return LedgerEntry(
            id: source.id,
            originalDate: source.originalDate,
            recordedAt: source.recordedAt,
            direction: LedgerDirection.give,
            amount: o.remaining,
            note: source.note,
          );
        }).toList();
        if (entries.isEmpty) continue;
        account = CustomerAccount(
          original.customer,
          CustomerLedger.calculate(entries),
        );
      }
      final amount = account.ledger.balance;
      if (balance == 'To collect' && !amount.isPositive) continue;
      if (balance == 'Credit' && !amount.isNegative) continue;
      if (minimum != null && amount.absolute.compareTo(minimum!) < 0) continue;
      if (maximum != null && amount.absolute.compareTo(maximum!) > 0) continue;
      result.add(account);
    }
    result.sort((a, b) {
      final ad = a.ledger.oldestUnpaidDate?.iso ?? '9999';
      final bd = b.ledger.oldestUnpaidDate?.iso ?? '9999';
      final order = switch (sort) {
        AccountSort.oldest => ad.compareTo(bd),
        AccountSort.newest => bd.compareTo(ad),
        AccountSort.name => a.customer.name.toLowerCase().compareTo(
          b.customer.name.toLowerCase(),
        ),
        AccountSort.amount => b.ledger.balance.compareTo(a.ledger.balance),
      };
      return order != 0 ? order : a.customer.id.compareTo(b.customer.id);
    });
    return result;
  }
}

String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String newCommandId() {
  const alphabet =
      '0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ';
  final random = Random.secure();
  return List.generate(
    20,
    (_) => alphabet[random.nextInt(alphabet.length)],
  ).join();
}
