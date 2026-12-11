import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/domain/records.dart';
import 'package:smart_plaza/retail/features/settings_staff.dart';
import 'package:smart_plaza/retail/presentation/design.dart';

class OwnerToolsGateway extends DemoGateway {
  Json? saved;
  @override
  Future<Object?> get(String path, {Json query = const {}}) async {
    if (path == '/staff-activity') {
      return {
        'items': [
          {
            'id': 'owner',
            'name': 'Vahid',
            'role': 'Owner',
            'count': 2,
            'isActive': true,
          },
          {
            'id': 'staff',
            'name': 'Rahul',
            'role': 'Staff',
            'count': 1,
            'isActive': true,
          },
        ],
      };
    }
    if (path == '/audit-logs') {
      return {
        'items': [
          {
            'id': 'a',
            'title': 'Updated entry note',
            'actorName': 'Rahul',
            'createdAtUtc': '2026-12-09T10:00:00Z',
            'changes': [
              {
                'subject': 'Bahadur Singh',
                'operation': 'Updated',
                'changes': [
                  {
                    'label': 'Note',
                    'before': 'Old conversation',
                    'after': 'Will pay Friday',
                  },
                ],
              },
            ],
          },
        ],
        'totalItems': 1,
      };
    }
    return super.get(path, query: query);
  }

  @override
  Future<Object?> send(
    String path,
    Json body, {
    String method = 'POST',
    required String key,
  }) async {
    saved = body;
    return {'id': 'saved'};
  }
}

Future<void> show(WidgetTester t, Widget child) async {
  t.view.physicalSize = const Size(430, 1800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(MaterialApp(theme: Pro.theme, home: child));
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'team activity begins with people and opens readable previous and updated values',
    (t) async {
      final w = Workspace(OwnerToolsGateway());
      await w.load();
      addTearDown(w.dispose);
      await show(t, ActivityPage(w: w));
      expect(find.text('Vahid · Owner'), findsOneWidget);
      expect(find.text('Rahul · Staff'), findsOneWidget);
      await t.tap(find.text('Rahul · Staff'));
      await t.pumpAndSettle();
      expect(find.text('Updated entry note'), findsOneWidget);
      await t.tap(find.text('Updated · Bahadur Singh'));
      await t.pumpAndSettle();
      expect(find.text('Before: Old conversation'), findsOneWidget);
      expect(find.text('After: Will pay Friday'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'collection switch is visible and saves an explicit opt-in independent from bundles',
    (t) async {
      final api = OwnerToolsGateway(), w = Workspace(api);
      await w.load();
      addTearDown(w.dispose);
      await show(
        t,
        StaffEditor(
          w: w,
          original: const Record({
            'id': 's',
            'displayName': 'Rahul',
            'login': 'rahul@example.test',
            'isActive': true,
            'branchIds': ['main'],
            'permissions': [
              'customers.view',
              'customers.credit.view',
              'payments.create',
            ],
          }),
        ),
      );
      final toggle = find.widgetWithText(
        SwitchListTile,
        'Receive existing LenDen payments',
      );
      await t.scrollUntilVisible(
        toggle,
        400,
        scrollable: find.byType(Scrollable).first,
      );
      expect(t.widget<SwitchListTile>(toggle).value, false);
      await t.tap(toggle);
      await t.pumpAndSettle();
      expect(t.widget<SwitchListTile>(toggle).value, true);
      await t.tap(find.text('Save access'));
      await t.pumpAndSettle();
      expect(api.saved?['lendenCollectionEnabled'], true);
      expect(api.saved?['permissions'], contains('lenden.collect'));
      expect(api.saved?['permissions'], contains('customers.credit.view'));
      expect(t.takeException(), isNull);
    },
  );
}
