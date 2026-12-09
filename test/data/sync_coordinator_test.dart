import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncspace/core/data/local_repository.dart';
import 'package:syncspace/core/data/sync_coordinator.dart';

void main() {
  test(
    'foreground engine sends durable workspace and entity ops then pulls cursor',
    () async {
      final repo = LocalRepository.memory();
      addTearDown(repo.close);
      final workspace = await repo.createWorkspace('Offline first');
      final task = await repo.createTask(
        workspaceId: workspace.id,
        title: 'Sync me',
      );
      final adapter = _FakeAdapter();
      final dio = Dio(BaseOptions(baseUrl: 'https://syncspace.invalid'))
        ..httpClientAdapter = adapter;
      addTearDown(() => dio.close());
      final sync = SyncCoordinator(
        repository: repo,
        client: dio,
        token: () async => 'synthetic-token',
      );
      addTearDown(sync.close);

      final summary = await sync.syncNow();
      expect(summary.state, SyncState.synced);
      expect(summary.pushed, 2);
      expect(summary.pulled, 1);
      expect(adapter.workspaceId, workspace.id);
      expect(adapter.entityId, task.id);
      expect(await repo.syncCursor(workspace.id), 1);
      expect(await repo.watchSyncOperations().first, isEmpty);
    },
  );

  test(
    'local-only mode never issues a network request or consumes queue',
    () async {
      final repo = LocalRepository.memory();
      addTearDown(repo.close);
      await repo.createWorkspace('Private offline');
      final adapter = _FakeAdapter();
      final dio = Dio(BaseOptions(baseUrl: 'https://syncspace.invalid'))
        ..httpClientAdapter = adapter;
      addTearDown(() => dio.close());
      final sync = SyncCoordinator(
        repository: repo,
        client: dio,
        token: () async => null,
      );
      addTearDown(sync.close);
      expect((await sync.syncNow()).state, SyncState.localOnly);
      expect(adapter.calls, 0);
      expect(
        (await repo.watchSyncOperations().first).single.status,
        SyncOperationStatus.pending,
      );
    },
  );
}

final class _FakeAdapter implements HttpClientAdapter {
  String? workspaceId;
  String? entityId;
  Map<String, dynamic>? change;
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions request,
    Stream<Uint8List>? upload,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    expect(request.headers['Authorization'], 'Bearer synthetic-token');
    final path = request.uri.path;
    if (request.method == 'GET' && path == '/api/v1/workspaces') {
      return answer(
        workspaceId == null
            ? []
            : [
                {'id': workspaceId, 'name': 'Offline first', 'role': 'owner'},
              ],
      );
    }
    if (request.method == 'POST' && path == '/api/v1/workspaces') {
      workspaceId = (request.data as Map)['id'] as String;
      return answer({'id': workspaceId});
    }
    if (path == '/api/v1/workspaces/$workspaceId/sync' &&
        request.method == 'POST') {
      final operation =
          ((request.data as Map)['operations'] as List).single as Map;
      entityId = operation['entityId'] as String;
      change = {
        'cursor': 1,
        'entityId': entityId,
        'entityType': 'task',
        'version': 1,
        'deleted': false,
        'payload': operation['payload'],
      };
      return answer({
        'results': [
          {
            'operationId': operation['operationId'],
            'status': 'applied',
            'change': change,
          },
        ],
      });
    }
    if (path == '/api/v1/workspaces/$workspaceId/sync' &&
        request.method == 'GET') {
      return answer({
        'changes': [change],
        'nextCursor': 1,
        'hasMore': false,
      });
    }
    return answer({'error': 'Not found'}, 404);
  }

  static ResponseBody answer(Object body, [int status = 200]) =>
      ResponseBody.fromString(
        jsonEncode(body),
        status,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );

  @override
  void close({bool force = false}) {}
}
