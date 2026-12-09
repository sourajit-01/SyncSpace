import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// Test fixture from the preferences plugin, not a second app dependency.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:syncspace/app/brand.dart';
import 'package:syncspace/features/auth/biometric_gate.dart';

void main() {
  const channel = MethodChannel('dev.syncspace/biometric');
  const preferenceKey = 'syncspace.biometric.v1.user';
  late bool available;
  late bool accepted;
  late int prompts;
  late int signOuts;

  void arrange({bool enabled = false}) {
    available = true;
    accepted = true;
    prompts = 0;
    signOuts = 0;
    final previous = SharedPreferencesAsyncPlatform.instance;
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.withData({preferenceKey: enabled});
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => switch (call.method) {
        'available' => available,
        'authenticate' => (++prompts > 0 && accepted),
        'cancel' => true,
        _ => throw MissingPluginException(),
      },
    );
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
      SharedPreferencesAsyncPlatform.instance = previous;
    });
  }

  Future<void> open(WidgetTester tester, {bool fresh = false}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: syncTheme(),
        home: BiometricGate(
          freshSignIn: fresh,
          accountId: 'user',
          signOut: () async {
            signOuts++;
          },
          child: Builder(
            builder: (context) => Scaffold(
              body: ListView(
                children: [
                  const Text('Private workspace'),
                  BiometricSetting(BiometricGate.maybeOf(context)!),
                  TextButton(
                    onPressed: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            const Scaffold(body: Text('Private note')),
                      ),
                    ),
                    child: const Text('Open note'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('A returning enrolled user must verify before seeing workspace', (
    tester,
  ) async {
    arrange(enabled: true);
    await open(tester);
    expect(find.text('Workspace locked'), findsOneWidget);
    expect(find.text('Private workspace'), findsNothing);
    accepted = false;
    await tester.tap(find.text('Unlock with biometrics'));
    await tester.pumpAndSettle();
    expect(find.text('Private workspace'), findsNothing);
    accepted = true;
    await tester.tap(find.text('Unlock with biometrics'));
    await tester.pumpAndSettle();
    expect(find.text('Private workspace'), findsOneWidget);
    expect(prompts, 2);
  });

  testWidgets(
    'Biometric lock starts off and overlays a nested note after backgrounding',
    (tester) async {
      arrange();
      await open(tester, fresh: true);
      expect(find.text('Private workspace'), findsOneWidget);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
      await tester.tap(find.text('Open note'));
      await tester.pumpAndSettle();
      expect(find.text('Private note'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Workspace locked'), findsOneWidget);
      expect(find.text('Private note'), findsNothing);
      await tester.tap(find.text('Unlock with biometrics'));
      await tester.pumpAndSettle();
      expect(find.text('Private note'), findsOneWidget);
      expect(prompts, 2);
    },
  );

  testWidgets(
    'Unavailable biometric offers Firebase fallback without revealing content',
    (tester) async {
      arrange(enabled: true);
      available = false;
      await open(tester);
      expect(find.text('Private workspace'), findsNothing);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await tester.tap(find.text('Sign in again with Firebase'));
      await tester.pumpAndSettle();
      expect(signOuts, 1);
      expect(prompts, 0);
    },
  );
}
