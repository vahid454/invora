import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_plaza/retail/data/api_gateway.dart';
import 'package:smart_plaza/retail/data/token_vault.dart';
import 'package:smart_plaza/retail/domain/gateway.dart';

class MemoryVault implements TokenVault {
  final Map<String, String> values = {};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    values.remove(key);
  }
}

http.Response session([String suffix = '1']) => http.Response(
  jsonEncode({
    'accessToken': 'access$suffix',
    'refreshToken': 'refresh$suffix',
    'user': {
      'id': 'owner',
      'login': 'owner',
      'displayName': 'Owner',
      'isOwner': true,
      'permissions': [],
      'branchIds': ['main'],
    },
  }),
  200,
);
void main() {
  test('rejects insecure and credential-bearing connection addresses', () {
    for (final address in [
      'http://shop.example',
      'https://localhost',
      'https://user:secret@shop.example',
      'https://shop.example?token=secret',
    ]) {
      expect(
        () => ApiGateway(endpoint: Uri.parse(address), vault: MemoryVault()),
        throwsFormatException,
      );
    }
  });
  test('money uses decimal strings and a successful command is removed from protected pending storage', () async {
    final vault = MemoryVault();
    final requests = <http.Request>[];
    final api = ApiGateway(
      endpoint: Uri.parse('https://shop.example'),
      vault: vault,
      client: MockClient((r) async {
        requests.add(r);
        return r.url.path.endsWith('/login')
            ? session()
            : http.Response('"payment-id"', 200);
      }),
    );
    await api.login(' owner ', 'password-not-persisted');
    expect(api.user!.name, 'Owner');
    expect(
      vault.values.values.any((v) => v.contains('password-not-persisted')),
      false,
    );
    await api.send('/payments', {'amount': '84999.00'}, key: 'payment-one');
    expect(requests.last.headers['Idempotency-Key'], 'payment-one');
    expect(requests.last.headers['Authorization'], 'Bearer access1');
    expect(jsonDecode(requests.last.body)['amount'], '84999.00');
    expect(await api.pending(), isEmpty);
    api.dispose();
  });
  test('unknown network result keeps exact request and rejects changed values with the same key', () async {
    final vault = MemoryVault();
    var fail = true;
    final bodies = <String>[], keys = <String?>[];
    final api = ApiGateway(
      endpoint: Uri.parse('https://shop.example'),
      vault: vault,
      client: MockClient((r) async {
        if (r.url.path.endsWith('/login')) return session();
        bodies.add(r.body);
        keys.add(r.headers['Idempotency-Key']);
        if (fail) throw http.ClientException('offline');
        return http.Response('"saved"', 200);
      }),
    );
    await api.login('owner', 'pw');
    await expectLater(
      api.send('/payments', {'amount': '100.00'}, key: 'stable'),
      throwsA(
        isA<RetailFailure>().having((e) => e.uncertain, 'uncertain', true),
      ),
    );
    expect((await api.pending()).single['id'], 'stable');
    await expectLater(
      api.send('/payments', {'amount': '101.00'}, key: 'stable'),
      throwsA(isA<RetailFailure>()),
    );
    fail = false;
    await api.retryPending('stable');
    expect(bodies[0], bodies[1]);
    expect(keys, ['stable', 'stable']);
    expect(await api.pending(), isEmpty);
    api.dispose();
  });
  test(
    'validation failure clears pending command and exposes field errors',
    () async {
      final api = ApiGateway(
        endpoint: Uri.parse('https://shop.example'),
        vault: MemoryVault(),
        client: MockClient(
          (r) async => r.url.path.endsWith('/login')
              ? session()
              : http.Response(
                  jsonEncode({
                    'title': 'Validation failed',
                    'errors': {
                      'amount': ['Enter a positive value.'],
                    },
                  }),
                  400,
                ),
        ),
      );
      await api.login('owner', 'pw');
      await expectLater(
        api.send('/payments', {'amount': '0.00'}, key: 'invalid'),
        throwsA(
          isA<RetailFailure>().having(
            (e) => e.fields['amount'],
            'field',
            'Enter a positive value.',
          ),
        ),
      );
      expect(await api.pending(), isEmpty);
      api.dispose();
    },
  );
  test('simultaneous expired reads rotate the refresh token once', () async {
    var refreshes = 0;
    final gate = Completer<void>();
    var initialReads = 0;
    final api = ApiGateway(
      endpoint: Uri.parse('https://shop.example'),
      vault: MemoryVault(),
      client: MockClient((r) async {
        if (r.url.path.endsWith('/login')) return session();
        if (r.url.path.endsWith('/refresh')) {
          refreshes++;
          return session('2');
        }
        if (r.headers['Authorization'] == 'Bearer access1') {
          initialReads++;
          if (initialReads == 2) gate.complete();
          await gate.future;
          return http.Response('', 401);
        }
        return http.Response('{}', 200);
      }),
    );
    await api.login('owner', 'pw');
    await Future.wait([api.get('/products'), api.get('/customers')]);
    expect(refreshes, 1);
    api.dispose();
  });
  test('revoked session is cleared and notifies the app', () async {
    var expired = false;
    final vault = MemoryVault();
    final api = ApiGateway(
      endpoint: Uri.parse('https://shop.example'),
      vault: vault,
      client: MockClient(
        (r) async =>
            r.url.path.endsWith('/login') ? session() : http.Response('', 401),
      ),
    )..onSessionExpired = () => expired = true;
    await api.login('owner', 'pw');
    await expectLater(api.get('/products'), throwsA(isA<RetailFailure>()));
    expect(expired, true);
    expect(api.user, isNull);
    expect(vault.values.values.contains('refresh1'), false);
    api.dispose();
  });
  test(
    'pending records and refresh tokens are isolated by shop address',
    () async {
      final vault = MemoryVault();
      final a = ApiGateway(
        endpoint: Uri.parse('https://a.example'),
        vault: vault,
        client: MockClient((r) async {
          if (r.url.path.endsWith('/login')) return session();
          throw http.ClientException('offline');
        }),
      );
      await a.login('owner', 'pw');
      try {
        await a.send('/payments', {'amount': '10.00'}, key: 'one');
      } catch (_) {}
      final b = ApiGateway(
        endpoint: Uri.parse('https://b.example'),
        vault: vault,
        client: MockClient((r) async => session()),
      );
      expect(await b.restore(), false);
      await b.login('owner', 'pw');
      expect(await b.pending(), isEmpty);
      expect((await a.pending()).length, 1);
      a.dispose();
      b.dispose();
    },
  );
  test(
    'password changes are never retained as pending business commands',
    () async {
      final vault = MemoryVault();
      final api = ApiGateway(
        endpoint: Uri.parse('https://shop.example'),
        vault: vault,
        client: MockClient(
          (r) async => r.url.path.endsWith('/login')
              ? session()
              : http.Response('', 204),
        ),
      );
      await api.login('owner', 'pw');
      await api.send('/auth/change-password', {
        'currentPassword': 'old-secret',
        'newPassword': 'new-secret',
      }, key: 'password');
      expect(vault.values.values.any((v) => v.contains('secret')), false);
      api.dispose();
    },
  );
}
