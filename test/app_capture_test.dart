import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
// Use the plugin's own test double; production code never imports it.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:syncspace/app/brand.dart';
import 'package:syncspace/app/syncspace_app.dart';
import 'package:syncspace/core/data/local_repository.dart';
import 'package:syncspace/features/auth/auth_gate.dart';
import 'package:syncspace/features/auth/auth_screens.dart';
import 'package:syncspace/features/auth/biometric_gate.dart';

Future<void> loadCaptureFont(WidgetTester tester) async {
  final env = Platform.environment;
  final root = env['FLUTTER_ROOT'];
  if (env['SYNCSPACE_CAPTURE_DIR'] == null || root == null) return;
  final dir = '$root/bin/cache/artifacts/material_fonts';
  await tester.runAsync(() async {
    final textFont = FontLoader('SyncCapture');
    for (final variant in ['Regular', 'Medium', 'Bold', 'Italic']) {
      textFont.addFont(
        File(
          '$dir/Roboto-$variant.ttf',
        ).readAsBytes().then(ByteData.sublistView),
      );
    }
    await textFont.load();
    final icons = FontLoader('MaterialIcons');
    icons.addFont(
      File(
        '$dir/MaterialIcons-Regular.otf',
      ).readAsBytes().then(ByteData.sublistView),
    );
    await icons.load();
  });
}

ThemeData captureTheme() {
  final theme = syncTheme();
  if (Platform.environment['SYNCSPACE_CAPTURE_DIR'] == null) return theme;
  return theme.copyWith(
    textTheme: theme.textTheme.apply(fontFamily: 'SyncCapture'),
    primaryTextTheme: theme.primaryTextTheme.apply(fontFamily: 'SyncCapture'),
  );
}

Future<void> capture(
  WidgetTester tester,
  GlobalKey key,
  String name, {
  double ratio = 2,
}) async {
  final target = Platform.environment['SYNCSPACE_CAPTURE_DIR'];
  if (target == null) return;
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: ratio);
    final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    await Directory(target).create(recursive: true);
    await File('$target/$name.png').writeAsBytes(data.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  testWidgets(
    'Renders a real workspace, tasks and notes in the black and blue theme',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      await loadCaptureFont(tester);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repo = LocalRepository.memory();
      addTearDown(repo.close);
      await tester.runAsync(() async {
        await repo.initialize();
        final workspace = await repo.createWorkspace(
          'Studio North',
          description: 'Example workspace for the SyncSpace walkthrough.',
        );
        final day = DateTime.now();
        await repo.createTask(
          workspaceId: workspace.id,
          title: 'Review onboarding flow',
          description:
              'Check the first-run experience in the black and blue theme.',
          dueAt: day,
          priority: TaskPriority.high,
        );
        await repo.createTask(
          workspaceId: workspace.id,
          title: 'Design workspace icons',
          dueAt: day.add(const Duration(days: 2)),
          status: TaskStatus.inProgress,
        );
        await repo.createTask(
          workspaceId: workspace.id,
          title: 'Draft sprint brief',
          dueAt: day.add(const Duration(days: 5)),
        );
        await repo.createTask(
          workspaceId: workspace.id,
          title: 'Agree on release scope',
          status: TaskStatus.done,
        );
        await repo.createDocument(
          workspaceId: workspace.id,
          title: 'Sprint brief',
          content:
              '# Sprint brief\n\n## Focus\nMake it easy to plan work while offline.\n\n- Validate task creation\n- Review the notes editor',
        );
        await repo.createDocument(
          workspaceId: workspace.id,
          title: 'Design notes',
          content: '# Design notes\n\nKeep the interface calm and readable.',
        );
      });
      final key = GlobalKey();
      Widget screen() => ProviderScope(
        child: RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: captureTheme(),
            home: WorkspaceShell(
              repository: repo,
              session: AuthWorkspace(
                isLocal: true,
                user: null,
                signOut: () async {},
              ),
            ),
          ),
        ),
      );
      Future<void> settle() async {
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 45));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
        }
        await tester.pump(const Duration(milliseconds: 350));
      }

      await tester.pumpWidget(screen());
      await settle();
      expect(find.text('SyncSpace'), findsOneWidget);
      expect(find.text('Studio North'), findsWidgets);
      await capture(tester, key, '01-overview');
      await tester.tap(find.text('Search').first);
      await settle();
      expect(find.text('Workspace search'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'sprint brief');
      await settle();
      expect(find.text('Draft sprint brief'), findsOneWidget);
      expect(find.text('Sprint brief'), findsOneWidget);
      await capture(tester, key, '07-workspace-search');
      await tester.tap(find.widgetWithText(ChoiceChip, 'Notes'));
      await settle();
      expect(find.text('Draft sprint brief'), findsNothing);
      expect(find.text('Sprint brief'), findsOneWidget);
      await tester.pageBack();
      await settle();
      await tester.tap(find.text('Quick note'));
      await settle();
      expect(find.text('Start a new document'), findsOneWidget);
      await tester.tap(find.text('Blank document'));
      await settle();
      expect(find.text('Untitled document'), findsWidgets);
      await tester.pageBack();
      await settle();
      await tester.tap(find.text('Quick task'));
      await settle();
      expect(find.text('Task title'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Task title'),
        'Quick-captured task',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Create task'));
      await settle();

      await tester.tap(find.text('Tasks').last);
      await settle();
      expect(find.text('Review onboarding flow'), findsWidgets);
      expect(find.text('Quick-captured task'), findsOneWidget);
      await capture(tester, key, '02-tasks');
      await tester.tap(find.text('Notes').last);
      await settle();
      expect(find.text('Sprint brief'), findsWidgets);
      await capture(tester, key, '03-notes');
      await tester.tap(find.text('Settings').last);
      await settle();
      expect(find.text('Appearance'), findsNothing);
      expect(find.byType(SegmentedButton<ThemeMode>), findsNothing);
      expect(find.text('Sync monitor'), findsOneWidget);
      await capture(tester, key, '04-settings');
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );

  testWidgets('Renders SyncSpace onboarding and sign-in screens', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 932));
    await loadCaptureFont(tester);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final key = GlobalKey();
    Widget frame(Widget page) => RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: captureTheme(),
        home: page,
      ),
    );
    await tester.pumpWidget(frame(SyncOnboarding(onFinish: () {})));
    await tester.pumpAndSettle();
    await capture(tester, key, '05-onboarding');
    await tester.pumpWidget(
      frame(SignInScreen(auth: null, openDeviceWorkspace: () {})),
    );
    await tester.pumpAndSettle();
    await capture(tester, key, '06-sign-in');
  });
  testWidgets('Platform light preference never overrides dark appearance', (
    tester,
  ) async {
    final preferences = SharedPreferencesAsyncPlatform.instance;
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = preferences);
    await tester.binding.setSurfaceSize(const Size(360, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final dispatcher = tester.binding.platformDispatcher;
    dispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(dispatcher.clearPlatformBrightnessTestValue);
    final theme = syncTheme();
    await tester.pumpWidget(
      ProviderScope(child: const SyncSpaceApp(firebaseReady: false)),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text('Make room for your best work.'), findsOneWidget);
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.dark);
    expect(app.theme?.brightness, Brightness.dark);
    expect(app.darkTheme?.scaffoldBackgroundColor, const Color(0xff08090c));
    expect(
      theme.colorScheme.primary.b,
      greaterThan(theme.colorScheme.primary.r),
    );
  });

  testWidgets('Renders the biometric lock before opening protected content', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 932));
    await loadCaptureFont(tester);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final preferences = SharedPreferencesAsyncPlatform.instance;
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.withData({
          'syncspace.biometric.v1.screenshot': true,
        });
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = preferences);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    const channel = MethodChannel('dev.syncspace/biometric');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => call.method == 'available',
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: captureTheme(),
          home: BiometricGate(
            accountId: 'screenshot',
            freshSignIn: false,
            signOut: () async {},
            child: const Scaffold(body: Text('Workspace content')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Workspace locked'), findsOneWidget);
    expect(find.text('Workspace content'), findsNothing);
    await capture(tester, key, '08-biometric-lock');
  });

  testWidgets('Renders the actual SyncSpace app logo', (tester) async {
    await tester.binding.setSurfaceSize(const Size(96, 96));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final key = GlobalKey();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(key: key, child: const SyncLogo(size: 96)),
      ),
    );
    await capture(tester, key, 'syncspace-logo', ratio: 6);
  });
}
