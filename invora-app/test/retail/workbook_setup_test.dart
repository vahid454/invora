import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/domain/gateway.dart';
import 'package:smart_plaza/retail/domain/records.dart';
import 'package:smart_plaza/retail/features/workbook_setup.dart';
import 'package:smart_plaza/retail/presentation/design.dart';

class WorkbookSpy extends DemoGateway {
  int attempts = 0;
  bool failOnce = false;
  final requests = <Json>[];
  @override
  Future<Object?> preview(String path, Json body) async {
    if (path != '/workbook/prepare') {
      throw StateError('Unexpected mutation $path');
    }
    attempts++;
    requests.add(body);
    if (failOnce && attempts == 1) {
      throw const RetailFailure('Offline for test');
    }
    return {
      'linked': true,
      'spreadsheetId': 'shop_workbook_identifier_123',
      'ownerEmail': 'registered-owner@example.test',
      'workbookUrl': 'https://docs.google.com/spreadsheets/d/shop_workbook_identifier_123/edit',
    };
  }
}

void main() {
  for (final width in [360.0, 800.0]) {
    testWidgets(
      'linked workbook uses the actual registered owner and fits width $width',
      (t) async {
        t.view.physicalSize = Size(width, 1000);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        final api = WorkbookSpy(), w = Workspace(api);
        await w.load();
        await t.pumpWidget(
          MaterialApp(
            theme: Pro.theme,
            home: WorkbookSetupPage(w: w),
          ),
        );
        await t.pumpAndSettle();
        expect(
          find.text('Linked owner: registered-owner@example.test'),
          findsOneWidget,
        );
        expect(find.text('Open shop workbook'), findsOneWidget);
        expect(find.text('Connect Google Sheets'), findsNothing);
        expect(api.attempts, 1);
        expect(api.requests.single.keys, ['requestId']);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
        w.dispose();
      },
    );
  }
  testWidgets('connection preparation can retry a failed request', (t) async {
    final api = WorkbookSpy()..failOnce = true, w = Workspace(api);
    await w.load();
    await t.pumpWidget(
      MaterialApp(
        theme: Pro.theme,
        home: WorkbookSetupPage(w: w),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Could not load this page'), findsOneWidget);
    await t.tap(find.text('Try again'));
    await t.pumpAndSettle();
    expect(api.attempts, 2);
    expect(find.text('Open shop workbook'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    w.dispose();
  });
}
