import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_plaza/retail/presentation/theme_system.dart';

void main() {
  test('rebuilds reuse a distinct theme for each brightness', () {
    expect(ShopTheme.light(), same(ShopTheme.light()));
    expect(ShopTheme.dark(), same(ShopTheme.dark()));
    expect(ShopTheme.dark().brightness, Brightness.dark);
    expect(ShopTheme.light().brightness, Brightness.light);
  });

  testWidgets('navigation respects changes to reduced motion', (tester) async {
    for (final reduced in [false, true]) {
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: Builder(
            builder: (context) {
              expect(Ui.duration(context), reduced ? Duration.zero : Ui.motion);
              return const SizedBox();
            },
          ),
        ),
      );
    }
  });
}
