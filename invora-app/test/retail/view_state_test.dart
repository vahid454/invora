import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/domain/records.dart';
import 'package:smart_plaza/retail/features/ledger.dart';
import 'package:smart_plaza/retail/features/lenden_notes.dart';
import 'package:smart_plaza/retail/retail_app.dart';
import 'package:smart_plaza/retail/presentation/async_views.dart';
import 'package:smart_plaza/retail/features/inventory.dart';
import 'package:smart_plaza/retail/presentation/design.dart';

class StateGateway extends DemoGateway {
  final requests = <Json>[];
  int count = 55;
  final bool combinedTotals;
  StateGateway({this.combinedTotals = false}) {
    customers.clear();
    accounts.clear();
    for (var i = 0; i < count; i++) {
      final row = <String, dynamic>{
        'id': 'state-$i',
        'name': 'State customer ${i.toString().padLeft(2, '0')}',
        'phone': '9876500001',
        'safetyStatus': 'Clear',
        'netBalance': '1000.00',
        'lenaHai': '1000.00',
        'denaHai': '0.00',
        'firstOriginalDate': '2024-01-01',
      };
      customers.add(Map.of(row));
      accounts.add(Map.of(row));
    }
  }
  @override
  Future<Object?> get(String path, {Json query = const {}}) async {
    if (path == '/state/records' || path == '/lenden/accounts') {
      requests.add({'path': path, ...query});
      final page = query['page'] as int? ?? 1;
      final size = query['pageSize'] as int? ?? 20;
      return {
        'items': accounts
            .take(count)
            .skip((page - 1) * size)
            .take(size)
            .toList(),
        'page': page,
        'pageSize': size,
        'totalItems': count,
        if (combinedTotals && path == '/lenden/accounts')
          'summary': {
            'accounts': count,
            'lenaHai': '${count * 1000}.00',
            'denaHai': '0.00',
          },
      };
    }
    return super.get(path, query: query);
  }
}

Future<void> showPage(WidgetTester t, Widget child) async {
  t.view.physicalSize = const Size(800, 1800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      theme: Pro.theme,
      home: Scaffold(body: child),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> visibleTap(WidgetTester t, Finder target) async {
  if (target.evaluate().isEmpty) {
    await t.scrollUntilVisible(
      target,
      500,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 100,
    );
  }
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

Future<void> size50(WidgetTester t) async {
  await visibleTap(t, find.byType(DropdownButton<int>));
  await t.tap(find.text('50').last);
  await t.pumpAndSettle();
}

Finder input(String label) => find.byWidgetPredicate(
  (v) => v is TextField && v.decoration?.labelText == label,
);

void main() {
  testWidgets('refresh resources preserve stretched summary-card width', (
    t,
  ) async {
    late VoidCallback reload;
    Completer<Object?>? pending;
    await showPage(
      t,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ResourceView(
            load: () => pending?.future ?? Future.value(1),
            builder: (c, data, refresh) {
              reload = refresh;
              return Panel(
                key: const ValueKey('full-width-summary'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [Text('Balance $data')],
                ),
              );
            },
          ),
        ],
      ),
    );
    final card = find.byKey(const ValueKey('full-width-summary'));
    expect(t.getSize(card).width, 800);
    pending = Completer<Object?>();
    reload();
    await t.pump();
    expect(t.getSize(card).width, 800);
    pending.complete(2);
    await t.pumpAndSettle();
    expect(t.getSize(card).width, 800);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'stock search and page size survive opening and cancelling Add item',
    (t) async {
      final w = Workspace(DemoGateway());
      await w.load();
      addTearDown(w.dispose);
      await showPage(t, InventoryPage(w: w));
      final field = input('Name, IMEI, serial or barcode');
      await t.enterText(field, 'Galaxy');
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      await size50(t);
      final before = t.state(find.byType(PagedRecords));
      await visibleTap(t, find.widgetWithText(FilledButton, 'Add item'));
      await t.pageBack();
      await t.pumpAndSettle();
      expect(t.state(find.byType(PagedRecords)), same(before));
      expect(t.widget<TextField>(field).controller!.text, 'Galaxy');
      expect(
        t.widget<DropdownButton<int>>(find.byType(DropdownButton<int>)).value,
        50,
      );
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'blocking from LenDen retains filters, open tools, page size, page and scroll',
    (t) async {
      final api = StateGateway(), w = Workspace(api);
      await w.load();
      addTearDown(w.dispose);
      await showPage(t, LiveLedgerPage(w: w));
      await t.enterText(find.byType(TextField).first, 'State');
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      await visibleTap(t, find.text('Filters & tools'));
      await visibleTap(t, find.text('Filter & sort'));
      final sort = t.widget<DropdownButtonFormField<String>>(
        find.byKey(const ValueKey('sort-originalDate')),
      );
      sort.onChanged!('name');
      await t.pumpAndSettle();
      await visibleTap(t, find.text('Amount range'));
      await t.enterText(input('Minimum amount · ₹'), '100');
      await t.enterText(input('Maximum amount · ₹'), '5000');
      await visibleTap(t, find.text('Apply amounts'));
      await size50(t);
      await visibleTap(t, find.widgetWithText(TextButton, 'Next'));
      expect(api.requests.last['page'], 2);
      final listState = t.state(find.byType(PagedRecords));
      final scroll = t
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .controller!;
      scroll.jumpTo(0);
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.byTooltip(RegExp(r'^More actions for ')).first,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      final offset = scroll.offset;
      await visibleTap(t, find.byTooltip(RegExp(r'^More actions for ')).first);
      await visibleTap(t, find.text('Status').last);
      final dropdown = find.byType(DropdownButtonFormField<String>).last;
      await t.tap(dropdown);
      await t.pumpAndSettle();
      await t.tap(find.text('Blocked').last);
      await t.pumpAndSettle();
      await t.enterText(input('Internal reason *'), 'Owner reviewed');
      await visibleTap(t, find.text('Save contact status'));
      expect(t.state(find.byType(PagedRecords)), same(listState));
      expect(scroll.offset, closeTo(offset, 1));
      expect(api.requests.last, containsPair('page', 2));
      expect(api.requests.last, containsPair('pageSize', 50));
      expect(api.requests.last, containsPair('search', 'State'));
      expect(api.requests.last, containsPair('amountMin', '100'));
      expect(api.requests.last, containsPair('amountMax', '5000'));
      expect(api.requests.last, containsPair('sortBy', 'name'));
      expect(find.text('Blocked · reminders off'), findsOneWidget);
      scroll.jumpTo(0);
      await t.pumpAndSettle();
      expect(
        t.widget<TextField>(input('Minimum amount · ₹')).controller!.text,
        '100',
      );
      expect(
        t.widget<TextField>(input('Maximum amount · ₹')).controller!.text,
        '5000',
      );
      expect(find.byKey(const ValueKey('sort-name')), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  for (final (action, combined) in [
    ('Note', false),
    ('Promise', false),
    ('Edit note', false),
    ('Status', false),
    ('Edit note', true),
    ('Status', true),
  ]) {
    testWidgets(
      '$action returns to the same LenDen tab, filtered page, expanded customer and scroll (combined totals: $combined)',
      (t) async {
        final api = StateGateway(combinedTotals: combined);
        for (final row in api.accounts) {
          row['latestNote'] = 'Initial state note';
        }
        api.ledgerFollowups.add({
          'id': 'existing-note',
          'customerId': 'state-50',
          'branchId': 'main',
          'kind': 'Note',
          'note': 'Existing conversation',
          'revision': 0,
        });
        final w = Workspace(api);
        await showPage(t, ShopShell(w: w, onLogout: () async {}));
        await visibleTap(t, find.text('LenDen').last);
        final search = input('Search name, phone, notes or entry ID');
        await t.enterText(search, 'State');
        await t.pump(const Duration(milliseconds: 350));
        await t.pumpAndSettle();
        await size50(t);
        await visibleTap(t, find.widgetWithText(TextButton, 'Next'));
        final listState = t.state(find.byType(PagedRecords));
        final scroll = t
            .widget<CustomScrollView>(find.byType(CustomScrollView))
            .controller!;
        scroll.jumpTo(0);
        await t.pumpAndSettle();
        final card = find.byKey(const ValueKey('ledger-account-state-50'));
        await t.scrollUntilVisible(
          find.byTooltip('More actions for State customer 50'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await visibleTap(
          t,
          find.descendant(of: card, matching: find.text('Account details')),
        );
        final expansion = find.descendant(
          of: card,
          matching: find.byType(ExpansionTile),
        );
        final expansionState = t.state(expansion);
        final menu = find.byTooltip('More actions for State customer 50');
        await t.ensureVisible(menu);
        await t.pumpAndSettle();
        final offset = scroll.offset;
        await visibleTap(t, menu);
        if (action == 'Status') {
          await visibleTap(t, find.text('Status').last);
          final dropdown = t.widget<DropdownButtonFormField<String>>(
            find.byType(DropdownButtonFormField<String>).last,
          );
          dropdown.onChanged!('DoNotContact');
          await t.pumpAndSettle();
          await t.enterText(input('Internal reason *'), 'Owner reviewed');
          await visibleTap(t, find.text('Save contact status'));
        } else {
          if (action == 'Edit note') {
            await visibleTap(t, find.text('View / edit notes').last);
            await visibleTap(t, find.text('Edit existing note'));
            await t.enterText(
              input('Existing note *'),
              'Corrected conversation',
            );
            await t.enterText(
              input('Reason for updating *'),
              'Owner correction',
            );
            await visibleTap(t, find.text('Update existing note'));
          } else {
            await visibleTap(
              t,
              find.text(action == 'Promise' ? 'Promise' : 'Add note').last,
            );
            expect(find.text('Record type'), findsNothing);
            expect(find.text('Next contact (optional)'), findsNothing);
            if (action == 'Promise') {
              await visibleTap(t, find.text('Promise date *'));
              await visibleTap(t, find.text('OK'));
            }
            if (action != 'Promise') {
              await t.enterText(
                input('Conversation / note *'),
                'Customer follow-up',
              );
            } else {
              expect(find.text('Note (optional)'), findsOneWidget);
            }
            await visibleTap(
              t,
              find.text(action == 'Promise' ? 'Save promise' : 'Save note'),
            );
          }
        }
        expect(find.byType(LenDenNotesPage), findsNothing);
        expect(
          t.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
          3,
        );
        expect(t.state(find.byType(PagedRecords)), same(listState));
        expect(t.state(expansion), same(expansionState));
        expect(scroll.offset, closeTo(offset, 1));
        expect(api.requests.last, containsPair('page', 2));
        expect(api.requests.last, containsPair('pageSize', 50));
        expect(api.requests.last, containsPair('search', 'State'));
        expect(t.testTextInput.isVisible, false);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'shared lists retain search, pagination and scroll after commands and manual refresh',
    (t) async {
      final api = StateGateway(), w = Workspace(api);
      await w.load();
      addTearDown(w.dispose);
      var refresh = 0;
      var status = 'InStock';
      late StateSetter update;
      await showPage(
        t,
        StatefulBuilder(
          builder: (c, set) {
            update = set;
            return PagedRecords(
              workspace: w,
              path: '/state/records',
              refreshToken: refresh,
              searchLabel: 'Find items',
              filters: {
                'status': status,
                'originalFrom': '2024-01-01',
                'originalTo': '2025-12-31',
              },
              row: (c, r, reload) => SizedBox(height: 70, child: Text(r.name)),
            );
          },
        ),
      );
      await t.enterText(input('Find items'), 'State');
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      await size50(t);
      await visibleTap(t, find.widgetWithText(TextButton, 'Next'));
      final scroll = t
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .controller!;
      final offset = scroll.offset;
      for (final refreshView in [
        w.changed,
        () => update(() => refresh++),
        () => w.revalidate(force: true),
      ]) {
        refreshView();
        await t.pumpAndSettle();
        expect(api.requests.last['page'], 2);
        expect(api.requests.last['pageSize'], 50);
        expect(api.requests.last['search'], 'State');
        expect(api.requests.last['status'], 'InStock');
        expect(api.requests.last['originalFrom'], '2024-01-01');
        expect(api.requests.last['originalTo'], '2025-12-31');
        expect(scroll.offset, closeTo(offset, 1));
        expect(
          t.widget<TextField>(input('Find items')).controller!.text,
          'State',
        );
      }
      update(() => status = 'Sold');
      await t.pumpAndSettle();
      expect(api.requests.last['status'], 'Sold');
      expect(api.requests.last['search'], 'State');
      expect(api.requests.last['pageSize'], 50);
      expect(api.requests.last['page'], 1);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'a shrinking last page falls back to the nearest valid page without losing search',
    (t) async {
      final api = StateGateway(), w = Workspace(api);
      await w.load();
      addTearDown(w.dispose);
      await showPage(
        t,
        PagedRecords(
          workspace: w,
          path: '/state/records',
          row: (c, r, reload) => Text(r.name),
        ),
      );
      await size50(t);
      await visibleTap(t, find.widgetWithText(TextButton, 'Next'));
      api.count = 50;
      w.changed();
      await t.pumpAndSettle();
      expect(api.requests.last['page'], 1);
      expect(api.requests.last['pageSize'], 50);
      expect(find.text('Page 1'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'resource refresh and retry preserve form, expansions and scroll while blocking stale actions',
    (t) async {
      var count = 0, actions = 0;
      Completer<Object?>? pending;
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      late VoidCallback reload;
      await showPage(
        t,
        ResourceView(
          load: () => pending?.future ?? Future.value(++count),
          builder: (c, data, refresh) {
            reload = refresh;
            return ListView(
              controller: scroll,
              children: [
                Text('Snapshot $data'),
                ExpansionTile(
                  title: const Text('More filters'),
                  children: const [
                    TextField(
                      decoration: InputDecoration(labelText: 'Draft filter'),
                    ),
                  ],
                ),
                FilledButton(
                  onPressed: () => actions++,
                  child: const Text('Record action'),
                ),
                const SizedBox(height: 2500),
              ],
            );
          },
        ),
      );
      await visibleTap(t, find.text('More filters'));
      await t.enterText(input('Draft filter'), 'Keep this draft');
      scroll.jumpTo(30);
      await t.pumpAndSettle();
      final offset = scroll.offset;
      final before = t.state(find.byType(TextField));
      pending = Completer<Object?>();
      reload();
      await t.pump();
      expect(t.state(find.byType(TextField)), same(before));
      expect(scroll.offset, offset);
      final pointer = find.ancestor(
        of: find.text('Record action'),
        matching: find.byType(IgnorePointer),
      );
      expect(
        pointer.evaluate().any((e) => (e.widget as IgnorePointer).ignoring),
        isTrue,
      );
      pending.completeError(const FormatException('Refresh unavailable'));
      await t.pumpAndSettle();
      expect(find.text('Refresh unavailable'), findsOneWidget);
      expect(t.state(find.byType(TextField)), same(before));
      pending = null;
      await visibleTap(t, find.text('Try again'));
      expect(t.state(find.byType(TextField)), same(before));
      expect(t.widget<TextField>(input('Draft filter')).controller, isNull);
      expect(find.text('Keep this draft'), findsOneWidget);
      expect(scroll.offset, offset);
      scroll.jumpTo(0);
      await t.pumpAndSettle();
      expect(find.text('Snapshot 2'), findsOneWidget);
      await visibleTap(t, find.text('Record action'));
      expect(actions, 1);
      expect(t.takeException(), isNull);
    },
  );
}
