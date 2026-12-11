import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_plaza/retail/presentation/design.dart';
import 'package:smart_plaza/retail/domain/records.dart';

void main() {
  test('screen date format is DD/MM/YYYY while stored and transmitted days stay ISO', () {
    expect(displayDate('2026-12-07'), '07/12/2026');
    expect(displayDate('2024-02-29'), '29/02/2024');
    expect(day(DateTime(2026, 12, 7)), '2026-12-07');
    expect(displayDateTime('2026-12-07T15:30:00Z'), '07/12/2026 15:30 UTC');
    expect(displayDateTime('Not confirmed'), 'Not confirmed');
  });
  testWidgets('date picker localization uses day before month', (tester) async {
    await tester.pumpWidget(MaterialApp(locale: const Locale('en','GB'), supportedLocales: const [Locale('en','GB')], localizationsDelegates: GlobalMaterialLocalizations.delegates, home: Builder(builder: (context) => Text(MaterialLocalizations.of(context).formatCompactDate(DateTime(2026,12,7))))));
    await tester.pumpAndSettle();
    expect(find.text('07/12/2026'),findsOneWidget);
  });

}
