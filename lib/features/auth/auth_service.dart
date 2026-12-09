import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

class WorkspaceAuth {
  WorkspaceAuth(this.firebase);

  final FirebaseAuth firebase;
  static Future<void>? _googleInit;
  static const googleEnabled = bool.fromEnvironment(
    'ENABLE_GOOGLE_SIGN_IN',
    defaultValue: false,
  );
  static const _googleServerId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
  );
  static bool get googleAvailable =>
      googleEnabled &&
      (kIsWeb ||
          defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);
  static const _googleIosId = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');

  Stream<User?> get changes => firebase.userChanges();

  Future<void> register(String name, String email, String password) async {
    final result = await firebase.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    final user = result.user;
    if (user == null) throw StateError('Account not returned');
    // Registration already exists at this point. A network failure in optional
    // profile setup or email delivery must not prompt repeat registration.
    try {
      await user.updateDisplayName(name);
    } on FirebaseAuthException catch (error) {
      if (error.code != 'network-request-failed') rethrow;
    }
    await user.sendEmailVerification();
  }

  Future<void> signIn(String email, String password) async {
    await firebase.signInWithEmailAndPassword(email: email, password: password);
  }

  Future<void> signInWithGoogle() async {
    if (!googleEnabled) throw UnsupportedError('Google is not configured.');
    if (kIsWeb) {
      await firebase.signInWithPopup(GoogleAuthProvider());
      return;
    }
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      throw UnsupportedError('Google sign-in is not enabled on this platform.');
    }
    final google = GoogleSignIn.instance;
    await (_googleInit ??= google.initialize(
      clientId:
          defaultTargetPlatform == TargetPlatform.iOS && _googleIosId.isNotEmpty
          ? _googleIosId
          : null,
      serverClientId: _googleServerId.isEmpty ? null : _googleServerId,
    ));
    if (!google.supportsAuthenticate()) {
      throw UnsupportedError('Google sign-in is not available in this build.');
    }
    final account = await google.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw StateError('No Google ID token. Check the OAuth client setup.');
    }
    await firebase.signInWithCredential(
      GoogleAuthProvider.credential(idToken: idToken),
    );
  }

  Future<void> sendReset(String email) async {
    try {
      await firebase.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (error) {
      if (error.code != 'user-not-found') rethrow;
    }
  }

  Future<void> resendVerification() async {
    final user = firebase.currentUser;
    if (user == null) throw StateError('Your session ended.');
    await user.sendEmailVerification();
  }

  Future<bool> refreshVerification() async {
    final user = firebase.currentUser;
    if (user == null) return false;
    await user.reload();
    final active = firebase.currentUser;
    if (active?.emailVerified != true) return false;
    // Refresh the ID token so the backend sees email_verified immediately.
    await active!.getIdToken(true);
    return true;
  }

  Future<void> signOut() async {
    await firebase.signOut();
    if (!kIsWeb && _googleInit != null) {
      // Firebase sign-out is authoritative; provider cleanup is best effort.
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
  }
}

String describeAuthError(Object error) {
  if (error is FirebaseAuthException) {
    return switch (error.code) {
      'invalid-email' => 'Enter a valid email address.',
      'invalid-credential' ||
      'user-not-found' ||
      'wrong-password' => 'Check your email and password, then try again.',
      'email-already-in-use' =>
        'An account already uses this email. Try signing in or resetting your password.',
      'user-disabled' => 'This account is disabled.',
      'weak-password' =>
        'Choose a stronger password with at least eight characters.',
      'too-many-requests' => 'Too many attempts. Wait a little and try again.',
      'network-request-failed' =>
        'Could not reach sign-in. Check your connection and try again.',
      'operation-not-allowed' =>
        'This sign-in method is not enabled for this Firebase project.',
      'popup-closed-by-user' ||
      'cancelled-popup-request' => 'Google sign-in was canceled.',
      'popup-blocked' => 'Allow the sign-in popup or use email and password.',
      'account-exists-with-different-credential' =>
        'Sign in with the original method for this email.',
      'requires-recent-login' => 'Sign in again before making this change.',
      _ => 'This request did not finish. Please try again.',
    };
  }
  if (error is GoogleSignInException) {
    return error.code == GoogleSignInExceptionCode.canceled
        ? 'Google sign-in was canceled.'
        : 'Google sign-in is unavailable. Check the provider setup or use email.';
  }
  return 'This request did not finish. Check your connection and try again.';
}
