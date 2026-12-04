import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_plaza/retail/application/form_draft.dart';
import 'package:smart_plaza/retail/data/api_gateway.dart';
import 'package:smart_plaza/retail/domain/records.dart';

import 'api_gateway_test.dart' show MemoryVault;

import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/features/sales.dart';
import 'package:smart_plaza/retail/features/add_item.dart';
import 'package:smart_plaza/retail/presentation/design.dart';

class MemoryDraft implements DraftGateway {
  @override
  String draftOwner = 'one';
  Json? value;
  int writes = 0;
  bool fail = false;
  @override
  Future<Json?> loadDraft(String key) async => value;
  @override
  Future<void> saveDraft(String key, Json v) async {
    if (fail) throw Exception('full');
    writes++;
    value = Map.of(v);
  }

  @override
  Future<void> clearDraft(String key) async {
    value = null;
  }
}

class RecoverableDemo extends DemoGateway implements DraftGateway {
  Json? saved;
  int commands = 0;
  @override
  String get draftOwner => 'demo-owner';
  @override
  Future<Json?> loadDraft(String key) async => saved;
  @override
  Future<void> saveDraft(String key, Json value) async {
    saved = value;
  }

  @override
  Future<void> clearDraft(String key) async {
    saved = null;
  }

  @override
  Future<Object?> send(
    String path,
    Json body, {
    String method = 'POST',
    required String key,
  }) {
    commands++;
    return super.send(path, body, method: method, key: key);
  }
}

void main() {
  test(
    'protected drafts are isolated by account, branch and backend endpoint',
    () async {
      final vault = MemoryVault(),
          api = ApiGateway(
            endpoint: Uri.parse('https://shop.example'),
            vault: vault,
          );
      RetailUser user(String id) => RetailUser(
        id: id,
        login: id,
        name: id,
        owner: true,
        permissions: [],
        branches: ['main'],
      );
      api.acceptExternalUser(user('one'));
      await api.saveDraft('main.sale', {
        'note': 'Customer draft',
        'keyId': 'same-key',
      });
      api.acceptExternalUser(user('two'));
      expect(await api.loadDraft('main.sale'), isNull);
      api.acceptExternalUser(user('one'));
      expect((await api.loadDraft('main.sale'))!['keyId'], 'same-key');
      expect(await api.loadDraft('other.sale'), isNull);
      final other = ApiGateway(
        endpoint: Uri.parse('https://other.example'),
        vault: vault,
      )..acceptExternalUser(user('one'));
      expect(await other.loadDraft('main.sale'), isNull);
      api.dispose();
      other.dispose();
    },
  );
  testWidgets(
    'unfinished form saves without posting, restores explicitly and completion cannot recreate the draft',
    (t) async {
      final store = MemoryDraft();
      late BuildContext context;
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) {
              context = c;
              return const Scaffold(body: Text('Form'));
            },
          ),
        ),
      );
      Json current = {'note': 'Unfinished', 'requestKey': 'stable-id'};
      var restored = 0;
      final first = FormDraft(
        store: store,
        key: 'sale',
        snapshot: () => current,
        restore: (v) async {
          restored++;
        },
      );
      await first.start(context);
      await first.flush();
      expect(store.value!['requestKey'], 'stable-id');
      first.dispose();
      final second = FormDraft(
        store: store,
        key: 'sale',
        snapshot: () => current,
        restore: (v) async {
          restored++;
          current = v;
        },
      );
      final opening = second.start(context);
      await t.pumpAndSettle();
      expect(restored, 0);
      await t.tap(find.text('Restore draft'));
      await t.pumpAndSettle();
      await opening;
      expect(restored, 1);
      await second.complete();
      expect(store.value, isNull);
      second.dispose();
      await t.pump(const Duration(seconds: 2));
      expect(store.value, isNull);
    },
  );
  testWidgets(
    'draft save failures are visible and an account switch prevents further writes',
    (t) async {
      final store = MemoryDraft();
      late BuildContext context;
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) {
              context = c;
              return const Scaffold();
            },
          ),
        ),
      );
      final recovery = FormDraft(
        store: store,
        key: 'stock',
        snapshot: () => {'imei': '357654648861568'},
        restore: (v) async {},
      );
      await recovery.start(context);
      store.fail = true;
      await recovery.flush();
      expect(recovery.status.value, contains('failed'));
      expect(store.writes, 0);
      store.fail = false;
      store.draftOwner = 'two';
      await recovery.flush();
      expect(store.writes, 0);
      recovery.dispose();
    },
  );
  testWidgets(
    'restoring a sale reloads the customer and cart but never posts or trusts an old quote',
    (t) async {
      final api = RecoverableDemo(), w = Workspace(api);
      await w.load();
      addTearDown(w.dispose);
      api.saved = {
        'keyId': 'stable-sale-command',
        'draftId': '',
        'customerId': api.customers.first['id'],
        'date': '2026-11-28',
        'fields': {'cash': '10', 'note': 'Call after 6 PM'},
        'items': [
          {
            'productVariantId': api.products.first['id'],
            'stockUnitId': 'u1',
            'quantity': 1,
            'unitPrice': '45999.00',
            'discount': '0',
            'taxInclusive': true,
          },
        ],
      };
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: CheckoutPage(w: w),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Restore draft'));
      await t.pumpAndSettle();
      expect(find.text('Vahid Mansuri'), findsWidgets);
      expect(api.commands, 0);
      expect(find.text('Issue invoice'), findsNothing);
      expect(
        find.text('Draft restored · review before posting'),
        findsOneWidget,
      );
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(milliseconds: 1));
      expect(api.saved!['keyId'], 'stable-sale-command');
    },
  );
  testWidgets(
    'stock draft restores raw IMEI and invalid unfinished prices without receiving inventory',
    (t) async {
      final api = RecoverableDemo(), w = Workspace(api);
      await w.load();
      addTearDown(w.dispose);
      api.saved = {
        'keyId': 'stable-stock-command',
        'category': 'Mobile',
        'brand': 'Samsung',
        'taxId': 'tax18',
        'fields': {
          'name': 'Recovered phone',
          'price': '12.',
          'cost': '100',
          'quantity': '1',
          'hsn': '85171300',
        },
        'devices': [
          {
            'imei': '357654648861568',
            'ram': '8GB',
            'storage': '128GB',
            'color': 'Black',
          },
        ],
      };
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: AddItemPage(w: w),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Restore draft'));
      await t.pumpAndSettle();
      expect(api.commands, 0);
      expect(
        find.text('Draft restored · review before posting'),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(milliseconds: 1));
      expect((api.saved!['fields'] as Map)['price'], '12.');
    },
  );
  testWidgets(
    'switching account before the first autosave never stores the old form for the new user',
    (t) async {
      final store = MemoryDraft();
      late BuildContext context;
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) {
              context = c;
              return const Scaffold();
            },
          ),
        ),
      );
      final recovery = FormDraft(
        store: store,
        key: 'sale',
        snapshot: () => {'note': 'Old private note'},
        restore: (v) async {},
      );
      await recovery.start(context);
      store.draftOwner = 'two';
      await recovery.flush();
      expect(store.writes, 0);
      recovery.dispose();
    },
  );
  testWidgets(
    'a draft controller never starts restoring under another signed-in account',
    (t) async {
      final store = MemoryDraft()..value = {'note': 'Private saved work'};
      late BuildContext context;
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) {
              context = c;
              return const Scaffold();
            },
          ),
        ),
      );
      var restored = false;
      final recovery = FormDraft(
        store: store,
        key: 'sale',
        snapshot: () => null,
        restore: (v) async {
          restored = true;
        },
      );
      store.draftOwner = 'two';
      await recovery.start(context);
      await t.pumpAndSettle();
      expect(find.text('Restore unfinished work?'), findsNothing);
      expect(restored, false);
      recovery.dispose();
    },
  );
}
