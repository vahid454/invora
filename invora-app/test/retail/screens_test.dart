import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/retail_app.dart';
import 'package:smart_plaza/retail/features/parties.dart';
import 'package:smart_plaza/retail/features/contact_import.dart';
import 'package:smart_plaza/retail/features/billing_recipient.dart';
import 'package:smart_plaza/retail/features/inventory.dart';
import 'package:smart_plaza/retail/features/purchases.dart';
import 'package:smart_plaza/retail/features/sales.dart';
import 'package:smart_plaza/retail/features/quotations.dart';
import 'package:smart_plaza/retail/features/ledger.dart';
import 'package:smart_plaza/retail/features/reports.dart';
import 'package:smart_plaza/retail/features/settings_staff.dart';
import 'package:smart_plaza/retail/features/used_phones.dart';
import 'package:smart_plaza/retail/presentation/design.dart';
import 'package:smart_plaza/retail/domain/records.dart';

import 'package:smart_plaza/retail/features/add_item.dart';
import 'package:smart_plaza/retail/features/operations.dart';
import 'package:smart_plaza/retail/scanning/label_parser.dart';
import 'package:smart_plaza/retail/scanning/device_batch.dart';
import 'package:smart_plaza/retail/scanning/batch_receive.dart';

import 'api_gateway_test.dart' show MemoryVault;

void main() {
  testWidgets(
    'keyboard scanner adds distinct devices without restarting the batch',
    (t) async {
      final batch = DeviceBatch(expected: 2);
      await t.pumpWidget(
        MaterialApp(
          home: BatchReceivePage(model: 'Test phone', batch: batch),
        ),
      );
      await t.tap(find.text('External scanner'));
      await t.pumpAndSettle();
      final input = find.widgetWithText(TextField, 'Scan the next device');
      for (final code in [
        '490154203237518',
        '490154203237518',
        '356789012345686',
      ]) {
        await t.enterText(input, code);
        await t.testTextInput.receiveAction(TextInputAction.done);
        await t.pumpAndSettle();
      }
      expect(batch.items.map(batch.identity), [
        '490154203237518',
        '356789012345686',
      ]);
      expect(find.text('Use 2 / 2 reviewed devices'), findsOneWidget);
    },
  );
  for (final setting in [
    (360.0, false),
    (480.0, false),
    (800.0, false),
    (360.0, true),
    (800.0, true),
    (1440.0, true),
  ]) {
    final width = setting.$1, dark = setting.$2;
    testWidgets(
      'every rebuilt module renders at width $width with scaled text dark $dark',
      (t) async {
        t.view.physicalSize = Size(width, 900);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        final w = Workspace(DemoGateway());
        await w.load();
        await w.catalog();
        final pages = <Widget>[
          ContactImportPage(w: w),
          BillingRecipientEditor(w: w, initial: {'name': 'Family recipient'}),
          BatchReceivePage(
            model: 'iPhone 18 Pro',
            batch: DeviceBatch(expected: 10),
          ),
          DeviceDetail(w: w, id: 'u1'),
          ProductStockDetail(
            w: w,
            product: Record(
              (w.api as DemoGateway).products.firstWhere(
                (p) => p['id'] == 'p2',
              ),
            ),
            stock: Record((w.api as DemoGateway).bulk.first),
          ),
          RepairsPage(w: w),
          RepairEditor(w: w),
          RepairDetail(w: w, id: 'repair-demo'),
          ShiftsPage(w: w),
          OwnerReviewPage(w: w),
          ReportsPage(w: w, initialView: 'Growth'),
          InventoryPage(w: w),
          AddItemPage(
            w: w,
            initialLabel: parseDeviceLabel(
              'Nothing Phone (4a)\nModel: A069\nRAM/ROM: 8GB / 128GB\nColour: Black\nIMEI 1: 356789012345678',
            ),
          ),
          PartiesPage(w: w),
          InventoryPage(w: w, choosing: true),
          ProductEditor(w: w),
          ReceiptLineEditor(w: w),
          AddItemPage(w: w),
          PurchasesPage(w: w),
          PurchaseEditor(w: w),
          CheckoutPage(w: w),
          InvoicesPage(w: w),
          Screen(
            title: 'LenDen',
            body: LiveLedgerPage(w: w),
          ),
          MoneyPage(w: w),
          ExistingDuePage(w: w),
          RegisterImportPage(w: w),
          FollowUpPage(
            w: w,
            person: Record(
              w.api is DemoGateway
                  ? (w.api as DemoGateway).customers.first
                  : {},
            ),
          ),
          ReportsPage(w: w),
          ReportsPage(w: w, initialView: 'Payments'),
          ReportsPage(w: w, initialView: 'Finance'),
          ReportsPage(w: w, initialView: 'Stock'),
          QuotationsPage(w: w),
          Screen(
            title: 'Overview',
            body: OverviewPage(w: w, sell: () {}, ledger: () {}, stock: () {}),
          ),
          PaymentsPage(w: w),
          ExpensesPage(w: w),
          ExpenseEditor(w: w),
          TransfersPage(w: w),
          OldPhonesPage(w: w),
          OldPhoneEditor(w: w),
          StaffPage(w: w),
          StaffEditor(w: w),
          ActivityPage(w: w),
          ShopSettingsPage(w: w),
          CatalogSettingsPage(w: w),
          PasswordPage(w: w),
          BranchesPage(w: w),
          WorkspaceMenu(w: w, logout: () async {}),
        ];
        for (final page in pages) {
          await t.pumpWidget(
            MaterialApp(
              theme: dark ? Pro.darkTheme : Pro.theme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(1.3)),
                child: child!,
              ),
              home: page is InventoryPage || page is WorkspaceMenu
                  ? Scaffold(body: page)
                  : page,
            ),
          );
          await t.pumpAndSettle();
          expect(
            t.takeException(),
            isNull,
            reason: '${page.runtimeType} initial layout',
          );
          final scroll = find.byType(Scrollable);
          if (scroll.evaluate().isNotEmpty) {
            await t.drag(scroll.first, const Offset(0, -700));
            await t.pumpAndSettle();
            expect(
              t.takeException(),
              isNull,
              reason: '${page.runtimeType} scroll layout',
            );
          }
          await t.pumpWidget(const SizedBox());
          await t.pumpAndSettle();
        }
        w.dispose();
      },
    );
  }
  testWidgets(
    'stock model expands into paginated items in the same workspace',
    (t) async {
      final w = Workspace(DemoGateway());
      await w.load();
      await w.catalog();
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: Scaffold(body: InventoryPage(w: w)),
        ),
      );
      await t.pumpAndSettle();
      final tiles = find.byType(ExpansionTile);
      expect(tiles, findsWidgets);
      await t.tap(tiles.first);
      await t.pumpAndSettle();
      final more = find.textContaining('items here');
      await t.ensureVisible(more.first);
      await t.tap(more.first);
      await t.pumpAndSettle();
      expect(find.text('All stock models'), findsOneWidget);
      expect(find.text('View all items / devices'), findsNothing);
      expect(find.byType(InventoryPage), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.tap(find.text('All stock models'));
      await t.pumpAndSettle();
      expect(find.byType(ExpansionTile), findsWidgets);
      await t.pumpWidget(const SizedBox());
      w.dispose();
    },
  );
  testWidgets(
    'report filters are reachable and Growth is a visible report tab',
    (t) async {
      final w = Workspace(DemoGateway());
      await w.load();
      await w.catalog();
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: ReportsPage(w: w),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Growth'), findsOneWidget);
      await t.tap(find.text('Filter category, brand, finance or staff'));
      await t.pumpAndSettle();
      expect(find.text('Report filters'), findsOneWidget);
      await t.tap(find.text('Apply filters'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      w.dispose();
    },
  );
  testWidgets(
    'default entry is new Invora design and all five tabs are reachable',
    (t) async {
      await t.pumpWidget(
        RetailApp(vault: MemoryVault(), initialGateway: DemoGateway()),
      );
      await t.pumpAndSettle();
      expect(find.text('SALES TODAY'), findsOneWidget);
      expect(find.text('Scan & bill'), findsOneWidget);
      for (final label in [
        'Stock',
        'Sell',
        'LenDen',
        'Workspace',
        'Overview',
      ]) {
        await t.tap(find.text(label).last);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      }
      expect(find.text('Welcome to Expo'), findsNothing);
    },
  );
  testWidgets('ledger page size is above the results and selectable', (
    t,
  ) async {
    final w = Workspace(DemoGateway());
    await w.load();
    await t.pumpWidget(
      MaterialApp(
        theme: Pro.theme,
        home: Scaffold(body: LiveLedgerPage(w: w)),
      ),
    );
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text('Per page '),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('20'), findsWidgets);
    await t.ensureVisible(find.byType(DropdownButton<int>));
    await t.pumpAndSettle();
    await t.tap(find.byType(DropdownButton<int>));
    await t.pumpAndSettle();
    await t.tap(find.text('50').last);
    await t.pumpAndSettle();
    expect(find.text('50'), findsWidgets);
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'ordinary Add item is reachable while selecting stock for a sale',
    (t) async {
      final w = Workspace(DemoGateway());
      await w.load();
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: InventoryPage(w: w, choosing: true),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Add item'));
      await t.pumpAndSettle();
      expect(find.text('Add item to stock'), findsOneWidget);
      expect(find.text('Category *'), findsOneWidget);
      expect(find.text('IMEI · 15 digits *'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'a customer promise or note is reachable from the compact LenDen card',
    (t) async {
      final w = Workspace(DemoGateway());
      await w.load();
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: Scaffold(body: LiveLedgerPage(w: w)),
        ),
      );
      await t.pumpAndSettle();
      final button = find.byTooltip('More actions for Vahid Mansuri');
      await t.scrollUntilVisible(
        button,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      await t.tap(button.first);
      await t.pumpAndSettle();
      await t.tap(find.text('Add note'));
      await t.pumpAndSettle();
      expect(find.text('Save note'), findsOneWidget);
      expect(find.text('Record type'), findsNothing);
      expect(find.text('Next contact (optional)'), findsNothing);
      expect(find.text('Conversation / note *'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      w.dispose();
    },
  );
}
