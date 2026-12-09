import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:uuid/uuid.dart';

import 'local_database.dart';
import 'local_models.dart';

export 'local_models.dart';

final class LocalRepository {
  LocalRepository._(this._db, DateTime Function()? clock)
    : _clock = clock ?? DateTime.now;

  factory LocalRepository.open(String path, {DateTime Function()? clock}) =>
      LocalRepository._(
        LocalDatabase(NativeDatabase.createInBackground(File(path))),
        clock,
      );

  factory LocalRepository.memory({DateTime Function()? clock}) =>
      LocalRepository._(LocalDatabase(NativeDatabase.memory()), clock);

  final LocalDatabase _db;
  final DateTime Function() _clock;
  final _changes = StreamController<void>.broadcast();
  final _uuid = const Uuid();
  Future<void>? _initializing;
  bool _closed = false;
  DateTime get _now => _clock().toUtc();

  Future<void> initialize() => _initializing ??= _db.customStatement(
    "UPDATE sync_operations SET status = 'pending', next_attempt_at = NULL WHERE status = 'syncing'",
  );

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    unawaited(_changes.close());
    await _db.close();
  }

  Future<T> _write<T>(Future<T> Function() action) async {
    await initialize();
    final result = await _db.transaction(action);
    if (!_closed) _changes.add(null);
    return result;
  }

  Stream<T> _watch<T>(Future<T> Function() load) => Stream.multi((sink) {
    Future<void> tail = Future<void>.value();
    bool cancelled = false;
    void refresh() {
      tail = tail.then((_) async {
        if (cancelled || _closed) return;
        try {
          final data = await load();
          if (!cancelled) sink.add(data);
        } catch (error, trace) {
          if (!cancelled && !_closed) sink.addError(error, trace);
        }
      });
    }

    final sub = _changes.stream.listen((_) => refresh(), onDone: sink.close);
    sink.onCancel = () {
      cancelled = true;
      return sub.cancel();
    };
    refresh();
  });

  Future<List<QueryRow>> _query(
    String sql, [
    List<Variable> variables = const [],
  ]) => _db.customSelect(sql, variables: variables).get();

  Stream<List<Workspace>> watchWorkspaces({bool includeArchived = false}) =>
      _watch(() => listWorkspaces(includeArchived: includeArchived));

  Future<List<Workspace>> listWorkspaces({bool includeArchived = false}) async {
    await initialize();
    final rows = await _query(
      'SELECT * FROM workspaces ${includeArchived ? '' : 'WHERE archived = 0'} ORDER BY created_at, id',
    );
    return rows.map(_workspace).toList(growable: false);
  }

  Future<Workspace> createWorkspace(String name, {String description = ''}) =>
      _write(() async {
        final now = _now;
        final model = Workspace(
          id: _uuid.v4(),
          name: _cleanName(name, limit: 100),
          description: _text(description, 2000),
          createdAt: now,
          updatedAt: now,
        );
        await _persistWorkspace(model);
        await _enqueue(
          model.id,
          model.id,
          SyncEntityType.workspace,
          0,
          model.toJson(),
        );
        return model;
      });

  Future<void> updateWorkspace(Workspace value) => _write(() async {
    final current = await _findWorkspace(value.id);
    if (current == null) throw StateError('Workspace not found.');
    _checkVersion(value.id, value.version, current.version);
    if (current.role != 'owner' && current.role != 'admin') {
      throw StateError('Only workspace owners and admins can edit it.');
    }
    final model = current.copyWith(
      name: _cleanName(value.name, limit: 100),
      description: _text(value.description, 2000),
      archived: value.archived,
      updatedAt: _now,
      version: current.version + 1,
    );
    await _persistWorkspace(model);
    await _enqueue(
      model.id,
      model.id,
      SyncEntityType.workspace,
      current.version,
      model.toJson(),
    );
  });

  Future<void> archiveWorkspace(String id) async {
    final workspace = await _findWorkspace(id);
    if (workspace != null) {
      await updateWorkspace(workspace.copyWith(archived: true));
    }
  }

  Stream<List<TaskRecord>> watchTasks({
    String? workspaceId,
    bool includeArchived = false,
  }) => _watch(() async {
    final rows = await _listEntities(
      SyncEntityType.task,
      workspaceId,
      includeArchived,
    );
    return rows.map(_task).toList(growable: false);
  });

  Stream<List<DocumentRecord>> watchDocuments({
    String? workspaceId,
    bool includeArchived = false,
  }) => _watch(() async {
    final rows = await _listEntities(
      SyncEntityType.document,
      workspaceId,
      includeArchived,
    );
    return rows.map(_document).toList(growable: false);
  });

  Stream<List<DocumentRecord>> watchDocumentHistory(
    String documentId,
  ) => _watch(() async {
    await initialize();
    final rows = await _query(
      'SELECT e.id, e.workspace_id, h.payload, h.version, e.created_at FROM document_history h JOIN entities e ON e.id=h.entity_id WHERE h.entity_id=? ORDER BY h.local_seq DESC',
      [Variable<String>(documentId)],
    );
    return rows.map(_document).toList(growable: false);
  });

  Future<TaskRecord> createTask({
    required String workspaceId,
    required String title,
    String description = '',
    TaskStatus status = TaskStatus.todo,
    TaskPriority priority = TaskPriority.medium,
    DateTime? dueAt,
  }) => _write(() async {
    await _checkWorkspaceWrite(workspaceId);
    final now = _now;
    final task = TaskRecord(
      id: _uuid.v4(),
      workspaceId: workspaceId,
      title: _cleanName(title),
      description: _text(description, 20000),
      status: status,
      priority: priority,
      dueAt: dueAt?.toUtc(),
      createdAt: now,
      updatedAt: now,
    );
    await _persistEntity(
      task.id,
      task.workspaceId,
      SyncEntityType.task,
      task.version,
      task.toJson(),
      false,
      now,
      now,
    );
    await _enqueue(
      task.workspaceId,
      task.id,
      SyncEntityType.task,
      0,
      task.toJson(),
    );
    return task;
  });

  Future<void> updateTask(TaskRecord task) => _write(() => _updateTask(task));

  Future<void> _updateTask(TaskRecord task) async {
    final row = await _findEntity(task.id, SyncEntityType.task);
    if (row == null) throw StateError('Task not found.');
    final current = _task(row);
    _checkVersion(task.id, task.version, current.version);
    await _checkWorkspaceWrite(current.workspaceId);
    final next = current.copyWith(
      title: _cleanName(task.title),
      description: _text(task.description, 20000),
      status: task.status,
      priority: task.priority,
      dueAt: task.dueAt?.toUtc(),
      archived: task.archived,
      version: current.version + 1,
      updatedAt: _now,
    );
    await _persistEntity(
      next.id,
      next.workspaceId,
      SyncEntityType.task,
      next.version,
      next.toJson(),
      next.archived,
      next.createdAt,
      next.updatedAt,
    );
    await _enqueue(
      next.workspaceId,
      next.id,
      SyncEntityType.task,
      current.version,
      next.toJson(),
    );
  }

  Future<void> archiveTask(String id) => _write(() async {
    final row = await _findEntity(id, SyncEntityType.task);
    if (row != null) await _updateTask(_task(row).copyWith(archived: true));
  });

  Future<DocumentRecord> createDocument({
    required String workspaceId,
    required String title,
    String content = '',
  }) => _write(() async {
    await _checkWorkspaceWrite(workspaceId);
    final now = _now;
    final document = DocumentRecord(
      id: _uuid.v4(),
      workspaceId: workspaceId,
      title: _cleanName(title),
      content: _text(content, 60000),
      createdAt: now,
      updatedAt: now,
    );
    await _persistDocument(document);
    await _enqueue(
      document.workspaceId,
      document.id,
      SyncEntityType.document,
      0,
      document.toJson(),
    );
    return document;
  });

  Future<void> updateDocument(DocumentRecord document) =>
      _write(() => _updateDocument(document));

  Future<void> _updateDocument(DocumentRecord document) async {
    final row = await _findEntity(document.id, SyncEntityType.document);
    if (row == null) throw StateError('Document not found.');
    final current = _document(row);
    _checkVersion(document.id, document.version, current.version);
    await _checkWorkspaceWrite(current.workspaceId);
    final next = current.copyWith(
      title: _cleanName(document.title),
      content: _text(document.content, 60000),
      archived: document.archived,
      version: current.version + 1,
      updatedAt: _now,
    );
    await _persistDocument(next);
    await _enqueue(
      next.workspaceId,
      next.id,
      SyncEntityType.document,
      current.version,
      next.toJson(),
    );
  }

  Future<void> archiveDocument(String id) => _write(() async {
    final row = await _findEntity(id, SyncEntityType.document);
    if (row != null) {
      await _updateDocument(_document(row).copyWith(archived: true));
    }
  });

  Future<List<QueryRow>> _listEntities(
    SyncEntityType type,
    String? workspaceId,
    bool includeArchived,
  ) async {
    await initialize();
    return _query(
      'SELECT e.* FROM entities e JOIN workspaces w ON w.id=e.workspace_id WHERE e.entity_type=? '
      'AND w.archived=0 ${includeArchived ? '' : 'AND e.archived=0 '}${workspaceId == null ? '' : 'AND w.id=? '}'
      'ORDER BY e.updated_at DESC, e.id',
      [
        Variable<String>(type.name),
        if (workspaceId != null) Variable<String>(workspaceId),
      ],
    );
  }

  Future<QueryRow?> _findEntity(String id, SyncEntityType type) async =>
      (await _query('SELECT * FROM entities WHERE id=? AND entity_type=?', [
        Variable<String>(id),
        Variable<String>(type.name),
      ])).firstOrNull;

  Future<Workspace?> _findWorkspace(String id) async {
    await initialize();
    final row = (await _query('SELECT * FROM workspaces WHERE id=?', [
      Variable<String>(id),
    ])).firstOrNull;
    return row == null ? null : _workspace(row);
  }

  Future<void> _checkWorkspaceWrite(String id) async {
    final workspace = await _findWorkspace(id);
    if (workspace == null || workspace.archived) {
      throw StateError('Choose an active workspace first.');
    }
    if (workspace.role == 'viewer') {
      throw StateError('This workspace is read-only.');
    }
  }

  Future<void> _persistWorkspace(Workspace value) => _db.customStatement(
    '''
    INSERT INTO workspaces(id,name,description,role,version,archived,created_at,updated_at)
    VALUES(?,?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET name=excluded.name,
      description=excluded.description,role=excluded.role,version=excluded.version,
      archived=excluded.archived,updated_at=excluded.updated_at
  ''',
    [
      value.id,
      value.name,
      value.description,
      value.role,
      value.version,
      value.archived ? 1 : 0,
      value.createdAt.millisecondsSinceEpoch,
      value.updatedAt.millisecondsSinceEpoch,
    ],
  );

  Future<void> _persistEntity(
    String id,
    String workspace,
    SyncEntityType type,
    int version,
    Map<String, dynamic> payload,
    bool archived,
    DateTime created,
    DateTime updated,
  ) => _db.customStatement(
    '''
    INSERT INTO entities(id,workspace_id,entity_type,payload,version,archived,created_at,updated_at)
    VALUES(?,?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET payload=excluded.payload,
      version=excluded.version,archived=excluded.archived,updated_at=excluded.updated_at
    WHERE entities.workspace_id=excluded.workspace_id AND entities.entity_type=excluded.entity_type
  ''',
    [
      id,
      workspace,
      type.name,
      jsonEncode(payload),
      version,
      archived ? 1 : 0,
      created.millisecondsSinceEpoch,
      updated.millisecondsSinceEpoch,
    ],
  );

  Future<void> _persistDocument(DocumentRecord model) async {
    final payload = model.toJson();
    await _persistEntity(
      model.id,
      model.workspaceId,
      SyncEntityType.document,
      model.version,
      payload,
      model.archived,
      model.createdAt,
      model.updatedAt,
    );
    await _db.customStatement(
      'INSERT INTO document_history(entity_id,version,payload) VALUES(?,?,?)',
      [model.id, model.version, jsonEncode(payload)],
    );
  }

  Future<void> _enqueue(
    String workspaceId,
    String id,
    SyncEntityType type,
    int base,
    Map<String, dynamic> payload,
  ) async {
    final encoded = jsonEncode(payload);
    if (utf8.encode(encoded).length > 95 * 1024) {
      throw ArgumentError(
        'This item exceeds the size allowed for synchronization.',
      );
    }
    await _db.customStatement(
      '''
    INSERT INTO sync_operations(id,workspace_id,entity_id,entity_type,operation_type,base_version,payload,status,created_at)
    VALUES(?,?,?,?,?,?,?,?,?)
  ''',
      [
        _uuid.v4(),
        workspaceId,
        id,
        type.name,
        base == 0 ? 'create' : 'update',
        base,
        encoded,
        'pending',
        _now.millisecondsSinceEpoch,
      ],
    );
  }

  static void _checkVersion(String id, int expected, int actual) {
    if (expected != actual) throw LocalVersionConflict(id, expected, actual);
  }

  static String _cleanName(String raw, {int limit = 200}) {
    final value = raw.trim();
    if (value.isEmpty || value.length > limit) {
      throw ArgumentError('Enter a name of 1–$limit characters.');
    }
    return value;
  }

  static String _text(String value, int limit) {
    if (value.length > limit) {
      throw ArgumentError('Text cannot exceed $limit characters.');
    }
    return value;
  }

  static DateTime _time(QueryRow row, String key) =>
      DateTime.fromMillisecondsSinceEpoch(row.read<int>(key), isUtc: true);
  static Map<String, dynamic> _json(String value) =>
      Map<String, dynamic>.from(jsonDecode(value) as Map);

  static Workspace _workspace(QueryRow row) => Workspace(
    id: row.read<String>('id'),
    name: row.read<String>('name'),
    description: row.read<String>('description'),
    role: row.read<String>('role'),
    version: row.read<int>('version'),
    archived: row.read<int>('archived') == 1,
    createdAt: _time(row, 'created_at'),
    updatedAt: _time(row, 'updated_at'),
  );

  static TaskRecord _task(QueryRow row) => TaskRecord.fromJson(
    row.read<String>('id'),
    row.read<String>('workspace_id'),
    _json(row.read<String>('payload')),
    row.read<int>('version'),
    _time(row, 'created_at'),
  );

  static DocumentRecord _document(QueryRow row) => DocumentRecord.fromJson(
    row.read<String>('id'),
    row.read<String>('workspace_id'),
    _json(row.read<String>('payload')),
    row.read<int>('version'),
    _time(row, 'created_at'),
  );

  Stream<List<SyncOperation>> watchSyncOperations() => _watch(() async {
    await initialize();
    final rows = await _query('SELECT * FROM sync_operations ORDER BY seq');
    return rows.map(_operation).toList(growable: false);
  });

  Future<SyncOperation?> takeNextSyncOperation({
    String? workspaceId,
  }) => _write(() async {
    final row = (await _query(
      '''
      SELECT o.* FROM sync_operations o
      WHERE (o.status='pending' OR (o.status='failed' AND o.next_attempt_at IS NOT NULL AND o.next_attempt_at<=?))
      ${workspaceId == null ? '' : 'AND o.workspace_id=?'}
      AND NOT EXISTS (
        SELECT 1 FROM sync_operations earlier WHERE earlier.entity_id=o.entity_id
          AND earlier.entity_type=o.entity_type AND earlier.workspace_id=o.workspace_id AND earlier.seq<o.seq
      )
      AND (o.entity_type='workspace' OR NOT EXISTS (
        SELECT 1 FROM sync_operations ws WHERE ws.workspace_id=o.workspace_id
          AND ws.entity_type='workspace' AND ws.operation_type='create'
      ))
      ORDER BY o.seq LIMIT 1
    ''',
      [
        Variable<int>(_now.millisecondsSinceEpoch),
        if (workspaceId != null) Variable<String>(workspaceId),
      ],
    )).firstOrNull;
    if (row == null) return null;
    final id = row.read<String>('id');
    await _db.customStatement(
      "UPDATE sync_operations SET status='syncing', attempts=attempts+1, next_attempt_at=NULL WHERE id=?",
      [id],
    );
    return _findOperation(id);
  });

  Future<void> markOperationSynced(String operationId) => _write(() async {
    await _db.customStatement(
      "DELETE FROM sync_operations WHERE id=? AND status='syncing'",
      [operationId],
    );
    await _setMetadata('last_successful_sync', _now.toIso8601String());
  });

  Future<void> markOperationFailed(
    String operationId,
    String error, {
    bool autoRetry = true,
  }) => _write(() async {
    final op = await _findOperation(operationId);
    if (op == null || op.status != SyncOperationStatus.syncing) return;
    final wait = Duration(seconds: 1 << op.attempts.clamp(1, 8).toInt());
    await _db.customStatement(
      "UPDATE sync_operations SET status='failed', last_error=?, next_attempt_at=? WHERE id=?",
      [
        _errorText(error),
        autoRetry ? _now.add(wait).millisecondsSinceEpoch : null,
        operationId,
      ],
    );
  });

  Future<void> markOperationConflict(
    String operationId,
    Map<String, dynamic>? remoteChange,
  ) => _write(() async {
    await _stashConflict(
      operationId,
      remoteChange ??
          {'version': 0, 'deleted': true, 'payload': <String, dynamic>{}},
    );
  });

  Future<void> _stashConflict(
    String operationId,
    Map<String, dynamic> change,
  ) => _db.customStatement(
    "UPDATE sync_operations SET status='conflict', next_attempt_at=NULL, last_error=?, remote_change=? WHERE id=?",
    [
      'Another device changed this item. Choose which version to keep.',
      jsonEncode(change),
      operationId,
    ],
  );

  Future<void> retryOperation(String operationId) => _write(() async {
    await _db.customStatement(
      "UPDATE sync_operations SET status='pending', next_attempt_at=NULL, last_error=NULL WHERE id=? AND status='failed'",
      [operationId],
    );
  });

  Future<void> recordSuccessfulSync() => _write(
    () => _setMetadata('last_successful_sync', _now.toIso8601String()),
  );

  Stream<DateTime?> watchLastSuccessfulSync() =>
      _watch(() async => parseDate(await _getMetadata('last_successful_sync')));

  Future<int> syncCursor(String workspaceId) async =>
      int.tryParse(await _getMetadata('cursor:$workspaceId') ?? '') ?? 0;

  Future<void> _setMetadata(String key, String value) => _db.customStatement(
    'INSERT INTO sync_metadata(key,value) VALUES(?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value',
    [key, value],
  );

  Future<String?> _getMetadata(String key) async {
    await initialize();
    return (await _query('SELECT value FROM sync_metadata WHERE key=?', [
      Variable<String>(key),
    ])).firstOrNull?.read<String>('value');
  }

  /// Import a complete authorized workspace listing without overwriting queued local edits.
  /// Membership revocation clears a previously synchronized workspace and its cached data.
  Future<void> reconcileWorkspaces(List<Map<String, dynamic>> incoming) =>
      _write(() async {
        final ids = <String>{};
        for (final data in incoming) {
          final id = data['id'] as String;
          ids.add(id);
          final pending = await _pendingFor(id, id, SyncEntityType.workspace);
          final old = await _findWorkspace(id);
          if (pending != null && old != null) {
            await _persistWorkspace(
              old.copyWith(role: data['role'] as String? ?? old.role),
            );
            continue;
          }
          final now = _now;
          final workspace = Workspace(
            id: id,
            name: data['name'] as String,
            description: data['description'] as String? ?? '',
            role: data['role'] as String? ?? 'viewer',
            archived: data['archived'] == true,
            version: old?.version ?? 1,
            createdAt: parseDate(data['createdAt']) ?? old?.createdAt ?? now,
            updatedAt: parseDate(data['updatedAt']) ?? old?.updatedAt ?? now,
          );
          await _persistWorkspace(workspace);
        }
        for (final old in await listWorkspaces(includeArchived: true)) {
          if (ids.contains(old.id)) continue;
          final queued = await _pendingFor(
            old.id,
            old.id,
            SyncEntityType.workspace,
          );
          if (queued?.operationType == SyncOperationType.create) continue;
          await _db.customStatement('DELETE FROM workspaces WHERE id=?', [
            old.id,
          ]);
          await _db.customStatement('DELETE FROM sync_metadata WHERE key=?', [
            'cursor:${old.id}',
          ]);
        }
      });

  /// Apply changes and the cursor atomically so a restart cannot skip a page.
  Future<void> applyRemotePage(
    String workspaceId,
    List<Map<String, dynamic>> changes,
    int nextCursor,
  ) => _write(() async {
    final existingCursor = await syncCursor(workspaceId);
    if (nextCursor < existingCursor) return;
    for (final change in changes) {
      final type = SyncEntityType.values.byName(change['entityType'] as String);
      if (type == SyncEntityType.workspace) {
        throw const FormatException(
          'Unexpected workspace change in entity feed.',
        );
      }
      final id = change['entityId'] as String;
      final version = change['version'] as int;
      final pending = await _pendingFor(workspaceId, id, type);
      if (pending != null) {
        if (version < ((pending.remoteChange?['version'] as int?) ?? 0)) {
          continue;
        }
        if (pending.attempts > 0 &&
            version == pending.baseVersion + 1 &&
            change['deleted'] != true &&
            _sameJson(change['payload'], pending.payload)) {
          // A lost HTTP acknowledgement can reappear in the cursor feed.
          // Only settle an attempted write with an exactly matching payload.
          await _db.customStatement('DELETE FROM sync_operations WHERE id=?', [
            pending.id,
          ]);
        } else if (version > pending.baseVersion) {
          await _stashConflict(pending.id, change);
        }
        continue;
      }
      final old = await _findEntity(id, type);
      if (old != null && old.read<String>('workspace_id') != workspaceId) {
        continue;
      }
      if (old != null && old.read<int>('version') >= version) continue;
      await _persistRemoteChange(workspaceId, change, old);
    }
    await _setMetadata('cursor:$workspaceId', nextCursor.toString());
    await _setMetadata('last_successful_sync', _now.toIso8601String());
  });

  Future<void> resolveConflict(
    String operationId, {
    required bool keepLocal,
  }) => _write(() async {
    final operation = await _findOperation(operationId);
    if (operation == null || operation.status != SyncOperationStatus.conflict) {
      return;
    }
    final remote = operation.remoteChange;
    if (remote == null || operation.entityType == SyncEntityType.workspace) {
      throw StateError('No comparable remote version is available.');
    }
    final current = await _findEntity(operation.entityId, operation.entityType);
    await _db.customStatement(
      'DELETE FROM sync_operations WHERE workspace_id=? AND entity_id=? AND entity_type=?',
      [operation.workspaceId, operation.entityId, operation.entityType.name],
    );
    if (!keepLocal) {
      await _persistRemoteChange(operation.workspaceId, {
        ...remote,
        'entityId': operation.entityId,
        'entityType': operation.entityType.name,
      }, current);
      return;
    }
    if (current == null) throw StateError('The local record is unavailable.');
    final now = _now;
    final remoteVersion = remote['version'] as int;
    final payload = _json(current.read<String>('payload'))
      ..['updatedAt'] = now.toIso8601String();
    var entityId = operation.entityId;
    var baseVersion = remoteVersion;
    if (remote['deleted'] == true && remoteVersion > 0) {
      // Server tombstones cannot be resurrected. Keep the chosen text/metadata
      // as a new record and retain history under the archived original ID.
      await _persistRemoteChange(operation.workspaceId, {
        ...remote,
        'entityId': operation.entityId,
        'entityType': operation.entityType.name,
      }, current);
      entityId = _uuid.v4();
      baseVersion = 0;
    }
    final version = baseVersion + 1;
    if (operation.entityType == SyncEntityType.document) {
      await _persistDocument(
        DocumentRecord.fromJson(
          entityId,
          operation.workspaceId,
          payload,
          version,
          now,
        ),
      );
    } else {
      final task = TaskRecord.fromJson(
        entityId,
        operation.workspaceId,
        payload,
        version,
        now,
      );
      await _persistEntity(
        task.id,
        task.workspaceId,
        SyncEntityType.task,
        task.version,
        task.toJson(),
        task.archived,
        task.createdAt,
        task.updatedAt,
      );
    }
    await _enqueue(
      operation.workspaceId,
      entityId,
      operation.entityType,
      baseVersion,
      payload,
    );
  });

  Future<void> _persistRemoteChange(
    String workspaceId,
    Map<String, dynamic> change,
    QueryRow? current,
  ) async {
    final id = change['entityId'] as String;
    final version = change['version'] as int;
    final type = SyncEntityType.values.byName(change['entityType'] as String);
    final now = _now;
    final deleted = change['deleted'] == true;
    final payload = Map<String, dynamic>.from(
      change['payload'] as Map? ?? const {},
    );
    if (deleted && current == null) return;
    final values = deleted
        ? (_json(current!.read<String>('payload'))
            ..['archived'] = true
            ..['updatedAt'] = now.toIso8601String())
        : payload;
    if (type == SyncEntityType.document) {
      await _persistDocument(
        DocumentRecord.fromJson(id, workspaceId, values, version, now),
      );
    } else {
      final task = TaskRecord.fromJson(id, workspaceId, values, version, now);
      await _persistEntity(
        task.id,
        workspaceId,
        type,
        task.version,
        task.toJson(),
        task.archived,
        task.createdAt,
        task.updatedAt,
      );
    }
  }

  Future<SyncOperation?> _findOperation(String id) async => (await _query(
    'SELECT * FROM sync_operations WHERE id=?',
    [Variable<String>(id)],
  )).map(_operation).firstOrNull;

  Future<SyncOperation?> _pendingFor(
    String workspace,
    String id,
    SyncEntityType type,
  ) async => (await _query(
    'SELECT * FROM sync_operations WHERE workspace_id=? AND entity_id=? AND entity_type=? ORDER BY seq LIMIT 1',
    [
      Variable<String>(workspace),
      Variable<String>(id),
      Variable<String>(type.name),
    ],
  )).map(_operation).firstOrNull;

  static SyncOperation _operation(QueryRow row) {
    final remote = row.readNullable<String>('remote_change');
    return SyncOperation(
      id: row.read<String>('id'),
      workspaceId: row.read<String>('workspace_id'),
      entityId: row.read<String>('entity_id'),
      entityType: SyncEntityType.values.byName(row.read<String>('entity_type')),
      operationType: SyncOperationType.values.byName(
        row.read<String>('operation_type'),
      ),
      status: SyncOperationStatus.values.byName(row.read<String>('status')),
      baseVersion: row.read<int>('base_version'),
      attempts: row.read<int>('attempts'),
      payload: _json(row.read<String>('payload')),
      createdAt: _time(row, 'created_at'),
      nextAttemptAt: parseDate(row.readNullable<int>('next_attempt_at')),
      lastError: row.readNullable<String>('last_error'),
      remoteChange: remote == null ? null : _json(remote),
    );
  }

  static bool _sameJson(Object? a, Object? b) {
    if (a is Map && b is Map) {
      return a.length == b.length &&
          a.keys.every(
            (key) => b.containsKey(key) && _sameJson(a[key], b[key]),
          );
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_sameJson(a[i], b[i])) return false;
      }
      return true;
    }
    return a == b;
  }

  static String _errorText(String error) =>
      error.length > 200 ? error.substring(0, 200) : error;
}
