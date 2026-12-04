import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class ShopAuthService {
  final FirebaseAuth auth;
  final FirebaseFirestore store;
  ShopAuthService(this.auth, this.store);
  Future<void> signIn(String email, String password) async {
    final result = await auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    if (result.user?.emailVerified != true) {
      await auth.signOut();
      throw StateError(
        'Verify your email using the link in your inbox, then sign in.',
      );
    }
    // The role is loaded from the approved profile, never selected at login.
  }

  Future<void> resetPassword(String email) =>
      auth.sendPasswordResetEmail(email: email.trim());
  Future<void> createOwner({
    required String name,
    required String shopName,
    required String phone,
    required String email,
    required String password,
  }) async {
    final result = await auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    await store.collection('users').doc(result.user!.uid).set({
      'username': name.trim(),
      'businessName': shopName.trim(),
      'phone': phone.trim(),
      'email': email.trim(),
      'role': 'owner',
      'createdAt': FieldValue.serverTimestamp(),
    });
    await result.user!.sendEmailVerification();
    await auth.signOut();
  }
}

String authMessage(Object error) {
  if (error is StateError) return error.message;
  if (error is FirebaseAuthException) {
    return switch (error.code) {
      'network-request-failed' =>
        'No connection. Check your internet and try again.',
      'too-many-requests' =>
        'Too many attempts. Please wait a moment and try again.',
      'email-already-in-use' =>
        'This email already has an account. Please sign in.',
      'weak-password' => 'Use a stronger password with at least 12 characters.',
      'invalid-email' => 'Enter a valid email address.',
      _ => 'Could not sign in. Check your email and password and try again.',
    };
  }
  return 'Could not connect to your shop. Please try again.';
}
