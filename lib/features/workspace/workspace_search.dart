import 'package:flutter/material.dart';

import '../../core/data/local_repository.dart';
import '../documents/documents_page.dart';
import '../tasks/task_editor.dart';

enum SearchKind { all, tasks, notes }

class WorkspaceSearchPage extends StatefulWidget {
  const WorkspaceSearchPage({
    super.key,
    required this.repository,
    required this.workspaceId,
  });

  final LocalRepository repository;
  final String workspaceId;

  @override
  State<WorkspaceSearchPage> createState() => _WorkspaceSearchPageState();
}

class _WorkspaceSearchPageState extends State<WorkspaceSearchPage> {
  late final _tasks = widget.repository.watchTasks(
    workspaceId: widget.workspaceId,
  );
  late final _notes = widget.repository.watchDocuments(
    workspaceId: widget.workspaceId,
  );
  final _query = TextEditingController();
  var _kind = SearchKind.all;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final terms = _query.text.toLowerCase().trim().split(RegExp(r'\s+'));
    bool matches(String title, String body) {
      final searchable = '$title $body'.toLowerCase();
      return terms.every(searchable.contains);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Workspace search')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
            child: TextField(
              controller: _query,
              textInputAction: TextInputAction.search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search_rounded),
                labelText: 'Search tasks and notes',
                suffixIcon: _query.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.clear_rounded),
                        onPressed: () => setState(_query.clear),
                      ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Wrap(
              spacing: 8,
              children: [
                for (final (kind, label) in [
                  (SearchKind.all, 'All'),
                  (SearchKind.tasks, 'Tasks'),
                  (SearchKind.notes, 'Notes'),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: _kind == kind,
                    onSelected: (_) => setState(() => _kind = kind),
                  ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<List<TaskRecord>>(
              stream: _tasks,
              builder: (context, tasks) => StreamBuilder<List<DocumentRecord>>(
                stream: _notes,
                builder: (context, notes) {
                  if (tasks.hasError || notes.hasError) {
                    return const Center(
                      child: Text('Could not open workspace search.'),
                    );
                  }
                  if (!tasks.hasData || !notes.hasData) {
                    return const Center(
                      child: CircularProgressIndicator.adaptive(),
                    );
                  }
                  final cards =
                      <
                          ({
                            String title,
                            String subtitle,
                            IconData icon,
                            DateTime updated,
                            VoidCallback open,
                          })
                        >[
                          if (_kind != SearchKind.notes)
                            for (final task in tasks.data!)
                              if (matches(task.title, task.description))
                                (
                                  title: task.title,
                                  subtitle:
                                      'Task · ${taskStatusLabel(task.status)}',
                                  icon: Icons.check_circle_outline_rounded,
                                  updated: task.updatedAt,
                                  open: () => openTaskEditor(
                                    context,
                                    repository: widget.repository,
                                    workspaceId: task.workspaceId,
                                    task: task,
                                  ),
                                ),
                          if (_kind != SearchKind.tasks)
                            for (final note in notes.data!)
                              if (matches(note.title, note.content))
                                (
                                  title: note.title,
                                  subtitle: 'Markdown note',
                                  icon: Icons.description_outlined,
                                  updated: note.updatedAt,
                                  open: () => openWorkspaceDocument(
                                    context,
                                    widget.repository,
                                    note,
                                  ),
                                ),
                        ]
                        ..sort((a, b) => b.updated.compareTo(a.updated));
                  if (cards.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.search_off_rounded,
                              color: colors.primary,
                              size: 36,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _query.text.trim().isEmpty
                                  ? 'Nothing to search yet'
                                  : 'No matches in this workspace',
                              textAlign: TextAlign.center,
                              style: type.titleMedium,
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  return ListView.builder(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                    itemCount: cards.length,
                    itemBuilder: (context, index) {
                      final card = cards[index];
                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            foregroundColor: colors.primary,
                            backgroundColor: colors.primaryContainer,
                            child: Icon(card.icon, size: 20),
                          ),
                          title: Text(
                            card.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(card.subtitle),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: card.open,
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
