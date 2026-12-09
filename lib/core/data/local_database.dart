import 'package:drift/drift.dart';

/// Drift executor with explicit SQLite DDL and raw statements. The repository
/// emits reactive changes only after successfully committed transactions.
final class LocalDatabase extends GeneratedDatabase {
  LocalDatabase(super.executor);

  @override
  int get schemaVersion => 1;
  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];
  @override
  Iterable<DatabaseSchemaEntity> get allSchemaEntities => const [];

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) async {
      for (final sql in _schema) {
        await customStatement(sql);
      }
    },
    onUpgrade: (migrator, from, to) async {
      throw StateError('Unsupported local schema migration $from → $to.');
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      await customStatement('PRAGMA busy_timeout = 5000');
    },
  );
}

const _schema = <String>[
  """CREATE TABLE workspaces (
    id TEXT PRIMARY KEY NOT NULL,
    name TEXT NOT NULL,
    description TEXT NOT NULL,
    role TEXT NOT NULL,
    version INTEGER NOT NULL CHECK(version > 0),
    archived INTEGER NOT NULL CHECK(archived IN (0,1)),
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL
  )""",
  """CREATE TABLE entities (
    id TEXT PRIMARY KEY NOT NULL,
    workspace_id TEXT NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
    entity_type TEXT NOT NULL CHECK(entity_type IN ('task', 'document')),
    payload TEXT NOT NULL,
    version INTEGER NOT NULL CHECK(version >= 0),
    archived INTEGER NOT NULL CHECK(archived IN (0,1)),
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL
  )""",
  """CREATE TABLE document_history (
    local_seq INTEGER PRIMARY KEY AUTOINCREMENT,
    entity_id TEXT NOT NULL REFERENCES entities(id) ON DELETE CASCADE,
    version INTEGER NOT NULL,
    payload TEXT NOT NULL
  )""",
  """CREATE TABLE sync_operations (
    seq INTEGER PRIMARY KEY AUTOINCREMENT,
    id TEXT UNIQUE NOT NULL,
    workspace_id TEXT NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
    entity_id TEXT NOT NULL,
    entity_type TEXT NOT NULL CHECK(entity_type IN ('workspace', 'task', 'document')),
    operation_type TEXT NOT NULL CHECK(operation_type IN ('create','update')),
    base_version INTEGER NOT NULL CHECK(base_version >= 0),
    payload TEXT NOT NULL,
    status TEXT NOT NULL CHECK(status IN ('pending','syncing','failed','conflict')),
    attempts INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL,
    next_attempt_at INTEGER,
    last_error TEXT,
    remote_change TEXT
  )""",
  'CREATE INDEX entities_workspace_idx ON entities(workspace_id, entity_type, archived, updated_at)',
  'CREATE INDEX document_history_idx ON document_history(entity_id, local_seq)',
  'CREATE INDEX outbox_entity_idx ON sync_operations(workspace_id, entity_type, entity_id, seq)',
  'CREATE INDEX outbox_due_idx ON sync_operations(status, next_attempt_at, seq)',
  """CREATE TABLE sync_metadata (
    key TEXT PRIMARY KEY NOT NULL,
    value TEXT NOT NULL
  )""",
];
