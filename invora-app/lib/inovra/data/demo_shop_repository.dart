import 'dart:async';

import '../domain/shop_models.dart';
import '../domain/shop_repository.dart';

/// Explicit, isolated design demo. Never touches Firebase or real shop records.
class DemoShopRepository implements ShopRepository {
  final _changes = StreamController<ShopData>.broadcast();
  late ShopData _data = sampleData();
  final _commands = <String>{};
  @override
  bool get isDemo => true;
  @override
  bool get supportsLedgerPosting => true;
  @override
  Future<ShopIdentity> identity() async => const ShopIdentity(
    userId: 'demo',
    shopId: 'demo',
    name: 'Shop owner',
    shopName: 'Sample Electronics',
    role: 'owner',
    email: 'Demo account',
  );
  @override
  Stream<ShopData> watch() async* {
    yield _data;
    yield* _changes.stream;
  }

  void _publish(ShopData value) {
    _data = value;
    _changes.add(value);
  }

  @override
  Future<void> addStock(StockDraft d) async {
    d.validate();
    if (!_commands.add(d.commandId)) return;
    if (d.identity.isNotEmpty &&
        _data.stock.any((s) => s.identity == d.identity)) {
      _commands.remove(d.commandId);
      throw const FormatException(
        'This identity already exists in demo stock.',
      );
    }
    final added = List.generate(
      d.quantity,
      (i) => StockItem(
        id: '${d.commandId}-$i',
        name: d.name,
        category: d.category,
        brand: d.brand,
        identity: d.identity,
        color: d.color,
        storage: d.storage,
        supplier: d.supplier,
        note: d.note,
        cost: d.cost,
        price: d.price,
        purchaseDate: d.date,
      ),
    );
    _publish(
      ShopData(
        stock: [...added, ..._data.stock],
        sales: _data.sales,
        customers: _data.customers,
        entries: _data.entries,
      ),
    );
  }

  @override
  Future<void> sell(SaleDraft d) async {
    if (_commands.contains(d.commandId)) return;
    final item = _data.stock.firstWhere((s) => s.id == d.itemId);
    if (item.sold) throw StateError('This item is already sold.');
    final result = d.settlement;
    if (result.customerCredit.isPositive) {
      throw const FormatException(
        'Received amount exceeds the customer share.',
      );
    }
    _commands.add(d.commandId);
    final sale = SaleRecord(
      id: d.commandId,
      number: 'DEMO-${_data.sales.length + 1}',
      itemId: item.id,
      itemName: item.name,
      identity: item.identity,
      customerId: d.customer.id,
      customerName: d.customer.name,
      phone: d.customer.phone,
      address: d.customer.address,
      date: d.date,
      subtotal: d.subtotal,
      discount: d.discount,
      cash: d.cash,
      upi: d.upi,
      card: d.card,
      finance: d.finance,
      financeProvider: d.financeProvider,
    );
    final entries = [..._data.entries];
    final share = result.total - result.financeReceivable;
    if (share.isPositive) {
      entries.add(
        _entry(
          d.customer.id,
          '${d.commandId}-give',
          share,
          LedgerDirection.give,
          d.date,
          '${sale.number} · ${item.name}',
        ),
      );
    }
    if (result.actualReceipts.isPositive) {
      entries.add(
        _entry(
          d.customer.id,
          '${d.commandId}-received',
          result.actualReceipts,
          LedgerDirection.receive,
          d.date,
          'Payment · ${sale.number}',
        ),
      );
    }
    _publish(
      ShopData(
        stock: _data.stock
            .map(
              (s) => s.id == item.id
                  ? StockItem(
                      id: s.id,
                      name: s.name,
                      category: s.category,
                      brand: s.brand,
                      identity: s.identity,
                      color: s.color,
                      storage: s.storage,
                      cost: s.cost,
                      price: s.price,
                      purchaseDate: s.purchaseDate,
                      sold: true,
                    )
                  : s,
            )
            .toList(),
        sales: [sale, ..._data.sales],
        customers: [
          ..._data.customers.where((c) => c.id != d.customer.id),
          d.customer,
        ],
        entries: entries,
      ),
    );
  }

  @override
  Future<void> recordMoney({
    required String commandId,
    required ShopCustomer customer,
    required Money amount,
    required LedgerDirection direction,
    required DateTime date,
    required String note,
    DateTime? promiseDate,
  }) async {
    if (!amount.isPositive) {
      throw const FormatException('Enter an amount greater than zero.');
    }
    if (direction == LedgerDirection.give &&
        customer.safety != CustomerSafety.clear) {
      throw StateError(
        'New credit is blocked for this customer. You can still receive money.',
      );
    }
    if (!_commands.add(commandId)) return;
    _publish(
      ShopData(
        stock: _data.stock,
        sales: _data.sales,
        customers: [
          ..._data.customers.where((c) => c.id != customer.id),
          customer,
        ],
        entries: [
          ..._data.entries,
          AccountEntry(
            customer.id,
            LedgerEntry(
              id: commandId,
              originalDate: BusinessDate.parse(isoDate(date)),
              recordedAt: DateTime.now(),
              direction: direction,
              amount: amount,
              note: note,
            ),
            promiseDate: promiseDate,
          ),
        ],
      ),
    );
  }

  @override
  Future<void> signOut() async {}
  @override
  void dispose() {
    _changes.close();
  }
}

AccountEntry _entry(
  String c,
  String id,
  Money amount,
  LedgerDirection direction,
  DateTime date,
  String note,
) => AccountEntry(
  c,
  LedgerEntry(
    id: id,
    originalDate: BusinessDate.parse(isoDate(date)),
    recordedAt: date,
    direction: direction,
    amount: amount,
    note: note,
  ),
);

ShopData sampleData() {
  final now = DateTime.now();
  final day = DateTime(now.year, now.month, now.day);
  final customers = [
    const ShopCustomer(
      id: 'c1',
      name: 'Aarav Sharma',
      phone: '0000000001',
      address: 'Sample address · Market Road',
      companionName: 'Rohan Sharma',
      companionPhone: '0000000004',
    ),
    const ShopCustomer(
      id: 'c2',
      name: 'Meera Patel',
      phone: '0000000002',
      address: 'Sample address · Station Road',
    ),
    const ShopCustomer(
      id: 'c3',
      name: 'Kabir Khan',
      phone: '0000000003',
      safety: CustomerSafety.blocked,
    ),
  ];
  final stock = [
    StockItem(
      id: 's1',
      name: 'Galaxy S24 FE',
      category: 'Mobiles',
      brand: 'Samsung',
      identity: '350000000000001',
      color: 'Graphite',
      storage: '8 / 256 GB',
      cost: Money.parse('42999'),
      price: Money.parse('45999'),
      purchaseDate: day.subtract(const Duration(days: 7)),
    ),
    StockItem(
      id: 's2',
      name: 'iPhone 16',
      brand: 'Apple',
      identity: '350000000000002',
      color: 'Ultramarine',
      storage: '8 / 128 GB',
      cost: Money.parse('64999'),
      price: Money.parse('69999'),
      purchaseDate: day.subtract(const Duration(days: 4)),
    ),
    StockItem(
      id: 's3',
      name: 'AirPods 4',
      brand: 'Apple',
      category: 'Electronics',
      identity: 'DEMO-AP4-001',
      color: 'White',
      cost: Money.parse('10900'),
      price: Money.parse('12900'),
      purchaseDate: day.subtract(const Duration(days: 3)),
    ),
    StockItem(
      id: 's4',
      name: 'Clear protective case',
      category: 'Accessories',
      cost: Money.parse('140'),
      price: Money.parse('299'),
      purchaseDate: day,
    ),
    StockItem(
      id: 's5',
      name: '33W USB-C charger',
      category: 'Accessories',
      brand: 'Mi',
      cost: Money.parse('599'),
      price: Money.parse('899'),
      purchaseDate: day,
    ),
    StockItem(
      id: 's6',
      name: 'OPPO A6',
      brand: 'OPPO',
      identity: '350000000000003',
      color: 'White',
      storage: '6 / 128 GB',
      cost: Money.parse('14500'),
      price: Money.parse('16999'),
      purchaseDate: day.subtract(const Duration(days: 12)),
      sold: true,
    ),
  ];
  final sales = [
    SaleRecord(
      id: 'sale1',
      number: 'DEMO-001',
      itemId: 's6',
      itemName: 'OPPO A6',
      identity: '350000000000003',
      customerId: 'c1',
      customerName: customers.first.name,
      phone: customers.first.phone,
      address: customers.first.address,
      date: day.subtract(const Duration(days: 2)),
      subtotal: Money.parse('16999'),
      discount: Money.parse('499'),
      cash: Money.parse('2000'),
      upi: Money.zero,
      card: Money.zero,
      finance: Money.parse('12000'),
      financeProvider: 'BAJAJ',
    ),
  ];
  final entries = [
    _entry(
      'c1',
      'a1',
      Money.parse('4500'),
      LedgerDirection.give,
      day.subtract(const Duration(days: 60)),
      'Earlier purchase',
    ),
    _entry(
      'c1',
      'a2',
      Money.parse('4500'),
      LedgerDirection.receive,
      day.subtract(const Duration(days: 40)),
      'Earlier purchase settled',
    ),
    _entry(
      'c1',
      'a3',
      Money.parse('4500'),
      LedgerDirection.give,
      sales.first.date,
      'DEMO-001 · OPPO A6 customer share',
    ),
    _entry(
      'c1',
      'a4',
      Money.parse('2000'),
      LedgerDirection.receive,
      sales.first.date,
      'Down payment received',
    ),
    _entry(
      'c2',
      'b1',
      Money.parse('3000'),
      LedgerDirection.give,
      day.subtract(const Duration(days: 18)),
      'Old register due',
    ),
    _entry(
      'c2',
      'b2',
      Money.parse('1000'),
      LedgerDirection.receive,
      day.subtract(const Duration(days: 6)),
      'Part payment',
    ),
    _entry(
      'c3',
      'c1',
      Money.parse('1800'),
      LedgerDirection.give,
      day.subtract(const Duration(days: 30)),
      'Previous register due',
    ),
  ];
  return ShopData(
    stock: stock,
    sales: sales,
    customers: customers,
    entries: entries,
  );
}
