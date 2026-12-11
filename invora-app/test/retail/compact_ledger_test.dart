import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/domain/records.dart';
import 'package:smart_plaza/retail/features/ledger.dart';
import 'package:smart_plaza/retail/features/cloud_account.dart';
import 'package:smart_plaza/retail/presentation/compact_ledger_card.dart';
import 'package:smart_plaza/retail/presentation/design.dart';

Json account(
  String id, {
  String safety = 'Clear',
  String phone = '9876500001',
  String balance = '5000.00',
}) => {
  'id': id,
  'name': 'Customer $id',
  'phone': phone,
  'netBalance': balance,
  'safetyStatus': safety,
  'firstOriginalDate': '2024-01-01',
};

class SelectionGateway extends DemoGateway {
  final rows = [
    account('a'),
    account('b'),
    account('flagged', safety: 'Fraud'),
    account('missing-phone', phone: ''),
    account('credit', balance: '-100.00'),
    account('settled', balance: '0.00'),
  ];
  Completer<Object?>? waitForAccounts;
  @override
  Future<Object?> get(String path, {Json query = const {}}) async {
    if (path == '/lenden/accounts') {
      if (waitForAccounts != null) return waitForAccounts!.future;
      final search = '${query['search'] ?? ''}';
      final values = rows
          .where((r) => '${r['name']}'.contains(search))
          .toList();
      final page = query['page'] as int? ?? 1,
          size = query['pageSize'] as int? ?? 20;
      return {
        'items': values.skip((page - 1) * size).take(size).toList(),
        'totalItems': values.length,
        'page': page,
        'pageSize': size,
      };
    }
    if (path == '/sync/status') {
      return {
        'firebase': 'ready',
        'sheets': 'pending',
        'currentRevision': 12,
        'lastMirroredRevision': 10,
        'lastBackupRevision': 9,
        'backup': 'synced',
        'backupBehind': true,
        'offsite': 'failed',
        'lastOffsiteUtc': '2026-12-03T15:30:00Z',
      };
    }
    return super.get(path, query: query);
  }
}

Future<void> ledger(WidgetTester t, Workspace w) async {
  t.view.physicalSize = const Size(430, 1800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      theme: Pro.theme,
      home: Screen(
        title: 'LenDen',
        body: LiveLedgerPage(w: w),
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> see(WidgetTester t, Finder finder) async {
  await t.ensureVisible(finder);
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final fonts = FontLoader('NotoSans')
      ..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/NotoSans-Bold.ttf'));
    await fonts.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });
  test(
    'reminder selection excludes flagged, credit, settled and invalid contacts',
    () {
      expect(canQueueLedgerReminder(Record(account('ok'))), isTrue);
      for (final r in [
        account('flag', safety: 'Blacklist'),
        account('empty', phone: ''),
        account('short', phone: '123'),
        account('settled', balance: '0.00'),
        account('credit', balance: '-1.00'),
      ]) {
        expect(canQueueLedgerReminder(Record(r)), isFalse);
      }
    },
  );

  for (final setting in [
    (375.0, 1.0, false),
    (320.0, 1.5, false),
    (800.0, 2.0, false),
    (320.0, 1.0, true),
    (375.0, 1.0, true),
    (320.0, 1.5, true),
  ]) {
    testWidgets(
      'compact account stays readable at ${setting.$1} scale ${setting.$2} request ${setting.$3}',
      (t) async {
        t.view.physicalSize = Size(setting.$1, 1500);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        final boundary = GlobalKey();
        var received = 0, given = 0;
        await t.pumpWidget(
          MaterialApp(
            theme: Pro.theme,
            home: Scaffold(
              body: SingleChildScrollView(
                child: MediaQuery(
                  data: MediaQueryData(
                    textScaler: TextScaler.linear(setting.$2),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: RepaintBoundary(
                      key: boundary,
                      child: CompactLedgerCard(
                        account: Record({
                          ...account('a'),
                          'name': 'Bahadur Singh',
                          'latestNote': 'Phone down payment',
                          'origins': [
                            {
                              'businessDate': '2024-01-01',
                              'originalAmount': '6000.00',
                              'remaining': '5000.00',
                            },
                          ],
                        }),
                        selected: false,
                        onSelect: (_) {},
                        onStatement: () {},
                        onReceive: () => received++,
                        requestOwnerCollection: setting.$3,
                        onGive: () => given++,
                        onNotes: () {},
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(find.text('Original date · 01/01/2024'), findsOneWidget);
        expect(find.text('Note: Phone down payment'), findsOneWidget);
        const preview = String.fromEnvironment('INVORA_VISUAL_DIR');
        if (preview.isNotEmpty && setting.$2 == 1) {
          await t.runAsync(() async {
            final image =
                await (boundary.currentContext!.findRenderObject()
                        as RenderRepaintBoundary)
                    .toImage(pixelRatio: 2);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            await Directory(preview).create(recursive: true);
            await File(
              '$preview/lenden-card${setting.$3 ? '-request-${setting.$1.toInt()}' : ''}.png',
            ).writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
        if (setting.$2 == 1 && setting.$1 >= 375) {
          expect(
            t.getSize(find.byType(CompactLedgerCard)).height,
            lessThan(260),
          );
        }
        final receive = find.widgetWithText(
          FilledButton,
          setting.$3 ? 'Request' : 'Receive',
        );
        expect(t.getSize(receive).height, greaterThanOrEqualTo(48));
        if (setting.$3) {
          expect(
            find.byTooltip('Ask the owner to collect this payment'),
            findsOneWidget,
          );
          final label = find.text('Request');
          expect(t.getRect(receive).contains(t.getRect(label).center), isTrue);
          if (setting.$2 == 1) {
            expect(
              t.getRect(receive).top,
              t.getRect(find.widgetWithText(OutlinedButton, 'Statement')).top,
            );
          }
        }
        await t.tap(receive);
        expect(received, 1);
        await t.tap(find.byTooltip('More actions for Bahadur Singh'));
        await t.pumpAndSettle();
        await t.tap(find.text('Give'));
        await t.pumpAndSettle();
        expect(given, 1);
        await t.tap(find.text('1 outstanding entry'));
        await t.pumpAndSettle();
        expect(find.text('Original amount'), findsOneWidget);
        expect(find.text('₹6,000.00'), findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'select page is tri-state, skips unsafe accounts, clears on search, and only reviews reminders',
    (t) async {
      final api = SelectionGateway(), w = Workspace(api);
      await w.load();
      await ledger(t, w);
      expect(find.text('Collection focus'), findsNothing);
      expect(find.text('Filters & tools'), findsOneWidget);
      final all = find.byKey(const ValueKey('ledger-select-page'));
      await see(t, all);
      await t.tap(all);
      await t.pumpAndSettle();
      expect(find.text('2 eligible · 2 selected'), findsOneWidget);
      expect(t.widget<Checkbox>(all).value, isTrue);
      final first = find.byWidgetPredicate(
        (v) =>
            v is Checkbox &&
            v.semanticLabel == 'Select Customer a for reminders',
      );
      await see(t, first);
      await t.tap(first);
      await t.pumpAndSettle();
      expect(t.widget<Checkbox>(all).value, isNull);
      await see(t, all);
      await t.tap(all);
      await t.pumpAndSettle();
      expect(find.text('2 eligible · 2 selected'), findsOneWidget);
      await t.tap(all);
      await t.pumpAndSettle();
      expect(find.text('2 eligible · 0 selected'), findsOneWidget);
      await t.tap(all);
      await t.pumpAndSettle();
      final review = find.text('Review reminders (2)');
      await see(t, review);
      await t.tap(review);
      await t.pumpAndSettle();
      expect(find.text('Customer a'), findsOneWidget);
      expect(find.text('Customer b'), findsOneWidget);
      expect(find.text('Customer flagged'), findsNothing);
      expect(api.payments, isEmpty);
      await t.pageBack();
      await t.pumpAndSettle();
      await see(t, find.byType(TextField).first);
      await t.enterText(find.byType(TextField).first, 'Customer b');
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      expect(find.text('1 eligible · 0 selected'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      w.dispose();
    },
  );

  testWidgets(
    'page selection does not select other pages; refresh clears and disables stale controls',
    (t) async {
      final api = SelectionGateway();
      api.rows.clear();
      api.rows.addAll(List.generate(23, (i) => account('person$i')));
      final w = Workspace(api);
      await w.load();
      await ledger(t, w);
      final all = find.byKey(const ValueKey('ledger-select-page'));
      await see(t, all);
      await t.tap(all);
      await t.pumpAndSettle();
      expect(find.text('20 eligible · 20 selected'), findsOneWidget);
      await t.scrollUntilVisible(
        find.text('Next'),
        500,
        scrollable: find.byType(Scrollable).first,
        maxScrolls: 60,
      );
      await t.tap(find.text('Next'));
      await t.pumpAndSettle();
      await see(t, all);
      expect(find.text('3 eligible · 20 selected'), findsOneWidget);
      expect(t.widget<Checkbox>(all).value, isFalse);
      api.waitForAccounts = Completer<Object?>();
      w.revalidate(force: true);
      await t.pump();
      expect(t.widget<Checkbox>(all).onChanged, isNull);
      expect(find.text('Review reminders (20)'), findsNothing);
      api.waitForAccounts!.completeError(Exception('network unavailable'));
      await t.pumpAndSettle();
      expect(t.widget<Checkbox>(all).onChanged, isNull);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      w.dispose();
    },
  );

  testWidgets(
    'recovery distinguishes pending workbook, snapshot revision and failed offsite copy',
    (t) async {
      final w = Workspace(SelectionGateway());
      await w.load();
      t.view.physicalSize = const Size(800, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: SyncStatusPage(w: w),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Saved database revision'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(find.text('10'), findsOneWidget);
      expect(find.text('9'), findsOneWidget);
      expect(find.textContaining('workbook is catching up'), findsOneWidget);
      expect(
        find.textContaining('latest Backblaze copy failed'),
        findsOneWidget,
      );
      expect(find.textContaining('03/12/2026 15:30 UTC'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      w.dispose();
    },
  );
}
