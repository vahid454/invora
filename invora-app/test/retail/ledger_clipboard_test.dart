import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/features/ledger.dart';
import 'package:smart_plaza/retail/presentation/design.dart';

import 'ledger_polish_test.dart' show SearchSpy;

final searchField = find.byWidgetPredicate(
  (w) =>
      w is TextField &&
      w.decoration?.labelText == 'Search name, phone, notes or entry ID',
);
Future<({SearchSpy api, Workspace w})> openLedger(
  WidgetTester t, {
  String search = 'Vahid',
}) async {
  final api = SearchSpy(), w = Workspace(api);
  await w.load();
  await t.pumpWidget(
    MaterialApp(
      theme: Pro.theme,
      home: Screen(
        title: 'LenDen',
        body: LiveLedgerPage(w: w, initialSearch: search),
      ),
    ),
  );
  await t.pumpAndSettle();
  addTearDown(w.dispose);
  return (api: api, w: w);
}

void clipboard(Future<Object?> Function(MethodCall) handler) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, handler);
  addTearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null),
  );
}

void main() {
  testWidgets(
    'Paste replaces the search, normalizes whitespace and cancels an older debounce',
    (t) async {
      var reads = 0;
      clipboard((call) async {
        if (call.method == 'Clipboard.getData') {
          reads++;
          return {'text': '  +91 93029-97586\n '};
        }
        return null;
      });
      final f = await openLedger(t);
      expect(reads, 0);
      await t.enterText(searchField, 'old pending query');
      await t.tap(find.widgetWithText(TextButton, 'Paste'));
      await t.pumpAndSettle();
      expect(
        t.widget<TextField>(searchField).controller!.text,
        '+91 93029-97586',
      );
      for (final path in ['/lenden/accounts', '/lenden/summary']) {
        expect(
          f.api.calls.lastWhere((c) => c.path == path).query['search'],
          '+91 93029-97586',
        );
      }
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      expect(
        f.api.calls
            .lastWhere((c) => c.path == '/lenden/accounts')
            .query['search'],
        '+91 93029-97586',
      );
      expect(reads, 1);
      expect(t.widget<TextField>(searchField).enableInteractiveSelection, true);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'Copy uses the current input without changing the query or reading the clipboard',
    (t) async {
      String? copied;
      var reads = 0;
      clipboard((call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        if (call.method == 'Clipboard.getData') reads++;
        return null;
      });
      final f = await openLedger(t, search: 'Bahadur Singh');
      final before = f.api.calls.length;
      await t.tap(find.widgetWithText(TextButton, 'Copy'));
      await t.pumpAndSettle();
      expect(copied, 'Bahadur Singh');
      expect(reads, 0);
      expect(f.api.calls.length, before);
      await t.pumpWidget(const SizedBox());
    },
  );
  for (final reason in ['empty', 'denied', 'too long']) {
    testWidgets(
      'Paste preserves the existing search when clipboard is $reason',
      (t) async {
        clipboard((call) async {
          if (call.method != 'Clipboard.getData') return null;
          if (reason == 'denied') {
            throw PlatformException(code: 'NotAllowedError');
          }
          return {
            'text': reason == 'empty' ? ' \n ' : List.filled(201, 'x').join(),
          };
        });
        final f = await openLedger(t);
        final before = f.api.calls.length;
        await t.tap(find.widgetWithText(TextButton, 'Paste'));
        await t.pumpAndSettle();
        expect(t.widget<TextField>(searchField).controller!.text, 'Vahid');
        expect(f.api.calls.length, before);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets('A delayed clipboard result does not overwrite a newer edit', (
    t,
  ) async {
    final pending = Completer<Object?>();
    clipboard(
      (call) async =>
          call.method == 'Clipboard.getData' ? pending.future : null,
    );
    final f = await openLedger(t);
    await t.tap(find.widgetWithText(TextButton, 'Paste'));
    await t.pump();
    await t.enterText(searchField, 'Bahadur');
    pending.complete({'text': 'old phone'});
    await t.pump(const Duration(milliseconds: 350));
    await t.pumpAndSettle();
    expect(t.widget<TextField>(searchField).controller!.text, 'Bahadur');
    expect(
      f.api.calls
          .lastWhere((c) => c.path == '/lenden/accounts')
          .query['search'],
      'Bahadur',
    );
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
}
