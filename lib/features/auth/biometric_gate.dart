import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/brand.dart';

/// App-access convenience, not a replacement for Firebase or disk encryption.
class BiometricGate extends StatefulWidget {
  const BiometricGate({
    super.key,
    required this.accountId,
    required this.freshSignIn,
    required this.signOut,
    required this.child,
  });

  final String accountId;
  final bool freshSignIn;
  final Future<void> Function() signOut;
  final Widget child;

  static BiometricAccess? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_BiometricScope>()?.access;

  @override
  State<BiometricGate> createState() => _BiometricGateState();
}

class BiometricAccess {
  const BiometricAccess({
    required this.enabled,
    required this.available,
    required this.update,
  });

  final bool enabled;
  final bool available;
  final Future<bool> Function(bool) update;
}

class _BiometricScope extends InheritedWidget {
  const _BiometricScope({required this.access, required super.child});

  final BiometricAccess access;

  @override
  bool updateShouldNotify(_BiometricScope oldWidget) =>
      access.available != oldWidget.access.available ||
      access.enabled != oldWidget.access.enabled;
}

class _BiometricGateState extends State<BiometricGate>
    with WidgetsBindingObserver {
  static const _native = MethodChannel('dev.syncspace/biometric');
  final _navigator = GlobalKey<NavigatorState>();
  final _preferences = SharedPreferencesAsync();
  bool _initializing = true;
  bool _enabled = false;
  bool _supported = false;
  bool _locked = true;
  bool _busy = false;
  bool _signingOut = false;
  bool _backgrounded = false;
  int _generation = 0;
  String? _notice;

  String get _preferenceKey => 'syncspace.biometric.v1.${widget.accountId}';
  bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_initialize());
  }

  Future<bool> _call(String method) async {
    if (!_android) return false;
    try {
      return await _native.invokeMethod<bool>(method) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> _initialize() async {
    final available = await _call('available');
    var enabled = false;
    try {
      enabled = await _preferences.getBool(_preferenceKey) ?? false;
    } catch (_) {
      // If the saved choice cannot be read, an existing session must
      // reauthenticate before opening private content.
      enabled = true;
    }
    if (!mounted) return;
    setState(() {
      _supported = available;
      _enabled = enabled;
      _locked = enabled && (!widget.freshSignIn || _backgrounded);
      _initializing = false;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _backgrounded = true;
      _generation++;
      if (_busy) unawaited(_call('cancel'));
      if (_enabled && !_locked) {
        FocusManager.instance.primaryFocus?.unfocus();
        setState(() {
          _locked = true;
          _notice = null;
        });
      }
    } else if (state == AppLifecycleState.resumed) {
      _backgrounded = false;
      unawaited(_refreshAvailability());
    }
  }

  Future<void> _refreshAvailability() async {
    final available = await _call('available');
    if (mounted && available != _supported) {
      setState(() => _supported = available);
    }
  }

  Future<bool> _verify({bool requireUnlocked = false}) async {
    if (_busy || _signingOut || _backgrounded || (requireUnlocked && _locked)) {
      return false;
    }
    final generation = _generation;
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      final available = await _call('available');
      if (!mounted || generation != _generation) return false;
      if (available != _supported) setState(() => _supported = available);
      final accepted = available && await _call('authenticate');
      return mounted && generation == _generation && !_backgrounded && accepted;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _update(bool enable) async {
    if (enable == _enabled) return true;
    if (!await _verify(requireUnlocked: true) || !mounted) return false;
    final generation = _generation;
    setState(() => _busy = true);
    try {
      await _preferences.setBool(_preferenceKey, enable);
      if (!mounted) return false;
      setState(() {
        _enabled = enable;
        if (enable && generation != _generation) _locked = true;
      });
      return true;
    } catch (_) {
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unlock() async {
    final success = await _verify();
    if (!mounted) return;
    setState(() {
      if (success) {
        _locked = false;
      } else if (!_backgrounded) {
        _notice = _supported
            ? 'Could not unlock. Try again or sign in with Firebase.'
            : 'No supported biometric is enrolled. Sign in with Firebase instead.';
      }
    });
  }

  Future<void> _reauthenticate() async {
    if (_signingOut || _busy) return;
    setState(() => _signingOut = true);
    try {
      await widget.signOut();
    } catch (_) {
      if (mounted) setState(() => _notice = 'Could not sign out. Try again.');
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_busy) unawaited(_call('cancel'));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canView = !_initializing && !_locked;
    final colors = Theme.of(context).colorScheme;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (!_initializing)
          Offstage(
            offstage: !canView,
            child: ExcludeFocus(
              excluding: !canView,
              child: TickerMode(
                enabled: canView,
                child: _BiometricScope(
                  access: BiometricAccess(
                    enabled: _enabled,
                    available: _supported,
                    update: _update,
                  ),
                  child: NavigatorPopHandler<Object?>(
                    enabled: canView,
                    onPopWithResult: (value) =>
                        _navigator.currentState?.pop(value),
                    child: Navigator(
                      key: _navigator,
                      onGenerateRoute: (_) =>
                          MaterialPageRoute<void>(builder: (_) => widget.child),
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (!canView)
          Scaffold(
            body: SafeArea(
              child: Center(
                child: _initializing
                    ? const CircularProgressIndicator.adaptive()
                    : SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 370),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Center(
                                child: Container(
                                  width: 104,
                                  height: 104,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(32),
                                    gradient: const LinearGradient(
                                      colors: [
                                        Color(0xff1d3d71),
                                        Color(0xff101b2c),
                                      ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    border: Border.all(
                                      color: const Color(0xff2e5085),
                                    ),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Color(0x442968be),
                                        blurRadius: 44,
                                      ),
                                    ],
                                  ),
                                  child: Stack(
                                    children: [
                                      Center(
                                        child: Icon(
                                          Icons.fingerprint_rounded,
                                          color: colors.primary,
                                          size: 51,
                                        ),
                                      ),
                                      const Positioned(
                                        right: 9,
                                        bottom: 9,
                                        child: SyncLogo(size: 25),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 28),
                              Text(
                                'Workspace locked',
                                textAlign: TextAlign.center,
                                style: Theme.of(
                                  context,
                                ).textTheme.headlineMedium,
                              ),
                              const SizedBox(height: 9),
                              Text(
                                'Verify it’s you to open SyncSpace.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 24),
                              FilledButton.icon(
                                onPressed: _busy || _signingOut || !_supported
                                    ? null
                                    : _unlock,
                                icon: const Icon(Icons.fingerprint),
                                label: Text(
                                  _busy
                                      ? 'Verifying…'
                                      : 'Unlock with biometrics',
                                ),
                              ),
                              TextButton(
                                onPressed: _busy || _signingOut
                                    ? null
                                    : _reauthenticate,
                                child: const Text(
                                  'Sign in again with Firebase',
                                ),
                              ),
                              if (_notice != null || !_supported)
                                Text(
                                  _notice ??
                                      'A supported biometric is not available on this device.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
              ),
            ),
          ),
      ],
    );
  }
}

class BiometricSetting extends StatefulWidget {
  const BiometricSetting(this.access, {super.key});
  final BiometricAccess access;

  @override
  State<BiometricSetting> createState() => _BiometricSettingState();
}

class _BiometricSettingState extends State<BiometricSetting> {
  bool _busy = false;

  Future<void> _toggle(bool value) async {
    setState(() => _busy = true);
    final updated = await widget.access.update(value);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!updated) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Biometric setting was not changed.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    child: SwitchListTile(
      secondary: const Icon(Icons.fingerprint_rounded),
      title: const Text('Biometric lock'),
      subtitle: Text(
        widget.access.available
            ? 'Lock when SyncSpace goes into the background.'
            : 'Requires Android 11+ and an enrolled strong biometric.',
      ),
      value: widget.access.enabled,
      onChanged: _busy || !widget.access.available ? null : _toggle,
    ),
  );
}
