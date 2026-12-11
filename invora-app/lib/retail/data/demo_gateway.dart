import 'dart:convert';
import 'dart:typed_data';

import 'package:pdf/widgets.dart' as pdf;

import '../domain/gateway.dart';
import '../domain/contact_import.dart';
import '../domain/records.dart';

/// Disposable, explicitly labelled training workspace. Never connects to live
/// data or sends reminders. Authoritative production calculations are server-side.
class DemoGateway implements RetailGateway {
  @override
  bool get isDemo => true;
  @override
  Uri? get endpoint => null;
  @override
  RetailUser? get user => const RetailUser(
    id: 'demo-owner',
    login: 'demo',
    name: 'Demo Owner',
    owner: true,
    permissions: [],
    branches: ['main'],
  );
  final Map<String, Object?> completed = {};
  final List<Json> customers = [
    {
      'id': 'c1',
      'name': 'Vahid Mansuri',
      'phone': '9876500001',
      'alternatePhone': '9876500002',
      'address': 'Main Market, Bhopal',
      'stateCode': '23',
      'safetyStatus': 'Clear',
    },
    {
      'id': 'c2',
      'name': 'Arjun Singh',
      'phone': '9876500003',
      'address': 'Station Road, Bhopal',
      'stateCode': '23',
      'safetyStatus': 'Clear',
    },
  ];
  final List<Json> products = [
    {
      'id': 'p1',
      'name': 'Galaxy S24 FE',
      'brand': 'Samsung',
      'category': 'Mobile',
      'hsn': '85171300',
      'sku': 'SAM-S24FE',
      'serialized': true,
      'requiresImei': true,
      'sellingPrice': '45999.00',
      'mrp': '49999.00',
      'ram': '8 GB',
      'storage': '128 GB',
      'color': 'Blue',
      'taxRateId': 'tax18',
      'rate': '18.00',
      'warrantyMonths': 12,
    },
    {
      'id': 'p2',
      'name': 'USB-C Charger 25W',
      'brand': 'Samsung',
      'category': 'Accessories',
      'hsn': '85044090',
      'sku': 'CHARGER25',
      'serialized': false,
      'requiresImei': false,
      'sellingPrice': '899.00',
      'mrp': '1199.00',
      'taxRateId': 'tax18',
      'rate': '18.00',
      'warrantyMonths': 12,
    },
  ];
  final List<Json> units = [
    {
      'id': 'u1',
      'productVariantId': 'p1',
      'branchId': 'main',
      'description': 'Samsung Galaxy S24 FE 8 GB 128 GB Blue',
      'sku': 'SAM-S24FE',
      'condition': 'New',
      'status': 'InStock',
      'identifiers': ['IMEI: 356789012345678'],
      'purchaseValue': '38999.00',
      'cost': '33049.15',
      'sellingPrice': '45999.00',
      'receivedAtUtc': '2026-11-20T10:00:00Z',
    },
  ];
  final List<Json> bulk = [
    {
      'id': 'b1',
      'productVariantId': 'p2',
      'name': 'USB-C Charger 25W',
      'brand': 'Samsung',
      'category': 'Accessories',
      'quantity': 24,
      'sellingPrice': '899.00',
      'purchaseValue': '13200.00',
    },
  ];
  final List<Json> sales = [],
      purchases = [],
      payments = [],
      expenses = [],
      transfers = [],
      staff = [];
  final Map<String, Json> correctedDues = {};
  final List<Json> dueCorrections = [];
  final List<Json> ledgerFollowups = [];
  final List<Json> accounts = [
    {
      'id': 'c1',
      'name': 'Vahid Mansuri',
      'phone': '9876500001',
      'alternatePhone': '9876500002',
      'address': 'Main Market, Bhopal',
      'netBalance': '6300.00',
      'lenaHai': '6300.00',
      'denaHai': '0.00',
      'originalDate': '2026-10-12',
      'firstOriginalDate': '2026-10-12',
      'safetyStatus': 'Clear',
    },
    {
      'id': 'c2',
      'name': 'Arjun Singh',
      'phone': '9876500003',
      'address': 'Station Road, Bhopal',
      'netBalance': '4000.00',
      'lenaHai': '4000.00',
      'denaHai': '0.00',
      'originalDate': '2026-11-01',
      'firstOriginalDate': '2026-11-01',
      'safetyStatus': 'Clear',
    },
  ];
  final List<Json> categories = [
    {'id': 'cat1', 'name': 'Mobile', 'group': 'Mobile', 'requiresImei': true},
    {
      'id': 'cat2',
      'name': 'Electronics',
      'group': 'Electronics',
      'requiresImei': false,
    },
    {
      'id': 'cat3',
      'name': 'Accessories',
      'group': 'Accessories',
      'requiresImei': false,
    },
  ];
  final List<Json> brands = [
    for (final name in [
      'Apple',
      'Samsung',
      'Realme',
      'Oppo',
      'Redmi',
      'Poco',
      'Honor',
      'Moto',
      'Tecno',
      'Infinix',
    ])
      {'name': name},
  ];
  Json settings = {
    'legalName': 'Invora Demo Store',
    'address': 'Main Market, Bhopal',
    'phone': '07550000000',
    'stateCode': '23',
    'gstRegistered': true,
    'compositionDealer': false,
    'gstin': '23ABCDE1234F1Z5',
  };
  final List<Json> quotations = [];
  final List<Json> repairs = [
    {
      'id': 'repair-demo',
      'revision': 1,
      'branchId': 'main',
      'customerId': 'c1',
      'customerName': 'Vahid Mansuri',
      'phone': '9876500001',
      'model': 'Galaxy S24 FE',
      'number': 'R-DEMO-001',
      'reportedIssue': 'Charging port inspection',
      'status': 'Received',
      'estimate': '590.00',
      'businessDate': today(),
      'createdAtUtc': DateTime.now().toIso8601String(),
      'parts': <Json>[],
      'photos': <Json>[],
      'events': <Json>[],
    },
  ];
  final List<Json> shifts = [], approvals = [];
  int sequence = 10;
  @override
  Future<bool> restore() async => true;
  @override
  Future<void> login(String login, String password) async {}
  @override
  Future<void> logout() async {}
  @override
  void dispose() {}
  @override
  Future<List<Json>> pending() async => [];
  @override
  Future<Object?> retryPending(String id) async => null;
  Object page(List<Json> values, Json q) {
    var rows = values.where((r) {
      final s = (q['search'] ?? '').toString().toLowerCase();
      return (s.isEmpty || r.values.join(' ').toLowerCase().contains(s)) &&
          (q['productVariantId'] == null ||
              r['productVariantId'] == q['productVariantId']) &&
          (q['status'] == null ||
              q['status'] == '' ||
              r['status'] == q['status']);
    }).toList();
    final p = int.tryParse('${q['page']}') ?? 1,
        size = int.tryParse('${q['pageSize']}') ?? 20;
    return {
      'items': rows.skip((p - 1) * size).take(size).toList(),
      'totalItems': rows.length,
      'page': p,
      'pageSize': size,
    };
  }

  List<Json> ledgerRows(Json q) {
    final query = '${q['search'] ?? ''}'.trim().toLowerCase();
    final rows = <Json>[];
    for (final a in accounts) {
      final balance = parseMoney(a['netBalance']);
      if ((q['filter'] == 'owed' && !balance.isPositive) ||
          (q['filter'] == 'credit' && !balance.isNegative)) {
        continue;
      }
      final sources = recordsOf(a['origins']).isEmpty
          ? <Json>[
              {
                'id': '${a['id']}-origin-0',
                'partyId': a['id'],
                'branchId': 'main',
                'revision': 0,
                'kind': 'OpeningDue',
                'debit': a['originalAmount'] ?? a['lenaHai'],
                'credit': '0.00',
                'businessDate': a['originalDate'],
                'remaining': a['lenaHai'],
                'originalAmount': a['originalAmount'] ?? a['lenaHai'],
                'note': a['notes'] ?? 'Phone down payment remaining',
              },
            ]
          : recordsOf(a['origins']).map((r) => r.json).toList();
      final matching = sources.where((o) {
        final text = [...a.values, ...o.values].join(' ').toLowerCase();
        final digits = query
            .replaceAll(RegExp(r'\D'), '')
            .replaceFirst(RegExp(r'^91(?=\d{10}$)'), '');
        final numeric = RegExp(r'^[+\d\s().-]+$').hasMatch(query);
        final match =
            query.isEmpty ||
            (numeric
                ? [a['phone'], a['alternatePhone'], a['companionPhone']].any(
                    (p) => '$p'.replaceAll(RegExp(r'\D'), '').contains(digits),
                  )
                : query.split(RegExp(r'\s+')).every(text.contains));
        return match &&
            (q['originalFrom'] == null ||
                '${o['businessDate']}'.compareTo('${q['originalFrom']}') >=
                    0) &&
            (q['originalTo'] == null ||
                '${o['businessDate']}'.compareTo('${q['originalTo']}') <= 0);
      }).toList();
      if (matching.isEmpty) continue;
      final total = matching.fold(
        Money.zero,
        (n, o) => n + parseMoney(o['remaining']),
      );
      if (q['amountMin'] != null &&
          '${q['amountMin']}'.isNotEmpty &&
          total.paise < parseMoney(q['amountMin']).paise) {
        continue;
      }
      if (q['amountMax'] != null &&
          '${q['amountMax']}'.isNotEmpty &&
          total.paise > parseMoney(q['amountMax']).paise) {
        continue;
      }
      rows.add({
        ...a,
        'origins': matching,
        'netBalance': total.decimal,
        'accountNetBalance': a['netBalance'],
        'lenaHai': total.decimal,
        'filteredSources': total.paise != balance.paise,
        'originalDate': matching.first['businessDate'],
        'firstOriginalDate': matching.first['businessDate'],
      });
    }
    rows.sort((a, b) {
      final order = q['sortBy'] == 'amount'
          ? parseMoney(a['netBalance']).paise
                .compareTo(parseMoney(b['netBalance']).paise)
          : '${a[q['sortBy'] ?? 'originalDate']}'.compareTo(
              '${b[q['sortBy'] ?? 'originalDate']}',
            );
      return q['sortDirection'] == 'desc' ? -order : order;
    });
    return rows;
  }

  @override
  Future<Object?> get(String path, {Json query = const {}}) async {
    if (path == '/licensing/status') {
      return {
        'price': '499.00',
        'currency': 'INR',
        'status': 'Setup',
        'paymentsReady': false,
        'writeAllowed': true,
        'enforced': false,
        'canPay': false,
        'history': <Json>[],
        'supportEmail': 'vahidmansuri702@gmail.com',
      };
    }
    if (path == '/workspace/bootstrap') {
      final values = await Future.wait([
        get('/business/'),
        get('/branches/'),
        get('/billing-context'),
        get('/gst-states'),
      ]);
      return {
        'business': values[0],
        'branches': values[1],
        'billing': values[2],
        'states': values[3],
      };
    }
    if (path == '/catalog/lookups') {
      final values = await Future.wait([
        get('/categories'),
        get('/brands'),
        get('/tax-rates'),
      ]);
      return {'categories': values[0], 'brands': values[1], 'taxes': values[2]};
    }
    if (path == '/dashboard/actions') return {'actions': <Json>[]};
    if (path == '/inventory/groups') {
      final rows = recordsOf(
        jsonOf(await get('/inventory/stock', query: query))['items'],
      );
      return page([
        for (final p in products.where(
          (p) => rows.any((r) => r.text('productVariantId') == p['id']),
        ))
          {
            ...p,
            'kind': 'group',
            'totalQuantity': rows
                .where((r) => r.text('productVariantId') == p['id'])
                .fold<int>(0, (n, r) => n + r.integer('quantity', 1)),
            'availableQuantity': rows
                .where(
                  (r) =>
                      r.text('productVariantId') == p['id'] &&
                      r.text('status') == 'InStock',
                )
                .fold<int>(0, (n, r) => n + r.integer('quantity', 1)),
            'soldQuantity': 0,
          },
      ], query);
    }
    if (path == '/repairs/technicians') {
      return [
        {'id': 'demo-owner', 'name': 'Demo Owner'},
      ];
    }
    if (path == '/repairs') return page(repairs, query);
    if (path.startsWith('/repairs/')) {
      return repairs.firstWhere((r) => r['id'] == path.split('/')[2]);
    }
    if (path == '/shifts') return page(shifts, query);
    if (path == '/approvals/status') {
      final pending = approvals.where((r) => r['status'] == 'Pending').toList();
      return {
        'pending': pending.length,
        'collectionAttempts': pending
            .where((r) => r['kind'] == 'CollectionAttempt')
            .length,
        'latestAtUtc': pending.lastOrNull?['createdAtUtc'] ?? '',
      };
    }
    if (path == '/approvals') return page(approvals, query);
    if (path == '/sync/status') {
      return {
        'firebase': 'Demo only',
        'sheets': 'not_connected',
        'backup': 'not_configured',
        'offsite': 'not_configured',
      };
    }
    if (path == '/business/') {
      return {
        'id': 'demo',
        'tradeName': 'Invora Demo Store',
        'currency': 'INR',
        'timeZone': 'Asia/Kolkata',
        'financialYearStartMonth': 4,
      };
    }
    if (path == '/branches/') {
      return [
        {'id': 'main', 'code': 'MAIN', 'name': 'Main shop', 'isActive': true},
      ];
    }
    if (path == '/billing-context') {
      return {
        'stateCode': settings['stateCode'],
        'gstRegistered': settings['gstRegistered'],
        'compositionDealer': false,
      };
    }
    if (path == '/gst-states') {
      return [
        {'code': '23', 'name': 'Madhya Pradesh'},
        {'code': '27', 'name': 'Maharashtra'},
        {'code': '07', 'name': 'Delhi'},
      ];
    }
    if (path == '/categories') return categories;
    if (path == '/brands') return brands;
    if (path == '/tax-rates') {
      return [
        {'id': 'tax18', 'name': 'GST 18%', 'rate': '18.00', 'cessRate': '0.00'},
        {'id': 'tax0', 'name': 'Exempt', 'rate': '0.00', 'cessRate': '0.00'},
      ];
    }
    if (path == '/settings') return settings;
    if (path == '/accessory-billing-defaults') {
      return [
        {'category': 'Accessories', 'hsn': '85044090', 'taxRateId': 'tax18'},
      ];
    }
    if (path == '/products') return page(products, query);
    if (path.startsWith('/products/')) {
      return products.firstWhere(
        (r) => r['id'] == path.split('/').last,
        orElse: () => products.first,
      );
    }
    if (path == '/inventory/stock') {
      final rows = [
        for (final u in units) {...u, 'kind': 'unit'},
        for (final b in bulk)
          {
            ...b,
            'kind': 'quantity',
            'status': (b['quantity'] as int) > 0 ? 'InStock' : 'OutOfStock',
          },
      ];
      return page(
        rows
            .where(
              (r) =>
                  (query['status'] == null ||
                      query['status'] == '' ||
                      r['status'] == query['status']) &&
                  (query['stockKind'] == null ||
                      r['kind'] == query['stockKind']) &&
                  (query['availableOnly'] != true ||
                      r['status'] == 'InStock') &&
                  (query['category'] == null ||
                      query['category'] == '' ||
                      r['category'] == query['category']) &&
                  (query['brand'] == null ||
                      query['brand'] == '' ||
                      r['brand'] == query['brand']),
            )
            .toList(),
        query,
      );
    }
    if (path == '/inventory') {
      return page(
        units
            .where(
              (u) =>
                  query['status'] == null ||
                  query['status'] == '' ||
                  u['status'] == query['status'],
            )
            .toList(),
        query,
      );
    }
    if (path == '/inventory/balances') return page(bulk, query);
    if (path.endsWith('/details') && path.startsWith('/inventory/')) {
      final unit = units.firstWhere((u) => u['id'] == path.split('/')[2]);
      final model = products.firstWhere(
        (p) => p['id'] == unit['productVariantId'],
      );
      return {
        'unit': {
          ...unit,
          ...{
            'name': model['name'],
            'brand': model['brand'],
            'category': model['category'],
            'hsn': model['hsn'],
            'rate': model['rate'],
          },
        },
        'model': model,
        'current': {
          ...unit,
          'brand': model['brand'],
          'category': model['category'],
          'hsn': model['hsn'],
          'rate': model['rate'],
          'ram': '8 GB',
          'storage': '128 GB',
          'color': 'Blue',
          'condition': 'New',
          'notes': '',
        },
        'revision': 0,
        'canEdit': true,
        'history': [],
      };
    }
    if (path == '/inventory/scan') {
      return {
        'description': units.first['description'],
        'kind': 'unit',
        'id': 'u1',
        'stockUnitId': 'u1',
        'productVariantId': 'p1',
      };
    }
    if (path == '/customers') return page(customers, query);
    if (path == '/suppliers') {
      return page([
        {
          'id': 's1',
          'name': 'Metro Distributors',
          'phone': '9876500010',
          'stateCode': '23',
          'address': 'Wholesale Market, Bhopal',
        },
      ], query);
    }
    if (path.contains('/ledger')) {
      final id = path.split('/')[2];
      final a = ledgerRows({}).where((a) => a['id'] == id).firstOrNull;
      return page([
        for (final e in recordsOf(a?['origins']))
          {...e.json, ...?correctedDues[e.id]},
      ], query);
    }
    if (path.startsWith('/lenden/entries/') && path.endsWith('/corrections')) {
      final id = path.split('/')[3];
      final row = ledgerRows({})
          .expand((a) => recordsOf(a['origins']))
          .where((e) => e.id == id)
          .firstOrNull;
      if (row == null) {
        throw const RetailFailure('This demo due was not found.');
      }
      final e = Record({...row.json, ...?correctedDues[id]});
      final account = accounts.firstWhere((a) => a['id'] == e.text('partyId'));
      return {
        'entry': e.json,
        'customerName': account['name'],
        'accountBalance': account['netBalance'],
        'accountRevision': account['revision'] ?? 0,
        'remaining': e.money('remaining').decimal,
        'applied': (e.money('debit') - e.money('remaining')).decimal,
        'history': dueCorrections
            .where((c) => c['entryId'] == id)
            .toList()
            .reversed
            .toList(),
      };
    }
    if (path.contains('/followups')) {
      return page(
        ledgerFollowups
            .where((n) => n['customerId'] == path.split('/')[2])
            .toList(),
        query,
      );
    }
    if (path.endsWith('/open-dues')) {
      final customerId = path.split('/')[2];
      final account = ledgerRows({'filter': 'owed'})
          .where((a) => a['id'] == customerId)
          .firstOrNull;
      return {
        'items': [
          for (final (i, e) in recordsOf(account?['origins']).indexed)
            {
              ...e.json,
              'id': e.id.isEmpty ? '$customerId-origin-$i' : e.id,
              'label': e.text('note', 'Customer due'),
            },
        ],
      };
    }
    if (path.startsWith('/customers/') && !path.contains('statement')) {
      return {
        'party': customers.firstWhere(
          (r) => r['id'] == path.split('/')[2],
          orElse: () => customers.first,
        ),
        'balance': '6300.00',
        'tradeBalance': '0.00',
        'independentBalance': '6300.00',
        'notes': [],
      };
    }
    if (path.startsWith('/suppliers/')) {
      return {
        'party': {
          'id': 's1',
          'name': 'Metro Distributors',
          'phone': '9876500010',
        },
        'balance': '25000.00',
      };
    }
    if (path == '/lenden/accounts') {
      return page(ledgerRows(query), {...query, 'search': ''});
    }
    if (path == '/lenden/summary') {
      final rows = ledgerRows(query);
      return {
        'accounts': rows.length,
        'lenaHai': rows
            .fold(Money.zero, (n, r) => n + parseMoney(r['lenaHai']))
            .decimal,
        'denaHai': '0.00',
      };
    }
    if (path.endsWith('/reminder')) {
      return {
        'message': 'Hello, this is a DEMO reminder from Invora Demo Store. Please pay your outstanding balance as promised.\n\nThank you.\nInvora Demo Store · 07550000000',
      };
    }
    if (path == '/sales') return page(sales, query);
    if (path.startsWith('/sales/')) {
      return sales.firstWhere(
        (r) => r['id'] == path.split('/')[2],
        orElse: () => {
          'id': 'demo-sale',
          'number': 'DEMO-001',
          'status': 'Completed',
          'businessDate': today(),
          'total': '45999.00',
          'taxable': '38982.20',
          'cgst': '3508.40',
          'sgst': '3508.40',
          'igst': '0.00',
          'outstanding': '0.00',
          'paid': '45999.00',
          'items': [],
        },
      );
    }
    if (path == '/purchases') return page(purchases, query);
    if (path.startsWith('/purchases/')) {
      return purchases.firstWhere(
        (r) => r['id'] == path.split('/')[2],
        orElse: () => {},
      );
    }
    if (path == '/payments') return page(payments, query);
    if (path == '/expenses') return page(expenses, query);
    if (path == '/stock-transfers') return transfers;
    if (path == '/used-devices/page') return page([], query);
    if (path == '/users/') {
      return page([
        {
          'id': 'owner',
          'login': 'demo',
          'displayName': 'Demo Owner',
          'isOwner': true,
          'isActive': true,
          'permissions': [],
          'branchIds': ['main'],
        },
        ...staff,
      ], query);
    }
    if (path == '/permissions') {
      return [
        'sales.view',
        'sales.create',
        'sales.discount',
        'sales.return',
        'inventory.view',
        'inventory.create',
        'inventory.adjust',
        'inventory.cost.view',
        'customers.view',
        'customers.manage',
        'customers.credit.view',
        'payments.view',
        'payments.create',
        'lenden.create',
        'ledger.adjust',
        'purchase.create',
        'reports.view',
        'reports.export',
      ];
    }
    if (path == '/staff-activity') {
      return {
        'items': [
          {
            'id': 'Demo Owner',
            'name': 'Demo owner',
            'role': 'Owner',
            'isActive': true,
            'count': 1,
            'lastActivity': '2026-12-09T10:30:00Z',
          },
        ],
      };
    }
    if (path == '/audit-logs') {
      return page([
        {
          'id': 'a1',
          'actorId': 'Demo Owner',
          'action': 'SALE_COMPLETED',
          'actorName': 'Demo owner',
          'title': 'Invoice activity',
          'legacyDetails': true,
          'resourceId': 'DEMO-001',
          'createdAtUtc': '2026-11-27T10:30:00Z',
        },
      ], query);
    }
    if (path == '/quotations') return page(quotations, query);
    if (path.startsWith('/quotations/')) {
      return quotations.firstWhere((q) => q['id'] == path.split('/')[2]);
    }
    if (path == '/dashboard/summary' || path == '/reports/business') {
      return {
        'invoices': 3,
        'phonesSold': 2,
        'unitsSold': 5,
        'availableDevices': 12,
        'quantityStock': 83,
        'downPaymentReceived': '3400.00',
        'workInProgressCost': '0.00',
        'inventoryLossCost': '0.00',
        'collectionsReceived': '72500.00',
        'breakdowns': {
          for (final d in ['model', 'brand', 'category', 'staff'])
            d: [
              {
                'id': d == 'model'
                    ? 'p1'
                    : d == 'brand'
                    ? 'Samsung'
                    : d == 'category'
                    ? 'Mobile'
                    : 'demo-owner',
                'label': d == 'model'
                    ? 'Galaxy S24 FE'
                    : d == 'brand'
                    ? 'Samsung'
                    : d == 'category'
                    ? 'Mobile'
                    : 'Demo Owner',
                'quantity': 2,
                'netSales': '91998.00',
                'grossProfit': '7600.00',
              },
            ],
        },
        'financeProviders': [
          {
            'provider': 'BAJAJ',
            'invoices': 1,
            'invoiceValue': '25500.00',
            'assigned': '22100.00',
            'receivedAtCheckout': '3400.00',
          },
        ],
        'netSales': '94898.00',
        'paymentsReceived': '72500.00',
        'customerOutstanding': '10300.00',
        'customerCredit': '0.00',
        'financeAssigned': '22100.00',
        'supplierPayable': '25000.00',
        'supplierReceivable': '0.00',
        'stockPurchaseValue': '428999.00',
        'grossProfit': '8200.00',
        'purchaseValue': '60963.00',
        'purchaseInvoices': 2,
        'expenses': '850.00',
        'methods': [
          {'method': 1, 'received': '22500.00', 'paid': '850.00'},
          {'method': 2, 'received': '50000.00', 'paid': '0.00'},
        ],
      };
    }
    if (path == '/reports/operations') {
      return {
        'availableDevices': 12,
        'quantityStock': 83,
        'inTransit': 0,
        'aging': [
          {'label': '0–30 days', 'devices': 10},
          {'label': '31–60 days', 'devices': 2},
        ],
        'topProducts': [
          {
            'description': 'Samsung Galaxy S24 FE',
            'quantity': 2,
            'netSales': '91998.00',
          },
        ],
        'daily': [
          {
            'date': today(),
            'invoices': 3,
            'sales': '94898.00',
            'returns': '0.00',
            'netSales': '94898.00',
          },
        ],
      };
    }
    if (path == '/reports/gst') {
      return {
        'sales': [
          {
            'hsn': '85171300',
            'rate': '18.00',
            'taxable': '80422.03',
            'cgst': '7237.98',
            'sgst': '7237.99',
            'igst': '0.00',
            'cess': '0.00',
          },
        ],
        'creditNotes': [],
        'notice': 'DEMO · Internal GST summary, not a filed return.',
      };
    }
    throw RetailFailure(
      'Demo data is unavailable for $path. No live records were accessed.',
    );
  }

  @override
  Future<Object?> preview(String path, Json body) async {
    if (path == '/customers/import/quote') {
      final rows = prepareContacts((body['rows'] as List).map(jsonOf).toList());
      final existing = customers
          .expand(
            (p) => [
              p['phone'],
              p['alternatePhone'],
              ...(p['additionalPhones'] as List? ?? []),
            ],
          )
          .whereType<String>()
          .toSet();
      final plan = [
        for (var i = 0; i < rows.length; i++)
          {
            'index': i,
            'status': !rows[i].valid
                ? 'Invalid'
                : [
                    rows[i].phone,
                    rows[i].data['alternatePhone'],
                    ...(rows[i].data['additionalPhones'] as List? ?? []),
                  ].any(existing.contains)
                ? 'Existing'
                : 'Create',
            'data': rows[i].data,
          },
      ];
      return {
        'rows': plan,
        'created': plan.where((r) => r['status'] == 'Create').length,
        'skipped': plan.where((r) => r['status'] == 'Existing').length,
        'invalid': plan.where((r) => r['status'] == 'Invalid').length,
        'importToken': base64Encode(utf8.encode(jsonEncode(body['rows']))),
      };
    }
    var total = Money.zero;
    for (final l in recordsOf(body['items'])) {
      total +=
          l
              .money(path.contains('purchases') ? 'unitCost' : 'unitPrice')
              .ratio(l.integer('quantity'), 1) -
          l.money('discount');
    }
    final before = total;
    total -= parseMoney(body['checkoutDiscount']);
    if (total.isNegative) {
      throw const RetailFailure('Discount exceeds the bill.');
    }
    final taxable = total.ratio(100, 118), tax = total - taxable;
    if (path.contains('purchases')) {
      return {
        'taxable': taxable.decimal,
        'tax': tax.decimal,
        'total': total.decimal,
      };
    }
    var received = Money.zero;
    for (final p in recordsOf(body['payments'])) {
      received += p.money('amount');
    }
    final exchange = Record(jsonOf(body['exchange'])).money('amount');
    final fin = Record(jsonOf(body['finance']));
    final finance = body['finance'] == null
        ? Money.zero
        : (before - exchange - fin.money('customerDownPayment')).isNegative
        ? Money.zero
        : before - exchange - fin.money('customerDownPayment');
    final outstanding = total - received - exchange - finance;
    if (outstanding.isNegative) {
      throw const RetailFailure(
        'Payments / discount exceed the agreed customer amount.',
      );
    }
    final interstate = body['interstate'] == true;
    final half = tax.ratio(1, 2);
    return {
      'billToSnapshot':
          body['billingDetails'] ??
          customers.firstWhere(
            (p) => p['id'] == body['customerId'],
            orElse: () => {},
          ),
      'supplyStateCode': body['supplyStateCode'],
      'supplyStateName': body['supplyStateCode'] == '23'
          ? 'Madhya Pradesh'
          : 'Other state',
      'interstate': interstate,
      'taxable': taxable.decimal,
      'cgst': interstate ? '0.00' : half.decimal,
      'sgst': interstate ? '0.00' : (tax - half).decimal,
      'igst': interstate ? tax.decimal : '0.00',
      'cess': '0.00',
      'beforeDiscountTotal': before.decimal,
      'checkoutDiscount': body['checkoutDiscount'],
      'total': total.decimal,
      'received': received.decimal,
      'exchange': exchange.decimal,
      'financePending': finance.decimal,
      'customerDownPayment': (total - finance).decimal,
      'outstanding': outstanding.decimal,
    };
  }

  @override
  Future<Object?> send(
    String path,
    Json body, {
    String method = 'POST',
    required String key,
  }) async {
    if (completed.containsKey(key)) return completed[key];
    final id = 'demo-${sequence++}';
    Object? result = {'id': id};
    if (path == '/lenden/collection-requests') {
      final customer = customers.firstWhere(
        (p) => p['id'] == body['customerId'],
      );
      approvals.add({
        'id': id,
        'kind': 'CollectionAttempt',
        'status': 'Pending',
        'revision': 1,
        'requesterId': user?.id,
        'requesterName': user?.name,
        'customerId': customer['id'],
        'customerName': customer['name'],
        'amount': body['amount'],
        'reason': body['note'] ?? '',
        'createdAtUtc': DateTime.now().toUtc().toIso8601String(),
        'moneyPosted': false,
      });
      result = {'id': id, 'moneyPosted': false};
    } else if (path.startsWith('/approvals/') &&
        path.endsWith('/acknowledge')) {
      final row = approvals.firstWhere((r) => r['id'] == path.split('/')[2]);
      row.addAll({
        'status': 'Reviewed',
        'reviewNote': body['note'],
        'revision': (row['revision'] as int? ?? 1) + 1,
      });
      result = {'id': row['id'], 'moneyPosted': false};
    } else if (path == '/customers/import') {
      final plan = jsonOf(await preview('/customers/import/quote', body));
      if (body['importToken'] != plan['importToken']) {
        throw const RetailFailure('Review the contact selection again.');
      }
      final added = <Json>[];
      for (final row in recordsOf(
        plan['rows'],
      ).where((r) => r.text('status') == 'Create')) {
        final person = {
          ...row.child('data').json,
          'id': 'demo-${sequence++}',
          'safetyStatus': 'Clear',
          'type': 'Customer',
        };
        customers.add(person);
        added.add(person);
      }
      result = {...plan, 'created': added.length, 'records': added};
    } else if (path.endsWith('/billing-profiles')) {
      final person = customers.firstWhere((p) => p['id'] == path.split('/')[2]);
      final data = jsonOf(body['billingDetails']),
          profileId = base64Encode(utf8.encode(jsonEncode(data)));
      final profiles = (person['billingProfiles'] as List? ?? [])
          .map(jsonOf)
          .where((p) => p['id'] != profileId)
          .toList();
      profiles.add({...data, 'id': profileId});
      person['billingProfiles'] = profiles;
      result = {'profiles': profiles};
    } else if (path == '/repairs') {
      final person = customers.firstWhere((p) => p['id'] == body['customerId']);
      repairs.add({
        ...body,
        'id': id,
        'revision': 1,
        'number': 'R-DEMO-$sequence',
        'customerName': person['name'],
        'phone': person['phone'],
        'status': 'Received',
        'parts': <Json>[],
        'photos': <Json>[],
        'events': <Json>[],
      });
    } else if (path.startsWith('/repairs/')) {
      final r = repairs.firstWhere((p) => p['id'] == path.split('/')[2]);
      final action = path.split('/').last;
      if (action == 'approve-estimate') {
        r['approvedEstimate'] = r['estimate'];
        r['status'] = 'Approved';
      }
      if (action == 'status') r['status'] = body['status'];
      if (action == 'update') {
        r.addAll({
          if (body['estimate'] != null) 'estimate': body['estimate'],
          if (body['technicianId'] != null) 'technicianName': 'Demo Owner',
        });
      }
      if (action == 'prepare-invoice') {
        final p = {
          'id': 'repair-service-$id',
          'name': 'Repair ${r['number']}',
          'repairServiceJobId': r['id'],
          'sellingPrice': r['estimate'],
          'rate': '18.00',
          'hsn': '9987',
          'serialized': false,
        };
        products.add(p);
        result = {'job': r, 'product': p};
      }
      r['revision'] = (r['revision'] as int? ?? 0) + 1;
    } else if (path == '/shifts') {
      if (shifts.any((s) => s['status'] == 'Open')) {
        throw const RetailFailure('Close your current shift first.');
      }
      shifts.add({
        ...body,
        'id': id,
        'revision': 1,
        'staffId': 'demo-owner',
        'staffName': 'Demo Owner',
        'openedAtUtc': DateTime.now().toIso8601String(),
        'status': 'Open',
      });
    } else if (path.startsWith('/shifts/')) {
      final r = shifts.firstWhere((s) => s['id'] == path.split('/')[2]);
      r.addAll({
        ...body,
        'status': 'Closed',
        'expectedCash': r['openingCash'],
        'difference':
            (parseMoney(body['actualCash']) - parseMoney(r['openingCash']))
                .decimal,
      });
    } else if (path.startsWith('/quotations/') && path.endsWith('/accept')) {
      final q = quotations.firstWhere((q) => q['id'] == path.split('/')[2]);
      q['status'] = 'Accepted';
      q['acceptance'] = body;
    } else if (path == '/inventory/receive') {
      final p = body['existingProductVariantId'] == null
          ? {...jsonOf(body['product']), 'id': id, 'sku': 'DEMO-$id'}
          : products.firstWhere(
              (p) => p['id'] == body['existingProductVariantId'],
            );
      if (body['existingProductVariantId'] == null) products.add(p);
      final added = <Json>[];
      if (p['serialized'] == true) {
        for (final d in recordsOf(body['deviceStock'])) {
          final identity = d.child('device');
          final u = <String, dynamic>{
            ...p,
            ...d.json,
            'id': 'unit-${sequence++}',
            'productVariantId': p['id'],
            'branchId': body['branchId'],
            'status': 'InStock',
            'identifiers': [
              if (identity.text('imei1').isNotEmpty)
                'IMEI: ${identity.text('imei1')}',
              if (identity.text('serial').isNotEmpty)
                'Serial: ${identity.text('serial')}',
            ],
            'description': p['name'],
          };
          units.add(u);
          added.add(u);
        }
      } else {
        var b = bulk.where((b) => b['productVariantId'] == p['id']).firstOrNull;
        if (b == null) {
          b = {
            ...p,
            'id': 'stock-$id',
            'productVariantId': p['id'],
            'quantity': 0,
          };
          bulk.add(b);
        }
        b['quantity'] = (b['quantity'] as int) + (body['quantity'] as int);
      }
      result = {'product': p, 'units': added, 'onHand': body['quantity']};
    } else if (path == '/inventory/quick-accessories') {
      final product = body['productVariantId'] == null
          ? {
              ...jsonOf(body['product']),
              'id': id,
              'sku': 'DEMO-$id',
              'serialized': false,
              'requiresImei': false,
              'rate': '18.00',
            }
          : products.firstWhere((p) => p['id'] == body['productVariantId']);
      if (body['productVariantId'] == null) products.add(product);
      var balance = bulk
          .where((b) => b['productVariantId'] == product['id'])
          .firstOrNull;
      if (balance == null) {
        balance = {
          ...product,
          'id': 'stock-$id',
          'productVariantId': product['id'],
          'quantity': 0,
        };
        bulk.add(balance);
      }
      balance['quantity'] =
          (balance['quantity'] as int) + (body['quantity'] as int);
      result = {
        'product': product,
        'quantityAdded': body['quantity'],
        'onHand': balance['quantity'],
      };
    } else if (path == '/customers' || path == '/suppliers') {
      final p = {...body, 'id': id};
      if (path == '/customers') customers.add(p);
      result = p;
    } else if (path == '/products/for-purchase') {
      final p = body['existingProductVariantId'] == null
          ? {...jsonOf(body['product']), 'id': id}
          : products.firstWhere(
              (p) => p['id'] == body['existingProductVariantId'],
            );
      if (body['existingProductVariantId'] == null) products.add(p);
      result = [
        {
          'product': p,
          'quantity': body['quantity'],
          'unitCost': body['unitCost'],
          'devices': [
            for (final d in recordsOf(body['deviceStock'])) d.json['device'],
          ],
        },
      ];
    } else if (path.startsWith('/products/') &&
        !path.endsWith('/for-purchase')) {
      final p = products.firstWhere((p) => p['id'] == path.split('/').last);
      p.addAll(body);
      result = {...p};
    } else if (path == '/products') {
      products.add({...body, 'id': id});
      result = id;
    } else if (path == '/categories') {
      categories.add({...body, 'id': id});
      result = id;
    } else if (path == '/brands') {
      brands.add(body);
      result = id;
    } else if (path == '/settings') {
      settings = {...body};
      result = settings;
    } else if (path == '/quotations') {
      final quote = Record(jsonOf(await preview('/sales/quote', body)));
      quotations.add({
        ...body,
        ...quote.json,
        'id': id,
        'number': 'QUO-DEMO-$sequence',
        'status': 'Open',
        'revisionOf': body['revisionOf'],
        'revisionNumber': body['revisionOf'] == null ? 1 : 2,
        'validUntil': body['validUntil'],
        'request': body,
        'customerName': customers.firstWhere(
          (c) => c['id'] == body['customerId'],
        )['name'],
        'items': [
          for (final l in recordsOf(body['items']))
            {
              ...l.json,
              'description': products.firstWhere(
                (p) => p['id'] == l.text('productVariantId'),
              )['name'],
              'total': l
                  .money('unitPrice')
                  .ratio(l.integer('quantity'), 1)
                  .decimal,
            },
        ],
      });
      if (body['revisionOf'] != null) {
        final old = quotations.firstWhere((q) => q['id'] == body['revisionOf']);
        old['status'] = 'Superseded';
        old['supersededBy'] = id;
      }
      result = {'id': id};
    } else if (path == '/sales' || path == '/purchases') {
      final sale = path == '/sales';
      final q = Record(jsonOf(await preview('$path/quote', body)));
      final doc = {
        ...body,
        ...q.json,
        'id': id,
        'status': 'Draft',
        'number': '',
        'customerSnapshot': sale
            ? customers.firstWhere(
                (p) => p['id'] == body['customerId'],
                orElse: () => {},
              )
            : null,
        'partyName': sale
            ? customers.firstWhere(
                (p) => p['id'] == body['customerId'],
                orElse: () => {},
              )['name']
            : customers.first['name'],
        'items': [
          for (final l in recordsOf(body['items']))
            {
              ...l.json,
              'id': '$id-${l.text('productVariantId')}',
              'description': products.firstWhere(
                (p) => p['id'] == l.text('productVariantId'),
                orElse: () => {'name': 'Demo item'},
              )['name'],
              'returnedQuantity': 0,
              'total':
                  (l
                          .money(sale ? 'unitPrice' : 'unitCost')
                          .ratio(l.integer('quantity'), 1))
                      .decimal,
            },
        ],
        'financeProvider': Record(jsonOf(body['finance'])).text('provider'),
        'financeAssigned': q.text('financePending'),
        'paid': q.text('received'),
      };
      (sale ? sales : purchases).add(doc);
      result = doc;
    } else if (path.endsWith('/complete')) {
      final list = path.startsWith('/sales') ? sales : purchases;
      final doc = list.firstWhere((r) => r['id'] == path.split('/')[2]);
      doc['status'] = 'Completed';
      doc['number'] = 'DEMO-${sequence++}';
      if (path.startsWith('/sales')) {
        for (final l in recordsOf(doc['items'])) {
          for (final u in units.where(
            (u) => u['id'] == l.text('stockUnitId'),
          )) {
            u['status'] = 'Sold';
          }
        }
      }
      result = doc;
    } else if (path.startsWith('/lenden/entries/') &&
        path.endsWith('/corrections')) {
      final current = Record(jsonOf(await get(path))),
          e = current.child('entry'),
          value = parseMoney(body['amount']);
      if (user?.owner != true || '${body['reason'] ?? ''}'.trim().isEmpty) {
        throw const RetailFailure('Owner and reason required.');
      }
      if (body['expectedRevision'] != e.integer('revision') ||
          body['expectedAccountRevision'] !=
              current.integer('accountRevision')) {
        throw const RetailFailure('This entry or balance changed. Reload.');
      }
      if (!value.isPositive || value.compareTo(current.money('applied')) < 0) {
        throw const RetailFailure('Amount is lower than payments applied.');
      }
      final account = accounts.firstWhere((a) => a['id'] == e.text('partyId'));
      final next = {
        ...e.json,
        'debit': value.decimal,
        'originalAmount': value.decimal,
        'businessDate': body['businessDate'],
        'note': body['note'],
        'revision': e.integer('revision') + 1,
        'remaining': (value - current.money('applied')).decimal,
        'lastCorrectionReason': body['reason'],
      };
      dueCorrections.add({
        'id': id,
        'entryId': e.id,
        'before': e.json,
        'after': next,
        'reason': body['reason'],
        'actorName': 'Demo owner',
        'createdAtUtc': DateTime.now().toIso8601String(),
      });
      correctedDues[e.id] = next;
      account['netBalance'] =
          (current.money('accountBalance') + value - e.money('debit')).decimal;
      account['revision'] = (account['revision'] as int? ?? 0) + 1;
      account['origins'] = [
        for (final o in recordsOf(
          ledgerRows({}).firstWhere((a) => a['id'] == account['id'])['origins'],
        ))
          o.id == e.id ? next : o.json,
      ];
      result = {'id': e.id};
    } else if (path == '/payments' || path == '/lenden/entries') {
      final customerId = body['partyId'] ?? body['customerId'];
      var account = accounts.where((a) => a['id'] == customerId).firstOrNull;
      if (account == null) {
        final p = customers.where((a) => a['id'] == customerId).firstOrNull;
        if (p != null) {
          account = {
            ...p,
            'netBalance': '0.00',
            'originalDate': body['businessDate'],
          };
          accounts.add(account);
        }
      }
      if (account != null) {
        final amount = parseMoney(body['amount']);

        if (recordsOf(body['allocations']).isNotEmpty) {
          final rows = recordsOf(
            jsonOf(await get('/customers/$customerId/open-dues'))['items'],
          );
          final selected = recordsOf(body['allocations']);
          var total = Money.zero;
          for (final a in selected) {
            final e = rows.where((e) => e.id == a.text('entryId')).firstOrNull;
            if (e == null ||
                a.money('amount').compareTo(e.money('remaining')) > 0) {
              throw StateError('Selected due changed');
            }
            total += a.money('amount');
          }
          if (total != amount) {
            throw StateError('Selected amounts must equal the total payment');
          }
          account['origins'] = [
            for (final e in rows)
              {
                ...e.json,
                'remaining':
                    (e.money('remaining') -
                            selected
                                .where((a) => a.text('entryId') == e.id)
                                .fold(
                                  Money.zero,
                                  (n, a) => n + a.money('amount'),
                                ))
                        .decimal,
              },
          ];
        }
      }
      if (account != null) {
        final old = parseMoney(account['netBalance']),
            value = parseMoney(body['amount']);
        account['netBalance'] =
            (path == '/lenden/entries' ? old + value : old - value).decimal;
      }
      payments.add({
        ...body,
        'id': id,
        'direction': path == '/lenden/entries' ? 'Out' : 'In',
        'partyName': account?['name'] ?? 'Demo contact',
      });
      result = id;
    } else if (RegExp(r'^/lenden/followups/[^/]+$').hasMatch(path)) {
      final row = ledgerFollowups.firstWhere(
        (n) => n['id'] == path.split('/')[3],
      );
      if (user?.owner != true ||
          body['expectedRevision'] != (row['revision'] ?? 0)) {
        throw const RetailFailure(
          'Only the owner may update the current note.',
        );
      }
      dueCorrections.add({
        'id': id,
        'kind': 'LenDenNote',
        'before': Json.from(row),
        'reason': body['reason'],
      });
      row['note'] = body['note'];
      row['revision'] = (row['revision'] as int? ?? 0) + 1;
      result = {'id': row['id']};
    } else if (RegExp(r'^/lenden/entries/[^/]+/note$').hasMatch(path)) {
      final entryId = path.split('/')[3];
      final detail = Record(
            jsonOf(await get('/lenden/entries/$entryId/corrections')),
          ),
          e = detail.child('entry');
      if (user?.owner != true ||
          body['expectedRevision'] != e.integer('revision')) {
        throw const RetailFailure(
          'Only the owner may update the current note.',
        );
      }
      final updated = {
        ...e.json,
        'note': body['note'],
        'revision': e.integer('revision') + 1,
      };
      correctedDues[entryId] = updated;
      final account = accounts.firstWhere((a) => a['id'] == e.text('partyId'));
      account['origins'] = [
        for (final o in recordsOf(
          ledgerRows({}).firstWhere((a) => a['id'] == account['id'])['origins'],
        ))
          o.id == entryId ? updated : o.json,
      ];
      result = {'id': entryId};
    } else if (path == '/expenses') {
      expenses.add({...body, 'id': id});
      result = id;
    } else if (path == '/users/') {
      final safe = Json.from(body)..remove('password');
      staff.add({
        ...safe,
        'id': id,
        'isActive': true,
        'requiresPasswordChange': true,
      });
      result = id;
    } else if (RegExp(r'^/users/[^/]+/password$').hasMatch(path)) {
      final member = staff.firstWhere((s) => s['id'] == path.split('/')[2]);
      member['requiresPasswordChange'] = true;
      result = {'id': member['id']};
    } else if (path.startsWith('/users/') && path.endsWith('/access')) {
      final member = staff.firstWhere((s) => s['id'] == path.split('/')[2]);
      member.addAll(body);
      result = {'id': member['id']};
    } else if (path == '/lenden/imports/validate') {
      result = {
        'id': id,
        'rowCount': 0,
        'totalAmount': '0.00',
        'errors': [
          {
            'row': 1,
            'message': 'Training mode does not import real customer data. Connect your live shop to validate a register.',
          },
        ],
        'preview': [],
      };
    } else if (path == '/lenden/followups') {
      ledgerFollowups.add({
        ...body,
        'id': id,
        'revision': 0,
        'createdAtUtc': DateTime.now().toIso8601String(),
      });
      result = id;
    } else if (method == 'PUT' && path.startsWith('/customers/')) {
      final person = customers.firstWhere((p) => p['id'] == path.split('/')[2]);
      person.addAll(
        path.endsWith('/safety')
            ? {'safetyStatus': body['status'], 'safetyNote': body['reason']}
            : body,
      );
      for (final a in accounts.where((a) => a['id'] == person['id'])) {
        a.addAll({
          'name': person['name'],
          'safetyStatus': person['safetyStatus'],
        });
      }
      result = person['id'];
    } else {
      throw const RetailFailure(
        'This training action is not simulated. Connect an activated shop to save real stock, staff changes or refunds. No live records were changed.',
      );
    }
    completed[key] = result;
    return result;
  }

  @override
  Future<Uint8List> file(String path, {Json query = const {}}) async {
    if (!path.endsWith('/pdf')) {
      return Uint8List.fromList(
        utf8.encode(
          'DEMO - NOT BUSINESS RECORDS\nName,Phone,Balance\nVahid Mansuri,9876500001,6300.00\n',
        ),
      );
    }
    final doc = pdf.Document();
    doc.addPage(
      pdf.Page(
        build: (_) => pdf.Column(
          crossAxisAlignment: pdf.CrossAxisAlignment.start,
          children: [
            pdf.Text(
              'INVORA DEMO',
              style: pdf.TextStyle(
                fontSize: 24,
                fontWeight: pdf.FontWeight.bold,
              ),
            ),
            pdf.SizedBox(height: 20),
            pdf.Text('TRAINING DOCUMENT - NOT A TAX INVOICE'),
            pdf.SizedBox(height: 20),
            pdf.Text(
              'Live invoices, GST summaries and collection sheets are generated by the authenticated shop server.',
            ),
            pdf.Text('No live business records were accessed.'),
          ],
        ),
      ),
    );
    return doc.save();
  }
}
