import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/data/local_repository.dart';
import '../core/data/sync_coordinator.dart';
import '../features/auth/auth_gate.dart';
import '../features/auth/biometric_gate.dart';
import '../features/documents/documents_page.dart';
import '../features/tasks/tasks_page.dart';
import '../features/workspace/dashboard_page.dart';
import 'brand.dart';

class SyncSpaceApp extends StatefulWidget {
  const SyncSpaceApp({super.key, required this.firebaseReady});
  final bool firebaseReady;
  @override
  State<SyncSpaceApp> createState() => _AppState();
}

class _AppState extends State<SyncSpaceApp> {
  late final GoRouter _router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => AuthGate(
          firebaseReady: widget.firebaseReady,
          builder: (session) => _OpenWorkspace(
            key: ValueKey(session.user?.uid ?? 'local'),
            session: session,
          ),
        ),
      ),
    ],
  );
  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    routerConfig: _router,
    title: 'SyncSpace',
    debugShowCheckedModeBanner: false,
    theme: syncTheme(),
    darkTheme: syncTheme(),
    themeMode: ThemeMode.dark,
  );
}

class _OpenWorkspace extends StatefulWidget {
  const _OpenWorkspace({super.key, required this.session});
  final AuthWorkspace session;
  @override
  State<_OpenWorkspace> createState() => _OpenWorkspaceState();
}

class _OpenWorkspaceState extends State<_OpenWorkspace> {
  LocalRepository? _repository;
  SyncCoordinator? _coordinator;
  bool _failed = false;
  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    LocalRepository? repo;
    try {
      final directory = await getApplicationDocumentsDirectory();
      final actor = widget.session.user?.uid ?? 'device';
      final filename = 'sync_${Uri.encodeComponent(actor)}.sqlite';
      repo = LocalRepository.open(p.join(directory.path, filename));
      await repo.initialize();
      if (!mounted) {
        await repo.close();
        return;
      }
      const url = String.fromEnvironment('SYNCSPACE_API_URL');
      final uri = Uri.tryParse(url);
      final localDev =
          uri != null &&
          const {'localhost', '127.0.0.1', '10.0.2.2'}.contains(uri.host) &&
          uri.scheme == 'http';
      if (!widget.session.isLocal &&
          uri != null &&
          uri.hasAuthority &&
          (uri.scheme == 'https' || localDev)) {
        _coordinator = SyncCoordinator(
          repository: repo,
          client: Dio(
            BaseOptions(
              baseUrl: uri.origin,
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 12),
            ),
          ),
          token: () => widget.session.getIdToken(),
        )..start();
      }
      setState(() => _repository = repo);
    } catch (_) {
      if (repo != null) {
        await repo.close();
      }
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    final repo = _repository;
    final sync = _coordinator;
    unawaited(() async {
      await sync?.close();
      await repo?.close();
    }());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = _repository;
    if (r != null) {
      return WorkspaceShell(
        repository: r,
        coordinator: _coordinator,
        session: widget.session,
      );
    }
    return Scaffold(
      body: Center(
        child: _failed
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Could not open device storage.'),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: () {
                      setState(() => _failed = false);
                      unawaited(_open());
                    },
                    child: const Text('Retry'),
                  ),
                ],
              )
            : const CircularProgressIndicator.adaptive(),
      ),
    );
  }
}

class WorkspaceShell extends StatefulWidget {
  const WorkspaceShell({
    super.key,
    required this.repository,
    required this.session,
    this.coordinator,
  });
  final LocalRepository repository;
  final AuthWorkspace session;
  final SyncCoordinator? coordinator;
  @override
  State<WorkspaceShell> createState() => _WorkspaceShellState();
}

class _WorkspaceShellState extends State<WorkspaceShell> {
  int current = 0;
  String? workspaceId;
  late final _workspaces = widget.repository.watchWorkspaces();
  late final _sync = widget.coordinator?.watchState();
  void selectWorkspace(String? id) => setState(() => workspaceId = id);
  void selectPage(int i) => setState(() => current = i);
  static const _tabs = [
    (
      icon: Icons.dashboard_outlined,
      selected: Icons.dashboard_rounded,
      label: 'Overview',
    ),
    (
      icon: Icons.view_kanban_outlined,
      selected: Icons.view_kanban_rounded,
      label: 'Tasks',
    ),
    (
      icon: Icons.article_outlined,
      selected: Icons.article_rounded,
      label: 'Notes',
    ),
    (
      icon: Icons.settings_outlined,
      selected: Icons.settings_rounded,
      label: 'Settings',
    ),
  ];
  String syncLabel(SyncState? state) => switch (state) {
    SyncState.synced => 'Connected',
    SyncState.synchronizing => 'Syncing',
    SyncState.conflict => 'Review changes',
    SyncState.offline => 'Offline',
    SyncState.attention => 'Sync needs attention',
    SyncState.localOnly ||
    null => widget.session.isLocal ? 'Device only' : 'Sync not configured',
  };
  @override
  Widget build(BuildContext context) => StreamBuilder<List<Workspace>>(
    stream: _workspaces,
    builder: (context, snapshot) {
      final rows = snapshot.data ?? const <Workspace>[];
      final id = rows.any((w) => w.id == workspaceId)
          ? workspaceId
          : rows.firstOrNull?.id;
      final theme = Theme.of(context);
      final name =
          widget.session.user?.displayName ??
          (widget.session.isLocal ? 'there' : null);
      final content = IndexedStack(
        index: current,
        sizing: StackFit.expand,
        children: [
          DashboardPage(
            repository: widget.repository,
            workspaceId: id,
            onWorkspaceChanged: selectWorkspace,
            displayName: name,
            onOpenTasks: () => selectPage(1),
          ),
          TasksPage(
            repository: widget.repository,
            workspaceId: id,
            onWorkspaceChanged: selectWorkspace,
          ),
          if (id != null)
            DocumentsPage(
              key: ValueKey(id),
              repository: widget.repository,
              workspaceId: id,
            )
          else
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.article_outlined,
                      color: theme.colorScheme.primary,
                      size: 34,
                    ),
                    const SizedBox(height: 12),
                    const Text('Make space for your notes'),
                    const SizedBox(height: 8),
                    FilledButton.tonal(
                      onPressed: () => selectPage(0),
                      child: const Text('Open workspaces'),
                    ),
                  ],
                ),
              ),
            ),
          _Settings(
            repository: widget.repository,
            coordinator: widget.coordinator,
            session: widget.session,
          ),
        ],
      );
      return LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= 760;
          final indicator = StreamBuilder<SyncSummary>(
            stream: _sync,
            builder: (context, snap) {
              final state = snap.data?.state;
              return Padding(
                padding: const EdgeInsets.only(right: 14),
                child: Center(
                  child: Chip(
                    avatar: Icon(
                      state == SyncState.offline
                          ? Icons.cloud_off_rounded
                          : Icons.circle,
                      size: 11,
                      color: theme.colorScheme.secondary,
                    ),
                    padding: EdgeInsets.zero,
                    label: Text(
                      syncLabel(state),
                      style: theme.textTheme.labelSmall,
                    ),
                  ),
                ),
              );
            },
          );
          return Scaffold(
            appBar: AppBar(
              title: const Row(
                children: [
                  SyncLogo(size: 33),
                  SizedBox(width: 11),
                  Flexible(
                    child: Text(
                      'SyncSpace',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.6,
                      ),
                    ),
                  ),
                ],
              ),
              actions: [indicator],
            ),
            body: wide
                ? Row(
                    children: [
                      NavigationRail(
                        selectedIndex: current,
                        labelType: NavigationRailLabelType.all,
                        onDestinationSelected: selectPage,
                        destinations: _tabs
                            .map(
                              (d) => NavigationRailDestination(
                                icon: Icon(d.icon),
                                selectedIcon: Icon(d.selected),
                                label: Text(d.label),
                              ),
                            )
                            .toList(),
                      ),
                      Expanded(child: content),
                    ],
                  )
                : content,
            bottomNavigationBar: wide
                ? null
                : NavigationBar(
                    selectedIndex: current,
                    onDestinationSelected: selectPage,
                    destinations: _tabs
                        .map(
                          (d) => NavigationDestination(
                            icon: Icon(d.icon),
                            selectedIcon: Icon(d.selected),
                            label: d.label,
                          ),
                        )
                        .toList(),
                  ),
          );
        },
      );
    },
  );
}

class _Settings extends StatelessWidget {
  const _Settings({
    required this.repository,
    required this.session,
    this.coordinator,
  });
  final LocalRepository repository;
  final AuthWorkspace session;
  final SyncCoordinator? coordinator;
  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 26),
      children: [
        Text(
          'Settings',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          'Manage your account and check sync status.',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 18),
        Card(
          child: ListTile(
            leading: const Icon(Icons.account_circle_outlined),
            title: Text(
              session.isLocal
                  ? 'Device-only workspace'
                  : (session.user?.displayName ?? 'Firebase account'),
            ),
            subtitle: Text(
              session.isLocal
                  ? 'Changes stay on this device.'
                  : (session.user?.email ?? 'Signed in'),
            ),
            trailing: TextButton(
              onPressed: () => unawaited(session.signOut()),
              child: Text(session.isLocal ? 'Exit' : 'Sign out'),
            ),
          ),
        ),
        if (BiometricGate.maybeOf(context) case final access?)
          BiometricSetting(access),
        Card(
          child: ListTile(
            leading: const Icon(Icons.sync_rounded),
            title: const Text('Sync monitor'),
            subtitle: Text(
              coordinator == null
                  ? 'Cloud sync is not configured'
                  : 'Review queued and failed changes',
            ),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => _SyncMonitor(
                  repository: repository,
                  coordinator: coordinator,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SyncMonitor extends StatelessWidget {
  const _SyncMonitor({required this.repository, this.coordinator});
  final LocalRepository repository;
  final SyncCoordinator? coordinator;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Sync monitor'),
      actions: [
        if (coordinator != null)
          IconButton(
            onPressed: () => unawaited(coordinator!.syncNow()),
            tooltip: 'Sync now',
            icon: const Icon(Icons.refresh),
          ),
      ],
    ),
    body: StreamBuilder<List<SyncOperation>>(
      stream: repository.watchSyncOperations(),
      builder: (context, snap) {
        if (snap.hasError) {
          return const Center(child: Text('Could not read the local queue.'));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator.adaptive());
        }
        final q = snap.data!;
        return ListView(
          padding: const EdgeInsets.all(18),
          children: [
            StreamBuilder<DateTime?>(
              stream: repository.watchLastSuccessfulSync(),
              builder: (_, s) => Text(
                s.data == null
                    ? 'Last successful sync: none'
                    : 'Last successful sync: ${s.data!.toLocal()}',
              ),
            ),
            const SizedBox(height: 12),
            if (q.isEmpty) const Text('No queued changes.'),
            for (final op in q)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.sync),
                  title: Text('${op.entityType.name} • ${op.status.name}'),
                  subtitle: Text(op.entityId),
                ),
              ),
          ],
        );
      },
    ),
  );
}
