import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_plaza/retail/application/workspace.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/domain/records.dart';
import 'package:smart_plaza/retail/features/licensing.dart';
import 'package:smart_plaza/retail/presentation/design.dart';

class LicenseSpy extends DemoGateway {
  final Json license;
  int posts = 0;
  LicenseSpy(this.license);
  @override
  bool get isDemo => false;
  @override
  Future<Object?> get(String p, {Json query = const {}}) async =>
      p == '/licensing/status' ? license : super.get(p, query: query);
  @override
  Future<Object?> send(
    String p,
    Json b, {
    String method = 'POST',
    required String key,
  }) {
    posts++;
    return super.send(p, b, method: method, key: key);
  }
}

void main() {
  for (final width in [320.0, 800.0]) {
    testWidgets(
      'annual license setup is honest, non-chargeable and responsive at $width',
      (t) async {
        t.view.physicalSize = Size(width, 1250);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        final api = LicenseSpy({
              'status': 'Setup',
              'paymentsReady': false,
              'writeAllowed': true,
              'enforced': false,
              'history': <Json>[],
            }),
            w = Workspace(api);
        await w.load();
        await t.pumpWidget(
          MaterialApp(
            theme: Pro.theme,
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 1250),
                textScaler: TextScaler.linear(1.3),
              ),
              child: ShopLicensePage(w: w),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(find.text('₹499'), findsOneWidget);
        expect(find.textContaining('No automatic renewal'), findsOneWidget);
        final pay = find.widgetWithText(FilledButton, 'Razorpay · Pay ₹499');
        expect(t.widget<FilledButton>(pay).onPressed, isNull);
        expect(api.posts, 0);
        expect(w.license.text('status'), 'Setup');
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
        w.dispose();
      },
    );
  }
  testWidgets(
    'QR shows the confirmed recipient and only submits a pending reference for verification',
    (t) async {
      t.view.physicalSize = const Size(360, 1500);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final api = ManualLicenseSpy(), w = Workspace(api);
      await w.load();
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: ManualLicensePaymentPage(w: w),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Vahid Kha Mansuri'), findsOneWidget);
      expect(find.text('8109300454@ybl'), findsOneWidget);
      final field = find.byType(TextField);
      await t.enterText(field, '123');
      await t.tap(find.text('Submit payment for verification'));
      await t.pumpAndSettle();
      expect(api.posted, isEmpty);
      await t.enterText(field, '123456789012');
      await t.tap(find.text('Submit payment for verification'));
      await t.pumpAndSettle();
      expect(api.posted.single['path'], '/licensing/manual-claims');
      expect((api.posted.single['body'] as Json)['reference'], '123456789012');
      expect(
        find.textContaining('Payment reference submitted.'),
        findsOneWidget,
      );
      expect(find.text('Vahid Kha Mansuri'), findsNothing);
      expect(w.license.flag('writeAllowed'), false);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      w.dispose();
    },
  );
  testWidgets('QR is available while Razorpay setup remains disabled', (
    t,
  ) async {
    t.view.physicalSize = const Size(360, 1500);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final api = ManualLicenseSpy(), w = Workspace(api);
    await w.load();
    await t.pumpWidget(
      MaterialApp(
        theme: Pro.theme,
        home: ShopLicensePage(w: w),
      ),
    );
    await t.pumpAndSettle();
    expect(
      t
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'UPI QR · ₹499'),
          )
          .onPressed,
      isNotNull,
    );
    expect(
      t
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Razorpay · Pay ₹499'),
          )
          .onPressed,
      isNull,
    );
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    w.dispose();
  });
  testWidgets('complimentary shops show Free and no checkout controls', (
    t,
  ) async {
    final api = LicenseSpy({
          'status': 'Complimentary',
          'complimentary': true,
          'writeAllowed': true,
          'enforced': true,
          'paymentsReady': false,
          'manualPaymentsReady': false,
          'history': <Json>[],
        }),
        w = Workspace(api);
    await w.load();
    await t.pumpWidget(
      MaterialApp(
        theme: Pro.theme,
        home: ShopLicensePage(w: w),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Free'), findsOneWidget);
    expect(find.text('Complimentary access enabled'), findsOneWidget);
    expect(find.text('UPI QR · ₹499'), findsNothing);
    expect(find.text('Razorpay · Pay ₹499'), findsNothing);
    expect(api.posts, 0);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    w.dispose();
  });
  testWidgets(
    'extended trial shows its own deadline and preserves the paid period',
    (t) async {
      final api = LicenseSpy({
            'status': 'Trial',
            'writeAllowed': true,
            'enforced': true,
            'trialUntilUtc': '2027-01-03T12:00:00Z',
            'expiresAtUtc': '2020-01-01T00:00:00Z',
            'paymentsReady': false,
            'history': <Json>[],
          }),
          w = Workspace(api);
      await w.load();
      await t.pumpWidget(
        MaterialApp(
          theme: Pro.theme,
          home: ShopLicensePage(w: w),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Extended trial access'), findsOneWidget);
      expect(find.text('Trial access until'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      w.dispose();
    },
  );
  testWidgets('expired license banner preserves access and links to renewal', (
    t,
  ) async {
    final w = Workspace(DemoGateway());
    await w.load();
    w.setLicense(
      const Record({
        'status': 'Expired',
        'enforced': true,
        'writeAllowed': false,
      }),
    );
    await t.pumpWidget(
      MaterialApp(
        theme: Pro.theme,
        home: Scaffold(body: LicenseBanner(w: w)),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('view and export'), findsOneWidget);
    expect(find.text('License'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    w.dispose();
  });
}

// QR submission records a review request, never an activation or customer-money entry.
class ManualLicenseSpy extends LicenseSpy {
  final posted = <Json>[];
  ManualLicenseSpy()
    : super({
        'status': 'PaymentRequired',
        'paymentsReady': false,
        'manualPaymentsReady': true,
        'writeAllowed': false,
        'enforced': true,
        'manualRequests': <Json>[],
        'history': <Json>[],
      });
  @override
  Future<Object?> get(String p, {Json query = const {}}) async {
    if (p == '/licensing/manual-qr') {
      return {
        'payeeName': 'Vahid Kha Mansuri',
        'upiId': '8109300454@ybl',
        'qrBase64': '',
        'upiUri': 'upi://pay?pa=8109300454%40ybl&pn=Vahid%20Kha%20Mansuri&am=499.00&cu=INR',
      };
    }
    return super.get(p, query: query);
  }

  @override
  Future<Object?> send(
    String p,
    Json b, {
    String method = 'POST',
    required String key,
  }) async {
    posted.add({'path': p, 'body': b, 'key': key});
    return {'status': 'Pending', 'id': 'test-request'};
  }
}
