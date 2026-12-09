import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_service.dart';
import 'auth_screens.dart';
import 'biometric_gate.dart';

class AuthWorkspace {
  const AuthWorkspace({
    required this.isLocal,
    required this.user,
    required this.signOut,
  });

  final bool isLocal;
  final User? user;
  final Future<void> Function() signOut;

  Future<String?> getIdToken({bool forceRefresh = false}) async {
    final account = user;
    if (isLocal || account == null) return null;
    return account.getIdToken(forceRefresh);
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({
    super.key,
    required this.firebaseReady,
    required this.builder,
  });

  final bool firebaseReady;
  final Widget Function(AuthWorkspace workspace) builder;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  static const _seenKey = 'syncspace.auth.onboarding.v1';
  static const _localKey = 'syncspace.auth.deviceOnly.v1';

  final _prefs = SharedPreferencesAsync();
  WorkspaceAuth? _auth;
  StreamSubscription<User?>? _subscription;
  User? _user;
  bool _awaitingVerificationRefresh = false;
  bool _freshSignIn = false;
  bool _loading = true;
  bool _onboarded = false;
  bool _local = false;
  String? _startupError;

  @override
  void initState() {
    super.initState();
    _connectFirebase();
    unawaited(_restore());
  }

  void _connectFirebase() {
    if (!widget.firebaseReady) return;
    final auth = WorkspaceAuth(FirebaseAuth.instance);
    _auth = auth;
    _user = auth.firebase.currentUser;
    _freshSignIn = _user == null;
    _awaitingVerificationRefresh = _user != null && !_user!.emailVerified;
    _subscription = auth.changes.listen(
      (user) {
        if (!mounted) return;
        setState(() {
          if (user == null) _freshSignIn = true;
          if (user == null || user.uid != _user?.uid) {
            _awaitingVerificationRefresh = user != null && !user.emailVerified;
          } else if (!user.emailVerified) {
            _awaitingVerificationRefresh = true;
          }
          _user = user;
        });
      },
      onError: (Object _) {
        if (!mounted) return;
        setState(
          () => _startupError = 'Could not refresh the account session.',
        );
      },
    );
  }

  Future<void> _restore() async {
    final delay = Future<void>.delayed(const Duration(milliseconds: 480));
    var seen = false;
    var local = false;
    try {
      final settings = await Future.wait<bool?>([
        _prefs.getBool(_seenKey),
        _prefs.getBool(_localKey),
      ]);
      seen = settings[0] ?? false;
      local = settings[1] ?? false;
    } catch (_) {
      if (mounted) _startupError = 'Device preferences could not be opened.';
    }
    await delay;
    if (!mounted) return;
    setState(() {
      _onboarded = seen;
      _local = local;
      _loading = false;
    });
  }

  Future<void> _saveChoice(String key, bool value) async {
    try {
      await _prefs.setBool(key, value);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _startupError =
            'This browser or device could not save your preference.',
      );
    }
  }

  void _finishOnboarding() {
    setState(() => _onboarded = true);
    unawaited(_saveChoice(_seenKey, true));
  }

  void _openDeviceWorkspace() {
    // No Firebase account or credentials are synthesized for this mode.
    setState(() => _local = true);
    unawaited(_saveChoice(_localKey, true));
  }

  Future<void> _leaveLocal() async {
    if (mounted) setState(() => _local = false);
    await _saveChoice(_localKey, false);
  }

  Future<void> _refreshAccount() async {
    if (!mounted) return;
    setState(() {
      _user = _auth?.firebase.currentUser;
      _awaitingVerificationRefresh = _user != null && !_user!.emailVerified;
    });
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const SyncSplash();
    if (_local) {
      return widget.builder(
        AuthWorkspace(isLocal: true, user: null, signOut: _leaveLocal),
      );
    }
    final account = _user;
    final auth = _auth;
    if (account != null && auth != null) {
      if (account.emailVerified && !_awaitingVerificationRefresh) {
        return BiometricGate(
          key: ValueKey(account.uid),
          accountId: account.uid,
          freshSignIn: _freshSignIn,
          signOut: auth.signOut,
          child: widget.builder(
            AuthWorkspace(isLocal: false, user: account, signOut: auth.signOut),
          ),
        );
      }
      return VerifyEmailScreen(
        auth: auth,
        email: account.email ?? 'your email address',
        verified: _refreshAccount,
      );
    }
    if (!_onboarded) return SyncOnboarding(onFinish: _finishOnboarding);
    return SignInScreen(
      auth: auth,
      openDeviceWorkspace: _openDeviceWorkspace,
      startupError: _startupError,
    );
  }
}
