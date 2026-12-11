import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';

import '../domain/gateway.dart';
import '../domain/records.dart';
import 'api_gateway.dart';

/// Firebase Auth + server-authoritative Firestore transactions. Hosting and
/// Functions are vendor configuration, never a shopkeeper login field.
class CloudGateway extends ApiGateway {
  final FirebaseAuth auth;
  CloudGateway({required super.vault, FirebaseAuth? auth, super.client})
    : auth = auth ?? FirebaseAuth.instance,
      super(
        endpoint: Uri.parse(
          const String.fromEnvironment(
            'INVORA_CLOUD_ORIGIN',
            defaultValue: 'https://asia-south1-smartplaza-12656.cloudfunctions.net/retail',
          ),
        ),
      ) {
    externalToken = (force) async => this.auth.currentUser?.getIdToken(force);
  }
  @override
  Future<void> login(String login, String password) async {
    var email = login.trim();
    if (!email.contains('@')) {
      final response = await client
          .post(
            uri('/auth/staff-phone-login', const {}),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'phone': email,
              'password': password,
              'apiKey': auth.app.options.apiKey,
            }),
          )
          .timeout(timeout);
      final result = jsonOf(jsonDecode(response.body));
      if (response.statusCode != 200) {
        throw RetailFailure(
          result['detail']?.toString() ??
              result['title']?.toString() ??
              'Email / phone or password is incorrect.',
          status: response.statusCode,
        );
      }
      email = result['email'] as String;
    }
    await auth.signInWithEmailAndPassword(email: email, password: password);
    await loadProfile();
  }

  Future<void> loadProfile() async {
    final current = auth.currentUser;
    if (current == null) throw const RetailFailure('Please sign in.');
    await current.reload();
    if (auth.currentUser?.emailVerified != true) {
      throw const RetailFailure(
        'Verify your email using the link in your inbox. You can resend the link below.',
        status: 403,
      );
    }
    await auth.currentUser!.getIdToken(true);
    try {
      invalidateReads();
      acceptExternalUser(RetailUser.from(jsonOf(await get('/me'))));
    } on RetailFailure catch (e) {
      if (e.status != 428) rethrow;
      final saved = await vault.read('invora-shop-registration');
      final draft = saved == null
          ? <String, dynamic>{}
          : jsonOf(jsonDecode(saved));
      // A draft belongs to its Firebase identity, never whichever email happens
      // to be entered next on a shared device. This also resumes after a reload.
      if (draft['uid'] != auth.currentUser?.uid) rethrow;
      await preview('/shops/register', draft);
      acceptExternalUser(RetailUser.from(jsonOf(await get('/me'))));
      await vault.remove('invora-shop-registration');
    }
  }

  @override
  Future<bool> restore() async {
    if (auth.currentUser == null) return false;
    try {
      await loadProfile();
      return true;
    } on RetailFailure catch (e) {
      if ([401, 403, 428].contains(e.status)) return false;
      rethrow;
    }
  }

  Future<void> registerShop(Json body) async {
    await preview('/shops/register', body);
    await loadProfile();
  }

  @override
  Future<void> logout() {
    invalidateReads();
    return auth.signOut();
  }

  @override
  Future<Object?> send(
    String path,
    Json body, {
    String method = 'POST',
    required String key,
  }) async {
    if (path == '/auth/change-password') {
      final u = auth.currentUser;
      if (u == null || u.email == null) {
        throw const RetailFailure('Please sign in again.');
      }
      if (user?.owner == false) {
        await preview('/auth/staff-change-password', {
          'currentPassword': body['currentPassword'],
          'newPassword': body['newPassword'],
          'apiKey': auth.app.options.apiKey,
        });
        await auth.signInWithEmailAndPassword(
          email: u.email!,
          password: body['newPassword'] as String,
        );
        await loadProfile();
        return null;
      }
      await u.reauthenticateWithCredential(
        EmailAuthProvider.credential(
          email: u.email!,
          password: body['currentPassword'] as String,
        ),
      );
      final password = body['newPassword'] as String;
      if (password.length < 12) {
        throw const FormatException('Use at least 12 characters.');
      }
      await u.updatePassword(password);
      return null;
    }
    // Staff passwords never enter the protected pending business-command queue.
    if (RegExp(r'^/users/[^/]+/password$').hasMatch(path)) {
      return preview(path, {...body, 'requestKey': key});
    }
    if (path == '/users/' || path == '/users') {
      return preview('/staff/create', {...body, 'requestKey': key});
    }
    return super.send(path, body, method: method, key: key);
  }
}

String cloudAuthMessage(Object error) {
  if (error is FirebaseAuthException) {
    return switch (error.code) {
      'network-request-failed' =>
        'No connection. Check your internet and try again.',
      'too-many-requests' =>
        'Too many attempts. Please wait before trying again.',
      'email-already-in-use' =>
        'This email already has an account. Sign in or reset the password.',
      'weak-password' => 'Use a password of at least 12 characters.',
      'invalid-email' => 'Enter a valid email address.',
      'user-disabled' => 'This account is disabled. Contact Invora support.',
      'operation-not-allowed' =>
        'Account sign-in is unavailable. Contact Invora support.',
      'requires-recent-login' => 'Sign in again before changing your password.',
      _ => 'Check your email and password, then try again.',
    };
  }
  if (error is RetailFailure) return error.message;
  if (error is FormatException) return error.message;
  return 'Invora could not connect. Your saved records have not been deleted.';
}
