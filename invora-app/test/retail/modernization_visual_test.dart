import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/features/inventory.dart';
import 'package:smart_plaza/retail/features/ledger.dart';
import 'package:smart_plaza/retail/features/reports.dart';
import 'package:smart_plaza/retail/features/sales.dart';
import 'package:smart_plaza/retail/retail_app.dart';
import 'package:smart_plaza/retail/presentation/design.dart';

import 'api_gateway_test.dart' show MemoryVault;

void main() {
  setUpAll(() async {
    final fonts = FontLoader('NotoSans')
      ..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/NotoSans-Bold.ttf'));
    await fonts.load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  for (final setting in [
    (320.0, false),
    (390.0, false),
    (1440.0, false),
    (390.0, true),
    (1440.0, true),
  ]) {
    final width = setting.$1, dark = setting.$2;
    testWidgets('modernization screen evidence at $width dark $dark', (
      t,
    ) async {
      const output = String.fromEnvironment('INVORA_VISUAL_DIR');
      t.view.physicalSize = Size(width, width > 1000 ? 1000 : 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final w = Workspace(DemoGateway());
      await w.load();
      await w.catalog();
      addTearDown(w.dispose);
      final screens = <String, Widget>{
        'login': LoginPage(vault: MemoryVault(), onConnected: (_) {}),
        'sell': Screen(
          title: 'Sell',
          body: SalesHub(w: w),
        ),
        'overview': Screen(
          title: 'Overview',
          body: OverviewPage(w: w, sell: () {}, ledger: () {}, stock: () {}),
        ),
        'stock': InventoryPage(w: w),
        'billing': CheckoutPage(w: w),
        'lenden': Screen(
          title: 'LenDen',
          body: LiveLedgerPage(w: w),
        ),
        'reports': ReportsPage(w: w, initialView: 'Growth'),
        'workspace': Screen(
          title: 'Workspace',
          body: WorkspaceMenu(w: w, logout: () async {}),
        ),
      };
      for (final entry in screens.entries) {
        final boundary = GlobalKey();
        await t.pumpWidget(
          MaterialApp(
            theme: dark ? Pro.darkTheme : Pro.theme,
            home: RepaintBoundary(key: boundary, child: entry.value),
          ),
        );
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: entry.key);
        if (output.isNotEmpty) {
          await t.runAsync(() async {
            final picture =
                await (boundary.currentContext!.findRenderObject()
                        as RenderRepaintBoundary)
                    .toImage();
            final data = await picture.toByteData(
              format: ui.ImageByteFormat.png,
            );
            await Directory(output).create(recursive: true);
            await File(
              '$output/${entry.key}-${width.toInt()}${dark ? '-dark' : ''}.png',
            ).writeAsBytes(data!.buffer.asUint8List());
            picture.dispose();
          });
        }
        await t.pumpWidget(const SizedBox());
        await t.pumpAndSettle();
      }
    });
  }
}
