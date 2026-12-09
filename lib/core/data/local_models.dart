const _unset = Object();

enum TaskStatus { todo, inProgress, done }

enum TaskPriority { low, medium, high }

enum SyncEntityType { workspace, task, document }

enum SyncOperationType { create, update }

enum SyncOperationStatus { pending, syncing, failed, conflict }

final class LocalVersionConflict implements Exception {
  const LocalVersionConflict(
    this.entityId,
    this.expectedVersion,
    this.actualVersion,
  );
  final String entityId;
  final int expectedVersion;
  final int actualVersion;

  @override
  String toString() =>
      'This item changed from version $expectedVersion to $actualVersion. Reopen it before saving.';
}

final class Workspace {
  const Workspace({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.updatedAt,
    this.description = '',
    this.archived = false,
    this.version = 1,
    this.role = 'owner',
  });
  final String id;
  final String name;
  final String description;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool archived;
  final int version;
  final String role;

  Workspace copyWith({
    String? name,
    String? description,
    bool? archived,
    DateTime? updatedAt,
    int? version,
    String? role,
  }) => Workspace(
    id: id,
    name: name ?? this.name,
    description: description ?? this.description,
    archived: archived ?? this.archived,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    version: version ?? this.version,
    role: role ?? this.role,
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'description': description,
    'archived': archived,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };
}

final class TaskRecord {
  const TaskRecord({
    required this.id,
    required this.workspaceId,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    this.description = '',
    this.status = TaskStatus.todo,
    this.priority = TaskPriority.medium,
    this.dueAt,
    this.archived = false,
    this.version = 1,
  });
  final String id;
  final String workspaceId;
  final String title;
  final String description;
  final TaskStatus status;
  final TaskPriority priority;
  final DateTime? dueAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool archived;
  final int version;

  TaskRecord copyWith({
    String? title,
    String? description,
    TaskStatus? status,
    TaskPriority? priority,
    Object? dueAt = _unset,
    bool? archived,
    DateTime? updatedAt,
    int? version,
  }) => TaskRecord(
    id: id,
    workspaceId: workspaceId,
    title: title ?? this.title,
    description: description ?? this.description,
    status: status ?? this.status,
    priority: priority ?? this.priority,
    dueAt: identical(dueAt, _unset) ? this.dueAt : dueAt as DateTime?,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    archived: archived ?? this.archived,
    version: version ?? this.version,
  );

  Map<String, dynamic> toJson() => {
    'title': title,
    'description': description,
    'status': status.name,
    'priority': priority.name,
    'dueAt': dueAt?.toUtc().toIso8601String(),
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'archived': archived,
  };

  factory TaskRecord.fromJson(
    String id,
    String workspaceId,
    Map<String, dynamic> data,
    int version,
    DateTime fallback,
  ) => TaskRecord(
    id: id,
    workspaceId: workspaceId,
    title: _textOr(data['title'], 'Untitled'),
    description: _textOr(data['description'], ''),
    status: _enumOr(TaskStatus.values, data['status'], TaskStatus.todo),
    priority: _enumOr(
      TaskPriority.values,
      data['priority'],
      TaskPriority.medium,
    ),
    dueAt: parseDate(data['dueAt']),
    createdAt: parseDate(data['createdAt']) ?? fallback,
    updatedAt: parseDate(data['updatedAt']) ?? fallback,
    archived: data['archived'] == true,
    version: version,
  );
}

final class DocumentRecord {
  const DocumentRecord({
    required this.id,
    required this.workspaceId,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    this.content = '',
    this.archived = false,
    this.version = 1,
  });
  final String id;
  final String workspaceId;
  final String title;
  final String content;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool archived;
  final int version;

  DocumentRecord copyWith({
    String? title,
    String? content,
    bool? archived,
    DateTime? updatedAt,
    int? version,
  }) => DocumentRecord(
    id: id,
    workspaceId: workspaceId,
    title: title ?? this.title,
    content: content ?? this.content,
    archived: archived ?? this.archived,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    version: version ?? this.version,
  );

  Map<String, dynamic> toJson() => {
    'title': title,
    'content': content,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'archived': archived,
  };

  factory DocumentRecord.fromJson(
    String id,
    String workspaceId,
    Map<String, dynamic> data,
    int version,
    DateTime fallback,
  ) => DocumentRecord(
    id: id,
    workspaceId: workspaceId,
    title: _textOr(data['title'], 'Untitled'),
    content: _textOr(data['content'], ''),
    createdAt: parseDate(data['createdAt']) ?? fallback,
    updatedAt: parseDate(data['updatedAt']) ?? fallback,
    archived: data['archived'] == true,
    version: version,
  );
}

String _textOr(Object? value, String fallback) =>
    value is String ? value : fallback;
T _enumOr<T extends Enum>(List<T> values, Object? name, T fallback) =>
    values.where((value) => value.name == name).firstOrNull ?? fallback;

DateTime? parseDate(Object? value) => switch (value) {
  String iso => DateTime.tryParse(iso)?.toUtc(),
  int milliseconds => DateTime.fromMillisecondsSinceEpoch(
    milliseconds,
    isUtc: true,
  ),
  _ => null,
};

final class SyncOperation {
  const SyncOperation({
    required this.id,
    required this.workspaceId,
    required this.entityId,
    required this.entityType,
    required this.operationType,
    required this.payload,
    required this.baseVersion,
    required this.status,
    required this.attempts,
    required this.createdAt,
    this.lastError,
    this.nextAttemptAt,
    this.remoteChange,
  });
  final String id;
  final String workspaceId;
  final String entityId;
  final SyncEntityType entityType;
  final SyncOperationType operationType;
  final Map<String, dynamic> payload;
  final int baseVersion;
  final SyncOperationStatus status;
  final int attempts;
  final String? lastError;
  final DateTime createdAt;
  final DateTime? nextAttemptAt;
  final Map<String, dynamic>? remoteChange;
}
