import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:syncspace/core/data/local_repository.dart';

void main() {
  test(
    'workspace creation, reactive tasks, and attempted queue survive restart',
    () async {
      final temporary = await Directory.systemTemp.createTemp('syncspace-db-');
      addTearDown(() => temporary.delete(recursive: true));
      final path = '${temporary.path}/test.sqlite';
      final first = LocalRepository.open(path);
      await first.initialize();
      final workspace = await first.createWorkspace('Offline workspace');
      final initial = first
          .watchTasks(workspaceId: workspace.id)
          .firstWhere((tasks) => tasks.isNotEmpty);
      final created = await first.createTask(
        workspaceId: workspace.id,
        title: 'Keep after restart',
      );
      expect((await initial).single.title, 'Keep after restart');
      final creating = await first.takeNextSyncOperation();
      expect(creating?.entityType, SyncEntityType.workspace);
      expect(creating?.status, SyncOperationStatus.syncing);
      await first.close();

      final second = LocalRepository.open(path);
      addTearDown(second.close);
      await second.initialize();
      expect(
        (await second.watchTasks(workspaceId: workspace.id).first).single.id,
        created.id,
      );
      final retry = await second.takeNextSyncOperation();
      expect(retry?.id, creating?.id);
      expect(retry?.attempts, 2);
      await second.markOperationSynced(retry!.id);
      final taskOperation = await second.takeNextSyncOperation();
      expect(taskOperation?.entityId, created.id);
      expect(taskOperation?.baseVersion, 0);
    },
  );

  test(
    'document edits are compare-and-swap and retain durable history',
    () async {
      final repo = LocalRepository.memory();
      addTearDown(repo.close);
      final workspace = await repo.createWorkspace('Notes');
      final document = await repo.createDocument(
        workspaceId: workspace.id,
        title: 'Draft',
        content: 'First',
      );
      await repo.updateDocument(document.copyWith(content: 'Second'));
      await expectLater(
        repo.updateDocument(document.copyWith(content: 'Stale overwrite')),
        throwsA(isA<LocalVersionConflict>()),
      );
      final history = await repo.watchDocumentHistory(document.id).first;
      expect(history.map((x) => x.content), ['Second', 'First']);
      expect(history.map((x) => x.version), [2, 1]);
      expect(
        (await repo.watchSyncOperations().first)
            .where((op) => op.entityType == SyncEntityType.document)
            .map((op) => op.baseVersion),
        [0, 1],
      );
    },
  );

  test('retry backoff, remote conflict, and explicit local rebase', () async {
    var now = DateTime.utc(2026, 1, 1);
    final repo = LocalRepository.memory(clock: () => now);
    addTearDown(repo.close);
    final workspace = await repo.createWorkspace('Team');
    final workspaceOp = (await repo.takeNextSyncOperation())!;
    await repo.markOperationSynced(workspaceOp.id);
    final task = await repo.createTask(
      workspaceId: workspace.id,
      title: 'Local',
    );
    final first = (await repo.takeNextSyncOperation())!;
    await repo.markOperationFailed(first.id, 'Network unavailable');
    expect(await repo.takeNextSyncOperation(), isNull);
    now = now.add(const Duration(seconds: 15));
    final retry = (await repo.takeNextSyncOperation())!;
    expect(retry.id, first.id);
    expect(retry.attempts, 2);

    await repo.markOperationConflict(first.id, <String, dynamic>{
      'entityType': 'task',
      'entityId': task.id,
      'version': 4,
      'deleted': false,
      'payload': {'title': 'Remote'},
    });
    expect(await repo.takeNextSyncOperation(), isNull);
    expect((await repo.watchTasks().first).single.title, 'Local');
    await repo.resolveConflict(first.id, keepLocal: true);
    final rebased = (await repo.takeNextSyncOperation())!;
    expect(rebased.baseVersion, 4);
    expect(rebased.id, isNot(first.id));
    expect(rebased.payload['title'], 'Local');
  });

  test(
    'identical acknowledged server payload advances cursor without false conflict',
    () async {
      final repo = LocalRepository.memory();
      addTearDown(repo.close);
      final workspace = await repo.createWorkspace('Existing');
      await repo.markOperationSynced((await repo.takeNextSyncOperation())!.id);
      final task = await repo.createTask(
        workspaceId: workspace.id,
        title: 'New',
      );
      final write = (await repo.takeNextSyncOperation())!;
      await repo.markOperationFailed(write.id, 'Acknowledgment lost');
      await repo.applyRemotePage(workspace.id, [
        {
          'entityType': 'task',
          'entityId': task.id,
          'version': 1,
          'deleted': false,
          'payload': write.payload,
        },
      ], 1);
      expect(await repo.syncCursor(workspace.id), 1);
      expect(await repo.watchSyncOperations().first, isEmpty);
    },
  );
}
