import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:smart_plaza/retail/presentation/design.dart';
import 'package:smart_plaza/retail/presentation/business_charts.dart';
import 'package:smart_plaza/retail/presentation/retail_components.dart';
import 'package:smart_plaza/retail/presentation/money_views.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/retail_app.dart';

import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/domain/records.dart';
import 'package:smart_plaza/retail/presentation/async_views.dart';

import 'api_gateway_test.dart' show MemoryVault;

class BrokenAppearanceVault extends MemoryVault {
  @override
  Future<void> write(String key, String value) async =>
      throw StateError('disk unavailable');
}

class TableGateway extends DemoGateway {
  Completer<Object?>? next;
  @override
  Future<Object?> get(String path, {Json query = const {}}) =>
      path == '/customers' && next != null
      ? next!.future
      : super.get(path, query: query);
}

Future<void> mount(
  WidgetTester t,
  Widget child, {
  bool dark = false,
  double width = 390,
  double scale = 1,
}) async {
  t.view.physicalSize = Size(width, 1100);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      theme: dark ? Pro.darkTheme : Pro.theme,
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          child: Padding(padding: const EdgeInsets.all(16), child: child),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  testWidgets('login headings follow the dark theme and fields remain usable', (t) async {
    await t.pumpWidget(MaterialApp(
      theme: Pro.darkTheme,
      home: LoginPage(vault: MemoryVault(), onConnected: (_) {}),
    ));
    await t.pumpAndSettle();
    for (final label in ['One shop.\nEverything in hand.', 'Welcome back']) {
      final heading = t.widget<Text>(find.text(label));
      expect(heading.style!.color, Pro.darkTheme.colorScheme.onSurface);
    }
    await t.enterText(find.byType(TextFormField).first, 'owner@example.com');
    expect(find.text('owner@example.com'), findsOneWidget);
    expect(find.text('Open my shop'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'payment methods show tappable totals with an optional report chart',
    (t) async {
      final rows = [
        const Record({'method': 1, 'received': '500.00', 'paid': '0.00'}),
      ];
      int? selected;
      await mount(
        t,
        PaymentBoard(rows: rows, onMethod: (method) => selected = method),
      );
      expect(find.byType(BusinessChart), findsNothing);
      await t.tap(find.text('Cash'));
      expect(selected, 1);
      await mount(t, PaymentBoard(rows: rows, showReceiptsChart: true));
      expect(find.byType(BusinessChart), findsOneWidget);
    },
  );
  test(
    'appearance is local, persisted and restored without shop fields',
    () async {
      final vault = MemoryVault(), a = AppearanceController(vault);
      await a.select(ThemeMode.dark);
      expect(vault.values, {'appearance': 'dark'});
      final b = AppearanceController(vault);
      await b.restore();
      expect(b.mode, ThemeMode.dark);
      vault.values['appearance'] = 'unknown';
      await b.restore();
      expect(b.mode, ThemeMode.system);
      a.dispose();
      b.dispose();
    },
  );
  test(
    'appearance write failure rolls back instead of claiming saved',
    () async {
      final a = AppearanceController(BrokenAppearanceVault());
      await expectLater(a.select(ThemeMode.dark), throwsStateError);
      expect(a.mode, ThemeMode.system);
      a.dispose();
    },
  );
  testWidgets('form validation remains mounted after scrolling to footer', (
    t,
  ) async {
    final key = GlobalKey<FormState>();
    await t.pumpWidget(
      MaterialApp(
        theme: Pro.theme,
        home: Scaffold(
          body: BodyList(
            children: [
              Form(
                key: key,
                child: TextFormField(validator: requiredValue),
              ),
              const SizedBox(height: 3000),
              const Text('End of form'),
            ],
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.drag(find.byType(Scrollable).first, const Offset(0, -3000));
    await t.pumpAndSettle();
    expect(key.currentState, isNotNull);
    expect(key.currentState!.validate(), isFalse);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('desktop records cannot act on loading or failed refresh data', (
    t,
  ) async {
    t.view.physicalSize = const Size(1440, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final api = TableGateway(), w = Workspace(api);
    await w.load();
    addTearDown(w.dispose);
    var opened = 0;
    await t.pumpWidget(
      MaterialApp(
        theme: Pro.theme,
        home: Scaffold(
          body: PagedRecords(
            workspace: w,
            path: '/customers',
            desktopColumns: const ['Customer'],
            desktopCells: (r) => [r.name],
            onDesktopOpen: (c, r, reload) => opened++,
            row: (c, r, reload) => Text(r.name),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byType(DataTable), findsOneWidget);
    final name = api.customers.first['name'] as String;
    api.next = Completer<Object?>();
    w.changed();
    await t.pump();
    await t.tap(find.text(name).first, warnIfMissed: false);
    expect(opened, 0);
    api.next!.completeError(const FormatException('Connection interrupted'));
    await t.pumpAndSettle();
    await t.tap(find.text(name).first, warnIfMissed: false);
    expect(opened, 0);
    api.next = null;
    w.changed();
    await t.pumpAndSettle();
    await t.tap(find.text(name).first);
    expect(opened, 1);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('large chart bounds drawing but retains exact paginated values', (
    t,
  ) async {
    await mount(
      t,
      BusinessChart(
        title: 'Models',
        values: [for (var i = 0; i < 150; i++) ChartValue('Model $i', i * 100)],
      ),
    );
    expect(find.textContaining('first 120 of 150'), findsOneWidget);
    await t.tap(find.text('View exact values'));
    await t.pumpAndSettle();
    expect(find.text('Model 0'), findsOneWidget);
    expect(find.text('Model 20'), findsNothing);
    await t.ensureVisible(find.byTooltip('Next values page'));
    await t.tap(find.byTooltip('Next values page'));
    await t.pumpAndSettle();
    expect(find.text('Model 20'), findsOneWidget);
    expect(find.text('Model 0'), findsNothing);
    expect(t.takeException(), isNull);
  });
  for (final dark in [false, true]) {
    test('theme text and action contrast is legible dark $dark', () {
      final t = dark ? Pro.darkTheme : Pro.theme;
      double ratio(Color a, Color b) {
        final x = a.computeLuminance(), y = b.computeLuminance();
        return ((x > y ? x : y) + .05) / ((x < y ? x : y) + .05);
      }

      expect(
        ratio(t.colorScheme.onSurface, t.colorScheme.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        ratio(t.colorScheme.onSurfaceVariant, t.colorScheme.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        ratio(t.colorScheme.primary, t.colorScheme.onPrimary),
        greaterThanOrEqualTo(4.5),
      );
    });
    testWidgets('chart signed, zero and empty states dark $dark', (t) async {
      for (final values in [
        <ChartValue>[],
        [const ChartValue('No receipts', 0)],
        [const ChartValue('Return', -25000), const ChartValue('Sales', 60000)],
      ]) {
        await mount(
          t,
          BusinessChart(
            title: 'Transactions',
            kind: BusinessChartKind.donut,
            values: values,
          ),
          dark: dark,
          width: 320,
          scale: 1.5,
        );
        if (values.isEmpty) {
          expect(
            find.textContaining('No data for these filters'),
            findsOneWidget,
          );
        }
        if (values.any((v) => v.value < 0)) {
          expect(find.textContaining('Signed values'), findsOneWidget);
        }
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      }
    });
    testWidgets('chart exact values and keyboard navigation dark $dark', (
      t,
    ) async {
      await mount(
        t,
        const BusinessChart(
          title: 'Daily sales',
          kind: BusinessChartKind.line,
          values: [
            ChartValue('01/01/2026', 10000),
            ChartValue('02/01/2026', 15000),
          ],
        ),
        dark: dark,
      );
      await t.tap(find.byTooltip('Next chart value'));
      await t.pumpAndSettle();
      expect(find.text('02/01/2026\n₹150.00'), findsOneWidget);
      await t.tap(find.text('View exact values'));
      await t.pumpAndSettle();
      expect(find.text('₹100.00'), findsOneWidget);
      expect(find.text('₹150.00'), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('financial cards retain full figures in narrow layouts', (
    t,
  ) async {
    await mount(
      t,
      const SummaryGrid(
        minWidth: 150,
        children: [
          MetricCard(
            label: 'Actual money received',
            value: '₹99,99,99,999.99',
            icon: Icons.payments_outlined,
          ),
          MetricCard(
            label: 'Devices in stock',
            value: '1000',
            icon: Icons.smartphone,
          ),
        ],
      ),
      width: 320,
      scale: 1.5,
    );
    expect(find.text('₹99,99,99,999.99'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'scanner guide does not intercept hardware or camera interaction',
    (t) async {
      var taps = 0;
      await mount(
        t,
        SizedBox(
          height: 280,
          child: Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                onTap: () => taps++,
                child: const ColoredBox(color: Colors.black),
              ),
              const ScannerFrame(),
            ],
          ),
        ),
      );
      await t.tap(find.byType(ScannerFrame));
      expect(taps, 1);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'desktop collapse keeps selected tab and appearance keeps workspace',
    (t) async {
      t.view.physicalSize = const Size(1440, 1000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        RetailApp(vault: MemoryVault(), initialGateway: DemoGateway()),
      );
      await t.pumpAndSettle();
      final first = t.widget<ShopShell>(find.byType(ShopShell)).w;
      await t.tap(find.text('LenDen').last);
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Collapse navigation'));
      await t.pumpAndSettle();
      expect(
        t.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex,
        3,
      );
      final scope = t.element(find.byType(ShopShell));
      await AppearanceScope.maybeOf(scope)!.select(ThemeMode.dark);
      await t.pumpAndSettle();
      expect(
        identical(first, t.widget<ShopShell>(find.byType(ShopShell)).w),
        isTrue,
      );
      expect(
        t.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex,
        3,
      );
      expect(
        Theme.of(t.element(find.byType(NavigationRail))).brightness,
        Brightness.dark,
      );
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
  );
}
