import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_plaza/inovra/inovra_app.dart';
import 'package:smart_plaza/inovra/data/demo_shop_repository.dart';

void main() {
  for (final width in [360.0, 390.0, 768.0]) {
    testWidgets('all primary modules fit a $width pixel device', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(InovraApp(repository: DemoShopRepository()));
      await tester.pumpAndSettle();
      expect(find.text('Inovra'), findsOneWidget);
      expect(
        find.text('Sample data · changes reset when you leave'),
        findsOneWidget,
      );
      for (final label in ['Stock', 'Sell', 'LenDen', 'More', 'Today']) {
        await tester.tap(find.widgetWithText(NavigationDestination, label));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$label at $width');
      }
    });
  }
  testWidgets('large system text does not overflow core pages', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(InovraApp(repository: DemoShopRepository()));
    await tester.pumpAndSettle();
    for (final label in ['Stock', 'Sell', 'LenDen', 'More']) {
      await tester.tap(find.widgetWithText(NavigationDestination, label));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: label);
    }
  });
  testWidgets(
    'welcome has a deliberate demo entry and no old role-selection screen',
    (tester) async {
      await tester.pumpWidget(const InovraApp());
      await tester.pumpAndSettle();
      expect(find.text('Inovra'), findsOneWidget);
      expect(find.text('Login as'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Explore the new design'),
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Explore the new design'));
      await tester.pumpAndSettle();
      expect(find.text('DEMO'), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'reports and invoice history are reached from the redesigned menu',
    (tester) async {
      await tester.pumpWidget(InovraApp(repository: DemoShopRepository()));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NavigationDestination, 'More'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Reports'));
      await tester.tap(find.text('Reports'));
      await tester.pumpAndSettle();
      expect(find.text('Know your numbers.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
