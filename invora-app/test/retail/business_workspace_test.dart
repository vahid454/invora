// ignore_for_file: curly_braces_in_flow_control_structures
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/domain/records.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/features/business_workspace.dart';
import 'package:smart_plaza/retail/presentation/design.dart';

class WorkspaceSpy extends DemoGateway {
  final queries = <Json>[];
  @override
  Future<Object?> get(String path, {Json query = const {}}) async {
    queries.add({'path': path, ...query});
    if (path == '/workspace-health')
      return {
        'shopName': 'Test Shop',
        'checks': [
          {'id': 'shop', 'title': 'Shop details', 'done': true},
        ],
        'status': {'backup': 'synced', 'lastBackupUtc': '2026-12-01T15:30:00Z'},
        'backupSchedule': 'Daily 9 PM',
      };
    if (path == '/finance')
      return {
        'items': [
          {
            'id': 'sale',
            'provider': 'BAJAJ',
            'number': 'INV-1',
            'customer': 'Test Customer',
            'businessDate': '2026-11-28',
            'assigned': '100',
            'received': '60',
            'remaining': '40',
          },
        ],
        'totalItems': 1,
        'page': 1,
        'pageSize': 20,
      };
    if (path.endsWith('/history'))
      return {
        'items': [
          {
            'id': 'event',
            'kind': 'Note',
            'title': 'Payment promise',
            'detail': 'Call after 6 PM',
            'businessDate': '2026-11-28',
          },
        ],
        'totalItems': 1,
        'page': 1,
        'pageSize': 20,
      };
    return super.get(path, query: query);
  }
}

void main() {
  for (final width in [320.0, 800.0]) {
    testWidgets('new workspace screens fit width $width with scaled text', (
      t,
    ) async {
      t.view.physicalSize = Size(width, 1000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final api = WorkspaceSpy(), w = Workspace(api);
      await w.load();
      addTearDown(w.dispose);
      for (final page in [
        DailyClosingPage(w: w),
        FinanceWorkspacePage(w: w),
        OwnerAlertsPage(w: w),
        SetupHealthPage(w: w),
        RecordHistoryPage(w: w, path: '/customers/a/history', title: 'History'),
      ]) {
        await t.pumpWidget(
          MaterialApp(
            theme: Pro.theme,
            builder: (c, child) => MediaQuery(
              data: MediaQuery.of(c)
                  .copyWith(textScaler: TextScaler.linear(1.3)),
              child: child!,
            ),
            home: page,
          ),
        );
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      }
    });
  }
  testWidgets(
    'finance filter uses provider and status, preserving separation from LenDen',
    (t) async {
      final api = WorkspaceSpy(), w = Workspace(api);
      await w.load();
      addTearDown(w.dispose);
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: FinanceWorkspacePage(w: w),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Provider remaining'), findsOneWidget);
      await t.tap(find.text('Settled'));
      await t.pumpAndSettle();
      expect(
        api.queries.lastWhere((q) => q['path'] == '/finance')['status'],
        'settled',
      );
    },
  );
}
