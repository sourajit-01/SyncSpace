import 'package:flutter/material.dart';

import '../../core/data/local_repository.dart';
import '../workspace/workspace_picker.dart';

String taskStatusLabel(TaskStatus status) => switch (status) {
  TaskStatus.todo => 'To do',
  TaskStatus.inProgress => 'In progress',
  TaskStatus.done => 'Completed',
};

String taskPriorityLabel(TaskPriority value) => switch (value) {
  TaskPriority.low => 'Low',
  TaskPriority.medium => 'Medium',
  TaskPriority.high => 'High',
};

Future<void> openTaskEditor(
  BuildContext context, {
  required LocalRepository repository,
  required String? workspaceId,
  TaskRecord? task,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  builder: (_) =>
      _TaskEditor(repository: repository, workspaceId: workspaceId, task: task),
);

class _TaskEditor extends StatefulWidget {
  const _TaskEditor({
    required this.repository,
    required this.workspaceId,
    this.task,
  });
  final LocalRepository repository;
  final String? workspaceId;
  final TaskRecord? task;
  @override
  State<_TaskEditor> createState() => _TaskEditorState();
}

class _TaskEditorState extends State<_TaskEditor> {
  final form = GlobalKey<FormState>();
  late final TextEditingController title, description;
  late final Stream<List<Workspace>> spaces;
  late TaskStatus status;
  late TaskPriority priority;
  DateTime? dueAt;
  String? workspaceId, error;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    final t = widget.task;
    title = TextEditingController(text: t?.title);
    description = TextEditingController(text: t?.description);
    status = t?.status ?? TaskStatus.todo;
    priority = t?.priority ?? TaskPriority.medium;
    dueAt = t?.dueAt?.toLocal();
    workspaceId = t?.workspaceId ?? widget.workspaceId;
    spaces = widget.repository.watchWorkspaces();
  }

  @override
  void dispose() {
    title.dispose();
    description.dispose();
    super.dispose();
  }

  Future<void> submit(List<Workspace> workspaces) async {
    if (saving || !form.currentState!.validate()) return;
    final target = workspaces.any((w) => w.id == workspaceId)
        ? workspaceId
        : workspaces.length == 1
        ? workspaces.single.id
        : null;
    if (target == null && widget.task == null) {
      setState(() => error = 'Choose or create a workspace first.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final task = widget.task;
      if (task == null) {
        await widget.repository.createTask(
          workspaceId: target!,
          title: title.text.trim(),
          description: description.text.trim(),
          status: status,
          priority: priority,
          dueAt: dueAt,
        );
      } else {
        await widget.repository.updateTask(
          task.copyWith(
            title: title.text.trim(),
            description: description.text.trim(),
            status: status,
            priority: priority,
            dueAt: dueAt,
          ),
        );
      }
      if (mounted) Navigator.pop(context);
    } catch (issue) {
      if (mounted) {
        setState(() {
          saving = false;
          error = issue is LocalVersionConflict
              ? 'This task changed. Copy your edits, then reopen it before saving.'
              : 'Could not save your task. Your text has been kept.';
        });
      }
    }
  }

  Future<void> chooseDate() async {
    final today = DateTime.now();
    final first = DateTime(today.year - 15);
    final last = DateTime(today.year + 20);
    final previous = dueAt;
    final value = await showDatePicker(
      context: context,
      initialDate:
          previous != null &&
              !previous.isBefore(first) &&
              !previous.isAfter(last)
          ? previous
          : today,
      firstDate: first,
      lastDate: last,
    );
    if (value != null && mounted) {
      setState(
        () => dueAt = DateTime(value.year, value.month, value.day, 23, 59),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context);
    final isEdit = widget.task != null;
    return StreamBuilder<List<Workspace>>(
      stream: spaces,
      builder: (context, snapshot) {
        final workspaces = (snapshot.data ?? const <Workspace>[])
            .where((w) => w.role != 'viewer')
            .toList();
        final selected = workspaces.any((w) => w.id == workspaceId)
            ? workspaceId
            : workspaces.length == 1
            ? workspaces.single.id
            : null;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            24,
            2,
            24,
            MediaQuery.viewInsetsOf(context).bottom + 24,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Form(
                key: form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      isEdit ? 'Edit task' : 'Create a task',
                      style: style.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Changes are saved on this device.',
                      style: style.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 20),
                    if (!isEdit) ...[
                      DropdownButtonFormField<String>(
                        key: ValueKey('task-workspace-$selected'),
                        initialValue: selected,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Workspace',
                          prefixIcon: Icon(Icons.layers_outlined),
                        ),
                        items: workspaces
                            .map(
                              (w) => DropdownMenuItem(
                                value: w.id,
                                child: Text(
                                  w.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: saving
                            ? null
                            : (value) => setState(() => workspaceId = value),
                      ),
                      if (workspaces.isEmpty && snapshot.hasData)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('Create a workspace'),
                            onPressed: () async {
                              final created = await WorkspacePicker.create(
                                context,
                                widget.repository,
                              );
                              if (created != null && mounted) {
                                setState(() => workspaceId = created.id);
                              }
                            },
                          ),
                        ),
                      const SizedBox(height: 16),
                    ],
                    TextFormField(
                      controller: title,
                      autofocus: !isEdit,
                      maxLength: 160,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Task title',
                        hintText: 'What needs to be done?',
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Enter a task title'
                          : null,
                    ),
                    TextFormField(
                      controller: description,
                      minLines: 2,
                      maxLines: 4,
                      maxLength: 2000,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Notes',
                        hintText: 'Add useful context (optional)',
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<TaskStatus>(
                            initialValue: status,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Status',
                            ),
                            items: TaskStatus.values
                                .map(
                                  (v) => DropdownMenuItem(
                                    value: v,
                                    child: Text(
                                      taskStatusLabel(v),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: saving
                                ? null
                                : (v) {
                                    if (v != null) setState(() => status = v);
                                  },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DropdownButtonFormField<TaskPriority>(
                            initialValue: priority,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Priority',
                            ),
                            items: TaskPriority.values
                                .map(
                                  (v) => DropdownMenuItem(
                                    value: v,
                                    child: Text(taskPriorityLabel(v)),
                                  ),
                                )
                                .toList(),
                            onChanged: saving
                                ? null
                                : (v) {
                                    if (v != null) setState(() => priority = v);
                                  },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: saving ? null : chooseDate,
                            icon: const Icon(Icons.event_outlined),
                            label: Text(
                              dueAt == null
                                  ? 'Set due date'
                                  : MaterialLocalizations.of(
                                      context,
                                    ).formatCompactDate(dueAt!),
                            ),
                          ),
                        ),
                        if (dueAt != null)
                          IconButton(
                            tooltip: 'Clear due date',
                            onPressed: saving
                                ? null
                                : () => setState(() => dueAt = null),
                            icon: const Icon(Icons.close_rounded),
                          ),
                      ],
                    ),
                    if (error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        error!,
                        style: TextStyle(color: style.colorScheme.error),
                      ),
                    ],
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: saving ? null : () => submit(workspaces),
                      icon: saving
                          ? const SizedBox(
                              height: 17,
                              width: 17,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check_rounded),
                      label: Text(
                        saving
                            ? 'Saving…'
                            : isEdit
                            ? 'Save changes'
                            : 'Create task',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
