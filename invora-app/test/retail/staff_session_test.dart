import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/domain/records.dart';
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/retail_app.dart';
import 'package:smart_plaza/retail/features/ledger.dart';
import 'package:smart_plaza/retail/features/settings_staff.dart';
import 'package:smart_plaza/retail/presentation/design.dart';

class SetupStaff extends DemoGateway {
  bool requiredChange = true;
  @override
  RetailUser get user => RetailUser(
    id: 'staff',
    login: 'staff@example.test',
    name: 'Staff',
    owner: false,
    requiresPasswordChange: requiredChange,
    permissions: ['sales.view', 'customers.view'],
    branches: ['main'],
  );
  @override
  Future<Object?> send(
    String path,
    Json body, {
    String method = 'POST',
    required String key,
  }) async {
    if (path == '/auth/change-password') {
      requiredChange = false;
      return null;
    }
    return super.send(path, body, method: method, key: key);
  }
}

class ContactCheck extends DemoGateway {
  Json? querySent;
  @override
  bool get isDemo => false;
  @override
  Future<Object?> get(String path, {Json query = const {}}) async {
    querySent = query;
    return {
      'party': {
        'id': 'c',
        'name': 'Customer',
        'phone': '9876500001',
        'safetyStatus': 'Blocked',
      },
    };
  }
}

void main() {
  testWidgets(
    'a restored staff session must change its temporary password before shop navigation opens',
    (t) async {
      final api = SetupStaff();
      t.view.physicalSize = const Size(430, 1800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(RetailApp(initialGateway: api));
      await t.pumpAndSettle();
      expect(find.byType(PasswordPage), findsOneWidget);
      expect(find.byType(ShopShell), findsNothing);
      Finder field(String label) => find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == label,
      );
      await t.enterText(field('Current password'), 'Temporary-Password-123');
      await t.enterText(field('New password'), 'Private-Password-456');
      await t.enterText(field('Repeat new password'), 'Private-Password-456');
      await t.tap(find.widgetWithText(FilledButton, 'Change password'));
      await t.pumpAndSettle();
      expect(find.byType(ShopShell), findsOneWidget);
      expect(api.requiredChange, false);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'direct call rechecks contact status with a fresh query and stops a newly blocked contact',
    (t) async {
      final api = ContactCheck(), w = Workspace(api);
      w.branchId = 'main';
      addTearDown(w.dispose);
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                onPressed: () => callLedgerCustomer(
                  c,
                  w,
                  const Record({'id': 'c', 'safetyStatus': 'Clear'}),
                ),
                child: const Text('Call'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('Call'));
      await t.pumpAndSettle();
      expect(find.textContaining('Calling is disabled'), findsOneWidget);
      expect(api.querySent?['contactCheck'], isNotEmpty);
      expect(t.takeException(), isNull);
    },
  );
}
