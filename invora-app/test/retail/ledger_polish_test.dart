import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/domain/records.dart';
import 'package:smart_plaza/retail/features/ledger.dart';
import 'package:smart_plaza/retail/presentation/design.dart';
import 'package:smart_plaza/retail/presentation/money_views.dart';

class SearchSpy extends DemoGateway {
  final calls = <({String path, Json query})>[];
  @override
  Future<Object?> get(String path, {Json query = const {}}) {
    calls.add((path: path, query: Map.of(query)));
    return super.get(path, query: query);
  }
}

void main() {
  for (final width in [360.0, 430.0, 800.0]) {
    testWidgets(
      'overview metrics share width and height at $width with scaled text',
      (t) async {
        t.view.physicalSize = Size(width, 1100);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        await t.pumpWidget(
          MaterialApp(
            theme: Pro.theme,
            home: Scaffold(
              body: MediaQuery(
                data: MediaQueryData(
                  size: Size(width, 1100),
                  textScaler: TextScaler.linear(1.3),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Pair(
                    compact: true,
                    equalHeight: true,
                    first: MetricCard(
                      label: 'Received today',
                      value: '₹1,23,45,678.00',
                      caption: 'Net actual customer receipts',
                      icon: Icons.payments_outlined,
                      onTap: () {},
                    ),
                    second: MetricCard(
                      label: 'Devices in stock',
                      value: '12',
                      caption: '83 quantity items',
                      icon: Icons.smartphone,
                      onTap: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        final cards = find.byType(MetricCard);
        expect(cards, findsNWidgets(2));
        expect(t.getSize(cards.first), t.getSize(cards.last));
        expect(t.getTopLeft(cards.first).dy, t.getTopLeft(cards.last).dy);
        expect(t.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'ledger search is debounced, restored in input, and reset clears actual query',
    (t) async {
      final api = SearchSpy(), w = Workspace(api);
      await w.load();
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: Screen(
            title: 'LenDen',
            body: LiveLedgerPage(w: w, initialSearch: 'Vahid'),
          ),
        ),
      );
      await t.pumpAndSettle();
      final input = find.byType(TextField).first;
      expect(t.widget<TextField>(input).controller!.text, 'Vahid');
      await t.enterText(input, 'Phone down payment');
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      expect(
        api.calls
            .lastWhere((c) => c.path == '/lenden/accounts')
            .query['search'],
        'Phone down payment',
      );
      expect(
        api.calls.lastWhere((c) => c.path == '/lenden/summary').query['search'],
        'Phone down payment',
      );
      await t.tap(find.text('Filters & tools'));
      await t.pumpAndSettle();
      await t.tap(find.text('Reset all filters'));
      await t.pumpAndSettle();
      expect(t.widget<TextField>(input).controller!.text, '');
      expect(
        api.calls
            .lastWhere((c) => c.path == '/lenden/accounts')
            .query['search'],
        '',
      );
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      w.dispose();
    },
  );
}
