import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/domain/records.dart';
import 'package:smart_plaza/retail/features/lenden_notes.dart';
import 'package:smart_plaza/retail/features/ledger.dart';
import 'package:smart_plaza/retail/presentation/design.dart';

class NotesGateway extends DemoGateway {
  bool owner = true;
  Json? submitted;
  String? submittedPath;
  @override
  RetailUser get user => RetailUser(
    id: 'test',
    login: 'test',
    name: 'Test',
    owner: owner,
    permissions: [
      'sales.create',
      'customers.view',
      'customers.manage',
      'customers.credit.view',
      'payments.create',
      'lenden.collect',
      'ledger.adjust',
    ],
    branches: ['main'],
  );
  @override
  Future<Object?> get(String path, {Json query = const {}}) async {
    if (path.endsWith('/followups')) {
      return {
        'items': [
          {
            'id': 'note',
            'kind': 'Note',
            'note': 'Existing conversation',
            'revision': 7,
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
    submitted = body;
    submittedPath = path;
    return {'id': 'saved'};
  }
}

Future<void> show(WidgetTester t, Widget child) async {
  t.view.physicalSize = const Size(390, 1800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(MaterialApp(theme: Pro.theme, home: child));
  await t.pumpAndSettle();
}

Finder field(String label) => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == label,
);
void main() {
  for (final owner in [true, false]) {
    testWidgets(
      'a ${owner ? 'owner' : 'staff'} promise needs a date but no note',
      (t) async {
        final api = NotesGateway()..owner = owner;
        final w = Workspace(api);
        await w.load();
        addTearDown(w.dispose);
        await show(
          t,
          FollowUpPage(
            w: w,
            person: const Record({'id': 'c1', 'name': 'Customer'}),
            quick: true,
            initialKind: 'Promise',
          ),
        );
        expect(find.text('Note (optional)'), findsOneWidget);
        await t.tap(find.text('Save promise'));
        await t.pumpAndSettle();
        expect(api.submitted, isNull);
        expect(
          find.text(
            'Choose a promised payment date, or use Note when no date is agreed.',
          ),
          findsOneWidget,
        );
        await t.tap(find.text('Promise date *'));
        await t.pumpAndSettle();
        await t.tap(find.text('OK'));
        await t.pumpAndSettle();
        await t.tap(find.text('Save promise'));
        await t.pumpAndSettle();
        expect(api.submittedPath, '/lenden/followups');
        expect(api.submitted?['kind'], 'Promise');
        expect(api.submitted?['note'], '');
        expect(
          api.submitted?['promiseDate'],
          matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')),
        );
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'owner edits prefilled existing text with a reason rather than appending another note',
    (t) async {
      final api = NotesGateway(), w = Workspace(api);
      await w.load();
      addTearDown(w.dispose);
      await show(
        t,
        LenDenNoteEditor(
          w: w,
          record: const Record({
            'id': 'entry',
            'note': 'Old wording',
            'revision': 7,
          }),
          ledgerEntry: true,
        ),
      );
      expect(
        t.widget<TextField>(field('Existing note *')).controller!.text,
        'Old wording',
      );
      await t.enterText(field('Existing note *'), 'Corrected wording');
      await t.tap(find.text('Update existing note'));
      await t.pumpAndSettle();
      expect(api.submitted, isNull);
      await t.enterText(
        field('Reason for updating *'),
        'Correct transcription',
      );
      await t.tap(find.text('Update existing note'));
      await t.pumpAndSettle();
      expect(api.submittedPath, '/lenden/entries/entry/note');
      expect(api.submitted?['note'], 'Corrected wording');
      expect(api.submitted?['reason'], 'Correct transcription');
      expect(api.submitted?['expectedRevision'], 7);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'staff can add follow-ups while existing note edits and legacy collection remain blocked',
    (t) async {
      final api = NotesGateway()..owner = false, w = Workspace(api);
      await w.load();
      addTearDown(w.dispose);
      await show(
        t,
        LenDenNotesPage(
          w: w,
          person: const Record({'id': 'c1', 'name': 'Customer'}),
        ),
      );
      expect(find.text('Existing conversation'), findsOneWidget);
      expect(find.text('Edit existing note'), findsNothing);
      expect(find.text('Add note / promise'), findsOneWidget);
      expect(w.canCollectCustomerDues, false);
      expect(w.canCreateLenDen, true);
    },
  );
  testWidgets(
    'staff can create a new entry with its own note but cannot return existing credit or set account promises',
    (t) async {
      final api = NotesGateway()..owner = false, w = Workspace(api);
      await w.load();
      addTearDown(w.dispose);
      await show(
        t,
        MoneyPage(
          w: w,
          person: const Record({'id': 'c1', 'name': 'Customer'}),
          receive: false,
        ),
      );
      expect(find.text('Return customer credit'), findsNothing);
      expect(find.text('Promise date (optional)'), findsNothing);
      await t.enterText(field('Amount *'), '200');
      await t.enterText(field('Reason / register note *'), 'New advance only');
      await t.tap(find.text('Confirm entry'));
      await t.pumpAndSettle();
      expect(api.submittedPath, '/lenden/entries');
      expect(api.submitted?['direction'], 'Out');
      expect(api.submitted?['note'], 'New advance only');
      expect(api.submitted?['amount'], '200.00');
      expect(t.takeException(), isNull);
    },
  );
}
