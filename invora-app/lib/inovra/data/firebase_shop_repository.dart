import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:crypto/crypto.dart';

import '../domain/shop_models.dart';
import '../domain/shop_repository.dart';

/// Compatibility adapter for existing Smart Plaza records. UI never queries
/// Firestore directly. Standalone money posting waits for the hosted ledger;
/// synthesised legacy sale dues must never be posted a second time on migration.
class FirebaseShopRepository implements ShopRepository {
  final FirebaseFirestore store;
  final FirebaseAuth auth;
  ShopIdentity? _identity;
  FirebaseShopRepository(this.store, this.auth);
  @override
  bool get isDemo => false;
  @override
  bool get supportsLedgerPosting => false;
  @override
  Future<ShopIdentity> identity() async {
    final user = auth.currentUser;
    if (user == null) throw StateError('Please sign in again.');
    if (!user.emailVerified) {
      throw StateError('Verify your email before opening shop records.');
    }
    final row = (await store.collection('users').doc(user.uid).get()).data();
    if (row == null || !['owner', 'shopkeeper'].contains(row['role'])) {
      throw StateError('An approved shop profile is required.');
    }
    final owner = row['role'] == 'owner'
        ? user.uid
        : row['ownerId']?.toString() ?? '';
    if (owner.isEmpty) {
      throw StateError('Ask the owner to connect your staff account.');
    }
    return _identity = ShopIdentity(
      userId: user.uid,
      shopId: owner,
      name: row['username']?.toString() ?? 'Shopkeeper',
      shopName: row['businessName']?.toString() ?? 'Your shop',
      role: row['role'].toString(),
      email: user.email ?? '',
    );
  }

  ShopIdentity get profile =>
      _identity ?? (throw StateError('Load your shop first.'));
  Query<Map<String, dynamic>> get inventory {
    final scoped = store
        .collection('inventory')
        .where('ownerId', isEqualTo: profile.shopId);
    return profile.isOwner
        ? scoped
        : scoped.where('shopkeeper.id', isEqualTo: profile.userId);
  }

  @override
  Stream<ShopData> watch() => inventory.snapshots().map((snapshot) {
    final stock = <StockItem>[];
    final sales = <SaleRecord>[];
    final customers = <String, ShopCustomer>{};
    final entries = <AccountEntry>[];
    for (final doc in snapshot.docs) {
      final d = doc.data();
      final item = StockItem(
        id: doc.id,
        name: _string(d['name'], 'Unnamed item'),
        category: _string(d['category'], 'Mobiles'),
        brand: _string(d['brand']),
        identity: _string(d['imei']),
        color: _string(d['color']),
        storage: _string(d['storage']),
        supplier: _string(d['purchaseParty']),
        note: _string(d['remarks']),
        purchaseDate: _date(d['purchaseDate']),
        cost: _money(d, 'purchasePrice'),
        price: _money(d, 'askingPrice'),
        sold: d['isSold'] == true,
      );
      stock.add(item);
      if (!item.sold) continue;
      final phone = _string(d['customerPhone']);
      // Without a phone there is no reliable customer matching key. Keep old
      // names separate rather than silently combining different people.
      final customerId = phone.isEmpty ? 'legacy-${doc.id}' : 'phone-$phone';
      final customer = ShopCustomer(
        id: customerId,
        name: _string(d['sellParty'], 'Customer details missing'),
        phone: phone,
        otherPhone: _string(d['customerOtherPhone']),
        address: _string(d['customerAddress']),
      );
      customers[customerId] = customer;
      final date = _date(d['sellDate']) ?? _date(d['soldAt']);
      // Missing historical dates are not invented. Preserve the item, and skip
      // the financial projection until its date is reconciled.
      if (date == null) continue;
      final finance = _money(d, 'financeAmount');
      final payment = _money(d, 'paymentAmount');
      final mode = _string(d['paymentMode']);
      final sale = SaleRecord(
        id: doc.id,
        number: _string(
          d['invoiceNumber'],
          'SALE-${doc.id.substring(0, doc.id.length < 8 ? doc.id.length : 8)}',
        ),
        itemId: item.id,
        itemName: item.name,
        identity: item.identity,
        customerId: customerId,
        customerName: customer.name,
        phone: phone,
        address: customer.address,
        date: date,
        subtotal: _money(d, 'sellPrice') + _money(d, 'discount'),
        discount: _money(d, 'discount'),
        cash: d.containsKey('cashPaise')
            ? _money(d, 'cash')
            : (mode == 'Cash' ? payment : Money.zero),
        upi: d.containsKey('upiPaise')
            ? _money(d, 'upi')
            : (mode == 'UPI' ? payment : Money.zero),
        card: d.containsKey('cardPaise')
            ? _money(d, 'card')
            : (mode == 'Cash' || mode == 'UPI' ? Money.zero : payment),
        finance: finance,
        financeProvider: _string(d['financeProvider']),
      );
      // Corrupt historic finance figures must surface as an error, never zero.
      final settlement = sale.settlement;
      sales.add(sale);
      final share = settlement.total - settlement.financeReceivable;
      if (share.isPositive) {
        entries.add(
          AccountEntry(
            customerId,
            LedgerEntry(
              id: '${doc.id}-charge',
              originalDate: BusinessDate.parse(isoDate(date)),
              recordedAt: date,
              direction: LedgerDirection.give,
              amount: share,
              note: '${sale.number} · ${item.name}',
            ),
          ),
        );
      }
      if (settlement.actualReceipts.isPositive) {
        final received = _date(d['paymentDate']) ?? date;
        entries.add(
          AccountEntry(
            customerId,
            LedgerEntry(
              id: '${doc.id}-receipt',
              originalDate: BusinessDate.parse(isoDate(received)),
              recordedAt: received,
              direction: LedgerDirection.receive,
              amount: settlement.actualReceipts,
              note: 'Payment · ${sale.number}',
            ),
          ),
        );
      }
    }
    sales.sort((a, b) => b.date.compareTo(a.date));
    return ShopData(
      stock: stock,
      sales: sales,
      customers: customers.values.toList(),
      entries: entries,
    );
  });

  @override
  Future<void> addStock(StockDraft draft) async {
    draft.validate();
    if (!profile.isOwner) throw StateError('Only the owner can receive stock.');
    if (draft.quantity > 100) {
      throw const FormatException('Receive at most 100 items at a time.');
    }
    final fingerprint = sha256
        .convert(
          utf8.encode(
            jsonEncode({
              'name': draft.name,
              'identity': draft.identity,
              'category': draft.category,
              'brand': draft.brand,
              'color': draft.color,
              'storage': draft.storage,
              'supplier': draft.supplier,
              'note': draft.note,
              'quantity': draft.quantity,
              'cost': draft.cost.paise,
              'price': draft.price.paise,
              'date': isoDate(draft.date),
            }),
          ),
        )
        .toString();
    final first = store.collection('inventory').doc('${draft.commandId}-0');
    final identityRef = draft.identity.isEmpty
        ? null
        : store
              .collection('inventory')
              .doc(
                'identity-${sha256.convert(utf8.encode('${profile.shopId}:${draft.identity.toUpperCase()}'))}',
              );
    await store.runTransaction((tx) async {
      final old = await tx.get(first);
      if (old.exists) {
        if (old.data()?['commandFingerprint'] != fingerprint) {
          throw StateError(
            'This request was already used with different item details.',
          );
        }
        return;
      }
      if (identityRef != null && (await tx.get(identityRef)).exists) {
        throw const FormatException(
          'This IMEI or serial number has already been received.',
        );
      }
      for (var i = 0; i < draft.quantity; i++) {
        final data = <String, dynamic>{
          'name': draft.name,
          'category': draft.category,
          'brand': draft.brand,
          'imei': draft.identity,
          'color': draft.color,
          'storage': draft.storage,
          'purchasePrice': double.parse(draft.cost.decimal),
          'purchasePricePaise': draft.cost.paise,
          'askingPricePaise': draft.price.paise,
          'purchaseDate': isoDate(draft.date),
          'purchaseParty': draft.supplier,
          'remarks': draft.note,
          'createdAt': FieldValue.serverTimestamp(),
          'isSold': false,
          'ownerId': profile.shopId,
          'ownerName': profile.name,
          'commandFingerprint': fingerprint,
        };
        tx.set(
          store.collection('inventory').doc('${draft.commandId}-$i'),
          data,
        );
      }
      if (identityRef != null) {
        // A reservation document cannot appear in stock queries.
        tx.set(identityRef, {
          'reservationOwner': profile.shopId,
          'commandId': draft.commandId,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
    });
  }

  @override
  Future<void> sell(SaleDraft draft) async {
    if (draft.quantity != 1) {
      throw const FormatException('Select one physical stock item per bill.');
    }
    if (draft.customer.name.trim().isEmpty ||
        !RegExp(r'^\+?\d{10,13}$').hasMatch(draft.customer.phone)) {
      throw const FormatException('Enter the customer name and mobile number.');
    }
    final settlement = draft.settlement;
    if (settlement.customerCredit.isPositive) {
      throw const FormatException(
        'Received money exceeds the customer share. Correct the amount before posting.',
      );
    }
    final ref = store.collection('inventory').doc(draft.itemId);
    final fingerprint = sha256
        .convert(
          utf8.encode(
            jsonEncode({
              'item': draft.itemId,
              'name': draft.customer.name,
              'phone': draft.customer.phone,
              'address': draft.customer.address,
              'otherPhone': draft.customer.otherPhone,
              'subtotal': draft.subtotal.paise,
              'discount': draft.discount.paise,
              'cash': draft.cash.paise,
              'upi': draft.upi.paise,
              'card': draft.card.paise,
              'finance': draft.finance.paise,
              'provider': draft.financeProvider,
              'date': isoDate(draft.date),
            }),
          ),
        )
        .toString();
    await store.runTransaction((tx) async {
      final d = (await tx.get(ref)).data();
      if (d == null) {
        throw StateError('This item no longer exists. Refresh stock.');
      }
      final assigned = (d['shopkeeper'] as Map?)?['id'];
      if (d['ownerId'] != profile.shopId ||
          (!profile.isOwner && assigned != profile.userId)) {
        throw StateError('This item is outside your assigned shop stock.');
      }
      if (d['saleCommandId'] == draft.commandId) {
        if (d['saleFingerprint'] != fingerprint) {
          throw StateError(
            'This sale request was already used with different details.',
          );
        }
        return;
      }
      if (d['isSold'] == true) {
        throw StateError(
          'This item was already sold. No second sale was recorded.',
        );
      }
      tx.update(ref, {
        'sellPrice': double.parse(settlement.total.decimal),
        'sellPricePaise': settlement.total.paise,
        'discountPaise': draft.discount.paise,
        'sellDate': isoDate(draft.date),
        'sellParty': draft.customer.name,
        'customerPhone': draft.customer.phone,
        'customerOtherPhone': draft.customer.otherPhone,
        'customerAddress': draft.customer.address,
        'isSold': true,
        'cashPaise': draft.cash.paise,
        'upiPaise': draft.upi.paise,
        'cardPaise': draft.card.paise,
        'financeAmountPaise': draft.finance.paise,
        'financeProvider': draft.financeProvider,
        'paymentAmount': double.parse(settlement.actualReceipts.decimal),
        'paymentAmountPaise': settlement.actualReceipts.paise,
        'paymentMode': 'Split',
        'paymentDate': isoDate(draft.date),
        'soldAt': FieldValue.serverTimestamp(),
        'saleCommandId': draft.commandId,
        'saleFingerprint': fingerprint,
        'invoiceNumber':
            'INV-${isoDate(draft.date).replaceAll('-', '')}-${draft.commandId}',
      });
    });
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
  }) async => throw StateError(
    'Connect the hosted ledger before recording standalone money. No money has been posted.',
  );
  @override
  Future<void> signOut() => auth.signOut();
  @override
  void dispose() {}
}

String _string(Object? v, [String fallback = '']) =>
    v == null || v.toString().isEmpty ? fallback : v.toString();
DateTime? _date(Object? v) =>
    v is Timestamp ? v.toDate() : DateTime.tryParse(v?.toString() ?? '');
Money _money(Map<String, dynamic> data, String name) {
  if (data['${name}Paise'] is int) {
    return Money.fromPaise(data['${name}Paise'] as int);
  }
  final value = data[name];
  if (value == null || value == '') return Money.zero;
  if (value is num) {
    return Money.parse(value.toStringAsFixed(2), allowNegative: true);
  }
  return Money.parse(value.toString(), allowNegative: true);
}
