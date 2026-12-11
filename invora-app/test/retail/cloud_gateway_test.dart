import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_plaza/retail/data/cloud_gateway.dart';
import 'package:smart_plaza/retail/data/demo_gateway.dart';
import 'package:smart_plaza/retail/domain/gateway.dart';
import 'package:smart_plaza/retail/retail_app.dart';

import 'api_gateway_test.dart' show MemoryVault;

class TestUser extends Fake implements User {
  bool verified = true;
  bool verifyOnReload = false;
  int refreshed = 0;
  @override
  bool get emailVerified => verified;
  @override
  String get uid => 'firebase-owner';
  @override
  String get email => 'owner@example.test';
  @override
  Future<void> reload() async {
    if (verifyOnReload) verified = true;
  }

  @override
  Future<String?> getIdToken([bool forceRefresh = false]) async {
    if (forceRefresh) refreshed++;
    return 'firebase-token';
  }
}

class TestCredential extends Fake implements UserCredential {
  final User value;
  TestCredential(this.value);
  @override
  User get user => value;
}

class TestAuth extends Fake implements FirebaseAuth {
  TestUser? value = TestUser();
  bool signedOut = false;
  @override
  User? get currentUser => value;
  @override
  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async => TestCredential(value!);
  @override
  Future<void> signOut() async {
    signedOut = true;
    value = null;
  }
}

const profile = {
  'id': 'firebase-owner',
  'login': 'owner@example.test',
  'displayName': 'Owner',
  'isOwner': true,
  'permissions': [],
  'branchIds': ['main'],
};
void main() {
  test('verification completed in another browser refreshes and finishes a saved registration once', () async {
    final auth = TestAuth(), vault = MemoryVault();
    auth.value!
      ..verified = false
      ..verifyOnReload = true;
    vault.values['invora-shop-registration'] = jsonEncode({
      'uid': 'firebase-owner',
      'name': 'Owner',
      'shopName': 'My shop',
      'stateCode': '23',
    });
    var registered = false, posts = 0;
    final gateway = CloudGateway(
      auth: auth,
      vault: vault,
      client: MockClient((r) async {
        if (r.method == 'POST') {
          registered = true;
          posts++;
          return http.Response('{}', 200);
        }
        return http.Response(
          jsonEncode(
            registered
                ? profile
                : {'detail': 'Complete shop registration first.'},
          ),
          registered ? 200 : 428,
        );
      }),
    );
    expect(await gateway.restore(), true);
    expect(posts, 1);
    expect(vault.values['invora-shop-registration'], null);
    expect(await gateway.restore(), true);
    expect(posts, 1);
    expect(auth.value!.refreshed, 2);
    gateway.dispose();
  });
  test('a different device account cannot consume another owner registration draft', () async {
    final vault = MemoryVault();
    vault.values['invora-shop-registration'] = jsonEncode({
      'uid': 'another-owner',
      'shopName': 'Private shop',
    });
    var posts = 0;
    final gateway = CloudGateway(
      auth: TestAuth(),
      vault: vault,
      client: MockClient((r) async {
        if (r.method == 'POST') posts++;
        return http.Response(
          '{"detail":"Complete shop registration first."}',
          428,
        );
      }),
    );
    expect(await gateway.restore(), false);
    expect(posts, 0);
    expect(vault.values['invora-shop-registration'], isNotNull);
    gateway.dispose();
  });
  test('Firebase login uses fixed embedded service and SDK bearer token without web address', () async {
    final auth = TestAuth(), vault = MemoryVault();
    late http.Request sent;
    final gateway = CloudGateway(
      auth: auth,
      vault: vault,
      client: MockClient((r) async {
        sent = r;
        return http.Response(jsonEncode(profile), 200);
      }),
    );
    await gateway.login('owner@example.test', 'secret-not-saved');
    expect(sent.url.host, 'asia-south1-smartplaza-12656.cloudfunctions.net');
    expect(sent.url.path, '/retail/api/v1/me');
    expect(sent.headers['Authorization'], 'Bearer firebase-token');
    expect(gateway.user!.owner, true);
    expect(
      vault.values.values.any((v) => v.contains('secret-not-saved')),
      false,
    );
    await gateway.logout();
    expect(auth.signedOut, true);
    gateway.dispose();
  });
  test('unverified Firebase account cannot load shop records', () async {
    final auth = TestAuth();
    auth.value!.verified = false;
    var calls = 0;
    final gateway = CloudGateway(
      auth: auth,
      vault: MemoryVault(),
      client: MockClient((r) async {
        calls++;
        return http.Response('{}', 200);
      }),
    );
    await expectLater(
      gateway.login('owner@example.test', 'password'),
      throwsA(isA<RetailFailure>()),
    );
    expect(calls, 0);
    gateway.dispose();
  });
  test(
    'staff password is never retained in pending financial storage',
    () async {
      final vault = MemoryVault(), requests = <http.Request>[];
      final gateway = CloudGateway(
        auth: TestAuth(),
        vault: vault,
        client: MockClient((r) async {
          requests.add(r);
          return http.Response(
            jsonEncode(r.url.path.endsWith('/me') ? profile : {'id': 'staff'}),
            200,
          );
        }),
      );
      await gateway.restore();
      await gateway.send('/users/', {
        'login': 'staff@example.test',
        'password': 'private-staff-password',
        'displayName': 'Staff',
        'permissions': [],
        'branchIds': ['main'],
      }, key: 'staff-request-123');
      expect(requests.last.url.path, '/retail/api/v1/staff/create');
      expect(
        vault.values.values.any((v) => v.contains('private-staff-password')),
        false,
      );
      expect(await gateway.pending(), isEmpty);
      gateway.dispose();
    },
  );
  testWidgets(
    'login has account creation and recovery without server URL input',
    (t) async {
      await t.pumpWidget(RetailApp(vault: MemoryVault()));
      await t.pumpAndSettle();
      expect(find.text('Shop HTTPS address'), findsNothing);
      expect(find.text('Email or staff mobile number'), findsOneWidget);
      expect(find.text('Invora'), findsOneWidget);
      await t.scrollUntilVisible(
        find.text('Create shop account'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Create shop account'), findsOneWidget);
      expect(find.text('Forgot password?'), findsOneWidget);
    },
  );
  testWidgets(
    'desktop uses sidebar while phone retains five bottom destinations',
    (t) async {
      t.view.physicalSize = const Size(1440, 1000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(RetailApp(initialGateway: DemoGateway()));
      await t.pumpAndSettle();
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
}
