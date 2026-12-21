import '../../invora/domain/money.dart';
import '../../invora/domain/ledger.dart';
export '../../invora/domain/money.dart';
export '../../invora/domain/ledger.dart' show BusinessDate;

typedef Json = Map<String, dynamic>;

String customerContactStatusLabel(String status) =>
    const {
      'Clear': 'Contact allowed',
      'DoNotContact': 'Do not contact',
      'Blocked': 'Blocked',
      'Blacklist': 'Blocked',
      'Defaulter': 'Defaulter',
      'Fraud': 'Fraud concern',
    }[status] ??
    (status.isEmpty ? 'Contact allowed' : status);

/// Server DTO boundary. Decimal fields arrive as strings, never binary-money
/// calculations; fields absent because of permissions remain absent, not zero.
class Record {
  final Json json;
  const Record(this.json);
  String text(String key, [String fallback = '']) =>
      json[key]?.toString() ?? fallback;
  bool flag(String key) => json[key] == true;
  int integer(String key, [int fallback = 0]) =>
      int.tryParse(text(key)) ?? fallback;
  Money money(String key) => parseMoney(json[key]);
  Money? optionalMoney(String key) => json[key] == null ? null : money(key);
  List<Record> records(String key) => recordsOf(json[key]);
  Record child(String key) => Record(jsonOf(json[key]));
  List<String> strings(String key) =>
      (json[key] as List? ?? []).map((v) => v.toString()).toList();
  String get id => text('id');
  String get name => text('name', text('description', text('displayName')));
}

Json jsonOf(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};
List<Record> recordsOf(Object? value) =>
    (value is List ? value : const []).map((v) => Record(jsonOf(v))).toList();
Money parseMoney(Object? value) {
  if (value == null) return Money.zero;
  return Money.parse(value.toString(), allowNegative: true);
}

String day(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
String today() => day(DateTime.now());

class PageResult {
  final List<Record> items;
  final int page, pageSize, total;
  final Record? summary;
  const PageResult(
    this.items,
    this.page,
    this.pageSize,
    this.total, {
    this.summary,
  });
  factory PageResult.from(Object? response) {
    if (response is List) {
      return PageResult(
        recordsOf(response),
        1,
        response.length,
        response.length,
      );
    }
    final row = Record(jsonOf(response));
    return PageResult(
      row.records('items'),
      row.integer('page', 1),
      row.integer('pageSize', 20),
      row.integer('totalItems'),
      summary: row.json['summary'] is Map ? row.child('summary') : null,
    );
  }
  bool get hasNext => page * pageSize < total;
}

class RetailUser {
  final String id, login, name;
  final bool owner, requiresPasswordChange, lendenCollectionEnabled;
  final List<String> permissions, branches;
  const RetailUser({
    required this.id,
    required this.login,
    required this.name,
    required this.owner,
    this.requiresPasswordChange = false,
    this.lendenCollectionEnabled = false,
    required this.permissions,
    required this.branches,
  });
  factory RetailUser.from(Json value) {
    final r = Record(value);
    return RetailUser(
      id: r.id,
      login: r.text('login'),
      name: r.text('displayName'),
      owner: r.flag('isOwner'),
      requiresPasswordChange: r.flag('requiresPasswordChange'),
      lendenCollectionEnabled: r.flag('lendenCollectionEnabled'),
      permissions: r.strings('permissions'),
      branches: r.strings('branchIds'),
    );
  }
  bool can(String permission) => owner || permissions.contains(permission);
}

class SaleCartLine {
  final Record product;
  final String? unitId;
  final List<String> identities;
  int quantity;
  Money price, discount;
  bool inclusive;
  SaleCartLine({
    required this.product,
    this.unitId,
    this.identities = const [],
    this.quantity = 1,
    required this.price,
    Money? discount,
    this.inclusive = true,
  }) : discount = discount ?? Money.zero;
  Json toJson() {
    if (quantity < 1 || (unitId != null && quantity != 1)) {
      throw const FormatException(
        'Each identified phone must be sold separately.',
      );
    }
    if (price.isNegative ||
        discount.isNegative ||
        discount.compareTo(price.ratio(quantity, 1)) > 0) {
      throw const FormatException('Check the line price and discount.');
    }
    return {
      'productVariantId': product.id,
      'stockUnitId': unitId,
      'quantity': quantity,
      'unitPrice': price.decimal,
      'discount': discount.decimal,
      'taxInclusive': inclusive,
    };
  }
}

class SaleOrder {
  final String branchId, customerId, date, supplyState;
  final String? dueDate;
  final List<SaleCartLine> lines;
  final Money cash, upi, card, discount;
  final String provider, financeReference;
  final Money? downPayment;
  final Json? exchange;
  const SaleOrder({
    required this.branchId,
    required this.customerId,
    required this.date,
    required this.supplyState,
    this.dueDate,
    required this.lines,
    required this.cash,
    required this.upi,
    required this.card,
    required this.discount,
    this.provider = '',
    this.financeReference = '',
    this.downPayment,
    this.exchange,
  });
  Json toJson(String sellerState) {
    if (lines.isEmpty || customerId.isEmpty) {
      throw const FormatException(
        'Choose the customer and add at least one item.',
      );
    }
    BusinessDate.parse(date);
    if (dueDate != null) BusinessDate.parse(dueDate!);
    if (supplyState.isEmpty || sellerState.isEmpty) {
      throw const FormatException(
        'Set the shop and supply states before reviewing GST.',
      );
    }
    for (final m in [
      cash,
      upi,
      card,
      discount,
      if (downPayment != null) downPayment!,
    ]) {
      if (m.isNegative) {
        throw const FormatException('Amounts cannot be negative.');
      }
    }
    if (provider.isNotEmpty && downPayment == null) {
      throw const FormatException(
        'Enter the agreed customer down payment, or zero for full finance.',
      );
    }
    return {
      'branchId': branchId,
      'customerId': customerId,
      'businessDate': date,
      'dueDate': dueDate,
      'supplyStateCode': supplyState,
      'interstate': supplyState != sellerState,
      'items': lines.map((l) => l.toJson()).toList(),
      'checkoutDiscount': discount.decimal,
      'payments': [
        if (cash.isPositive) {'amount': cash.decimal, 'method': 1},
        if (upi.isPositive) {'amount': upi.decimal, 'method': 2},
        if (card.isPositive) {'amount': card.decimal, 'method': 3},
      ],
      'finance': provider.isEmpty
          ? null
          : {
              'provider': provider,
              'reference': financeReference,
              'expectedAmount': '0.00',
              'customerDownPayment': downPayment!.decimal,
            },
      'exchange': exchange,
    };
  }
}

const providers = ['BAJAJ', 'HDBS', 'TVS', 'DMI', 'HomeCredit', 'Chola'];
const methods = {
  1: 'Cash',
  2: 'UPI',
  3: 'Card',
  4: 'Bank transfer',
  5: 'Cheque',
  6: 'Other',
};

/// Recipient and text come from the same freshly authorised server response.
/// A stale list/queue contact must never receive another customer's balance.
class ReminderDraft {
  final String phone, message;
  const ReminderDraft._(this.phone, this.message);
  factory ReminderDraft.fromApi(Record value) {
    var phone = value.text('phone').replaceAll(RegExp(r'\D'), '');
    if (phone.length == 11 && phone.startsWith('0')) phone = phone.substring(1);
    if (phone.length == 10) phone = '91$phone';
    final message = value.text('message');
    if (phone.length < 10 || phone.length > 15 || message.trim().isEmpty) {
      throw const FormatException(
        'The shop did not return a valid current recipient and reminder. Refresh the customer contact before trying again.',
      );
    }
    return ReminderDraft._(phone, message);
  }
  Uri get call => Uri(scheme: 'tel', path: '+$phone');
  Uri get whatsapp => Uri.https('wa.me', '/$phone', {'text': message});
}
