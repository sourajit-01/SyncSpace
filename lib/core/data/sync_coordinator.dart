import 'dart:async';

import 'package:dio/dio.dart';

import 'local_repository.dart';

enum SyncState {
  localOnly,
  synced,
  synchronizing,
  conflict,
  offline,
  attention,
}

final class SyncSummary {
  const SyncSummary(this.state, {this.pushed = 0, this.pulled = 0});
  final SyncState state;
  final int pushed;
  final int pulled;
}

/// Sends immutable operation IDs in order, then pulls cursor-based changes.
/// The injected token callback must belong to the same account as the database.
final class SyncCoordinator {
  SyncCoordinator({
    required this.repository,
    required this.client,
    required this.token,
  });
  final LocalRepository repository;
  final Dio client;
  final Future<String?> Function() token;

  final _states = StreamController<SyncSummary>.broadcast();
  final _cancel = CancelToken();
  Timer? _timer;
  Future<SyncSummary>? _running;
  SyncSummary _latest = const SyncSummary(SyncState.localOnly);
  bool _disposed = false;

  SyncSummary get latest => _latest;
  Stream<SyncSummary> watchState() async* {
    yield _latest;
    yield* _states.stream;
  }

  /// A short foreground timer retries after reconnect; no OS background jobs.
  void start({Duration interval = const Duration(seconds: 20)}) {
    if (_disposed) return;
    _timer?.cancel();
    _timer = Timer.periodic(interval, (_) => unawaited(syncNow()));
    unawaited(syncNow());
  }

  Future<void> close() async {
    if (_disposed) return;
    _disposed = true;
    _timer?.cancel();
    _cancel.cancel('Sync coordinator closed');
    await _running;
    unawaited(_states.close());
  }

  Future<SyncSummary> syncNow() {
    if (_disposed) return Future.value(_latest);
    return _running ??= _sync().whenComplete(() {
      _running = null;
    });
  }

  SyncSummary _publish(SyncState state, {int pushed = 0, int pulled = 0}) {
    final next = SyncSummary(state, pushed: pushed, pulled: pulled);
    if (!_disposed) {
      _latest = next;
      _states.add(next);
    }
    return next;
  }

  Future<SyncSummary> _sync() async {
    var pushed = 0;
    var pulled = 0;
    try {
      final bearer = await token();
      if (_disposed || bearer == null || bearer.isEmpty) {
        return _publish(SyncState.localOnly);
      }
      final options = Options(headers: {'Authorization': 'Bearer $bearer'});
      _publish(SyncState.synchronizing);
      final response = await client.get<dynamic>(
        '/api/v1/workspaces',
        options: options,
        cancelToken: _cancel,
      );
      final workspaces = response.data is List
          ? response.data as List
          : (_map(response.data)['workspaces'] as List);
      await repository.reconcileWorkspaces(workspaces.map(_map).toList());
      for (var n = 0; n < 100 && !_disposed; n++) {
        final operation = await repository.takeNextSyncOperation();
        if (operation == null) break;
        try {
          if (operation.entityType == SyncEntityType.workspace) {
            final payload = {
              'name': operation.payload['name'],
              'description': operation.payload['description'],
            };
            if (operation.operationType == SyncOperationType.create) {
              await client.post<dynamic>(
                '/api/v1/workspaces',
                data: {'id': operation.entityId, ...payload},
                options: options,
                cancelToken: _cancel,
              );
            } else {
              await client.patch<dynamic>(
                '/api/v1/workspaces/${operation.workspaceId}',
                data: {...payload, 'archived': operation.payload['archived']},
                options: options,
                cancelToken: _cancel,
              );
            }
            await repository.markOperationSynced(operation.id);
            pushed++;
            continue;
          }
          final result = await client.post<dynamic>(
            '/api/v1/workspaces/${operation.workspaceId}/sync',
            options: options,
            cancelToken: _cancel,
            data: {
              'operations': [
                {
                  'operationId': operation.id,
                  'entityType': operation.entityType.name,
                  'entityId': operation.entityId,
                  'baseVersion': operation.baseVersion,
                  'deleted': false,
                  'payload': operation.payload,
                },
              ],
            },
          );
          final results = _map(result.data)['results'] as List;
          final reply = results
              .map(_map)
              .where((item) => item['operationId'] == operation.id)
              .firstOrNull;
          if (reply == null) {
            throw const FormatException('Missing operation result.');
          }
          switch (reply['status']) {
            case 'applied':
              await repository.markOperationSynced(operation.id);
              pushed++;
            case 'conflict':
              final remote = reply['change'];
              await repository.markOperationConflict(
                operation.id,
                remote == null ? null : _map(remote),
              );
            default:
              throw const FormatException('Unexpected operation result.');
          }
        } on DioException catch (error) {
          final http = error.response?.statusCode;
          final transient =
              http == null || http == 401 || http == 429 || http >= 500;
          await repository.markOperationFailed(
            operation.id,
            transient
                ? 'Sync temporarily unavailable. The local edit is safe.'
                : 'The server did not accept this edit.',
            autoRetry: transient,
          );
          if (transient) rethrow;
        } on FormatException {
          await repository.markOperationFailed(
            operation.id,
            'The server returned an unexpected sync response.',
            autoRetry: false,
          );
        }
      }

      final pending = await repository.watchSyncOperations().first;
      final unsent = pending
          .where(
            (o) =>
                o.entityType == SyncEntityType.workspace &&
                o.operationType == SyncOperationType.create,
          )
          .map((o) => o.workspaceId)
          .toSet();
      for (final workspace in await repository.listWorkspaces()) {
        if (_disposed || unsent.contains(workspace.id)) continue;
        var cursor = await repository.syncCursor(workspace.id);
        for (var n = 0; n < 20 && !_disposed; n++) {
          final response = await client.get<dynamic>(
            '/api/v1/workspaces/${workspace.id}/sync',
            queryParameters: {'cursor': cursor, 'limit': 100},
            options: options,
            cancelToken: _cancel,
          );
          final data = _map(response.data);
          final changes = (data['changes'] as List).map(_map).toList();
          final next = data['nextCursor'] as int;
          if (next < cursor || (data['hasMore'] == true && next == cursor)) {
            throw const FormatException('Invalid sync cursor.');
          }
          await repository.applyRemotePage(workspace.id, changes, next);
          pulled += changes.length;
          cursor = next;
          if (data['hasMore'] != true) break;
        }
      }
      await repository.recordSuccessfulSync();
      final remaining = await repository.watchSyncOperations().first;
      final state =
          remaining.any((o) => o.status == SyncOperationStatus.conflict)
          ? SyncState.conflict
          : remaining.isNotEmpty
          ? SyncState.attention
          : SyncState.synced;
      return _publish(state, pushed: pushed, pulled: pulled);
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      return _publish(
        status == null ? SyncState.offline : SyncState.attention,
        pushed: pushed,
        pulled: pulled,
      );
    } catch (_) {
      return _publish(SyncState.attention, pushed: pushed, pulled: pulled);
    }
  }

  static Map<String, dynamic> _map(Object? value) {
    if (value is! Map) throw const FormatException('Expected a JSON object.');
    return Map<String, dynamic>.from(value);
  }
}
