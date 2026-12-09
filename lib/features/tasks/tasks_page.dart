import 'package:flutter/material.dart';

import '../../core/data/local_repository.dart';
import '../workspace/workspace_picker.dart';
import 'task_editor.dart';

enum _TaskView { list, board, calendar }

enum _Order { due, priority, recent }

class TasksPage extends StatefulWidget {
  const TasksPage({
    super.key,
    required this.repository,
    required this.workspaceId,
    required this.onWorkspaceChanged,
  });
  final LocalRepository repository;
  final String? workspaceId;
  final ValueChanged<String?> onWorkspaceChanged;

  @override
  State<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends State<TasksPage> {
  late Stream<List<TaskRecord>> records;
  final search = TextEditingController();
  _TaskView view = _TaskView.list;
  _Order order = _Order.due;
  TaskPriority? filterPriority;
  bool archived = false;
  late DateTime month, selectedDay;

  @override
  void initState() {
    super.initState();
    records = widget.repository.watchTasks(includeArchived: true);
    final now = DateTime.now();
    month = DateTime(now.year, now.month);
    selectedDay = DateUtils.dateOnly(now);
  }

  @override
  void didUpdateWidget(covariant TasksPage old) {
    super.didUpdateWidget(old);
    if (old.repository != widget.repository) {
      records = widget.repository.watchTasks(includeArchived: true);
    }
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> moveTask(TaskRecord t, TaskStatus destination) async {
    if (t.status == destination || t.archived) return;
    try {
      await widget.repository.updateTask(t.copyWith(status: destination));
    } catch (_) {
      if (mounted) inform('Couldn’t move the task. No change was saved.');
    }
  }

  void inform(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> archiveTask(TaskRecord t) async {
    try {
      if (t.archived) {
        await widget.repository.updateTask(t.copyWith(archived: false));
      } else {
        final result = await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('Archive task?'),
            content: Text(
              '“${t.title}” will move out of your active views. You can restore it from Archived.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Archive'),
              ),
            ],
          ),
        );
        if (result != true || !mounted) return;
        await widget.repository.archiveTask(t.id);
      }
      if (mounted) inform(t.archived ? 'Task restored' : 'Task archived');
    } catch (_) {
      if (mounted) inform('Couldn’t update the task. Try again.');
    }
  }

  void edit(TaskRecord t) {
    openTaskEditor(
      context,
      repository: widget.repository,
      workspaceId: widget.workspaceId,
      task: t,
    );
  }

  int orderTasks(TaskRecord a, TaskRecord b) {
    if (order == _Order.priority) {
      final byPriority = b.priority.index.compareTo(a.priority.index);
      if (byPriority != 0) return byPriority;
    }
    if (order != _Order.recent) {
      final byDue = a.dueAt == null
          ? b.dueAt == null
                ? 0
                : 1
          : b.dueAt == null
          ? -1
          : a.dueAt!.compareTo(b.dueAt!);
      if (byDue != 0) return byDue;
    }
    return b.updatedAt.compareTo(a.updatedAt);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return StreamBuilder<List<TaskRecord>>(
      stream: records,
      builder: (context, snapshot) {
        final query = search.text.trim().toLowerCase();
        final tasks =
            (snapshot.data ?? const <TaskRecord>[])
                .where(
                  (t) =>
                      t.archived == archived &&
                      (widget.workspaceId == null ||
                          t.workspaceId == widget.workspaceId) &&
                      (filterPriority == null ||
                          t.priority == filterPriority) &&
                      (query.isEmpty ||
                          '${t.title} ${t.description}'.toLowerCase().contains(
                            query,
                          )),
                )
                .toList()
              ..sort(orderTasks);
        return RefreshIndicator(
          onRefresh: () async {
            if (mounted) {
              setState(
                () => records = widget.repository.watchTasks(
                  includeArchived: true,
                ),
              );
            }
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1040),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'KEEP WORK MOVING',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colors.primary,
                                    letterSpacing: 1.8,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 7),
                                Text(
                                  'Tasks',
                                  style: theme.textTheme.headlineMedium
                                      ?.copyWith(
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: -1,
                                      ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Organize what’s next.',
                                  style: TextStyle(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          FilledButton.icon(
                            onPressed: () => openTaskEditor(
                              context,
                              repository: widget.repository,
                              workspaceId: widget.workspaceId,
                            ),
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('New task'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      WorkspacePicker(
                        repository: widget.repository,
                        workspaceId: widget.workspaceId,
                        onWorkspaceChanged: widget.onWorkspaceChanged,
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: search,
                        textInputAction: TextInputAction.search,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: 'Find a task',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: search.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Clear search',
                                  icon: const Icon(Icons.close_rounded),
                                  onPressed: () => setState(search.clear),
                                ),
                        ),
                      ),
                      const SizedBox(height: 11),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          FilterChip(
                            selected: archived,
                            label: const Text('Archived'),
                            avatar: const Icon(
                              Icons.archive_outlined,
                              size: 17,
                            ),
                            onSelected: (v) => setState(() {
                              archived = v;
                              if (v) view = _TaskView.list;
                            }),
                          ),
                          PopupMenuButton<_Order>(
                            tooltip: 'Sort tasks',
                            initialValue: order,
                            onSelected: (v) => setState(() => order = v),
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: _Order.due,
                                child: Text('Due date'),
                              ),
                              PopupMenuItem(
                                value: _Order.priority,
                                child: Text('Priority'),
                              ),
                              PopupMenuItem(
                                value: _Order.recent,
                                child: Text('Recently edited'),
                              ),
                            ],
                            child: Chip(
                              avatar: const Icon(Icons.sort_rounded, size: 17),
                              label: Text(switch (order) {
                                _Order.due => 'Due date',
                                _Order.priority => 'Priority',
                                _Order.recent => 'Recent',
                              }),
                            ),
                          ),
                          PopupMenuButton<String>(
                            tooltip: 'Filter priority',
                            initialValue: filterPriority?.name ?? 'all',
                            onSelected: (v) => setState(
                              () => filterPriority = v == 'all'
                                  ? null
                                  : TaskPriority.values.byName(v),
                            ),
                            itemBuilder: (_) => [
                              const PopupMenuItem(
                                value: 'all',
                                child: Text('All priorities'),
                              ),
                              for (final p in TaskPriority.values)
                                PopupMenuItem(
                                  value: p.name,
                                  child: Text(taskPriorityLabel(p)),
                                ),
                            ],
                            child: Chip(
                              avatar: const Icon(Icons.tune_rounded, size: 17),
                              label: Text(
                                filterPriority == null
                                    ? 'Priority'
                                    : '${taskPriorityLabel(filterPriority!)} only',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (!archived) ...[
                        SizedBox(
                          width: double.infinity,
                          child: SegmentedButton<_TaskView>(
                            segments: const [
                              ButtonSegment(
                                value: _TaskView.list,
                                icon: Icon(Icons.view_list_outlined),
                                label: Text('List'),
                              ),
                              ButtonSegment(
                                value: _TaskView.board,
                                icon: Icon(Icons.view_kanban_outlined),
                                label: Text('Board'),
                              ),
                              ButtonSegment(
                                value: _TaskView.calendar,
                                icon: Icon(Icons.calendar_month_outlined),
                                label: Text('Calendar'),
                              ),
                            ],
                            showSelectedIcon: false,
                            selected: {view},
                            onSelectionChanged: (v) =>
                                setState(() => view = v.first),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      if (snapshot.hasError)
                        Text(
                          'Couldn’t load tasks. Pull to refresh.',
                          style: TextStyle(color: colors.error),
                        )
                      else if (!snapshot.hasData)
                        const LinearProgressIndicator()
                      else if (view == _TaskView.board && !archived)
                        _board(tasks)
                      else if (view == _TaskView.calendar && !archived)
                        _calendar(tasks)
                      else
                        _taskList(
                          tasks,
                          emptyTitle: archived
                              ? 'No archived tasks'
                              : 'No matching tasks',
                          emptyCopy: archived
                              ? 'Archived tasks can be restored from here.'
                              : query.isNotEmpty || filterPriority != null
                              ? 'Try clearing your search or priority filter.'
                              : 'Create a task to start planning your work.',
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _card(TaskRecord t, {bool compact = false}) => _TaskCard(
    task: t,
    compact: compact,
    onEdit: () => edit(t),
    onArchive: () => archiveTask(t),
    onMove: (v) => moveTask(t, v),
  );

  Widget _taskList(
    List<TaskRecord> tasks, {
    required String emptyTitle,
    required String emptyCopy,
  }) {
    if (tasks.isEmpty) return _Empty(title: emptyTitle, copy: emptyCopy);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            '${tasks.length} ${tasks.length == 1 ? 'task' : 'tasks'}',
          ),
        ),
        for (final t in tasks)
          Padding(padding: const EdgeInsets.only(bottom: 8), child: _card(t)),
      ],
    );
  }

  Widget _board(List<TaskRecord> tasks) {
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 760;
        final width = wide
            ? (constraints.maxWidth - 24) / 3
            : (constraints.maxWidth - 32).clamp(210.0, 290.0).toDouble();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              wide
                  ? 'Drag a task into another column, or use its menu.'
                  : 'Swipe across columns. Touch and hold to drag, or use the task menu.',
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final status in TaskStatus.values)
                    Padding(
                      padding: EdgeInsets.only(
                        right: status == TaskStatus.values.last ? 0 : 12,
                      ),
                      child: DragTarget<TaskRecord>(
                        onWillAcceptWithDetails: (d) => d.data.status != status,
                        onAcceptWithDetails: (d) => moveTask(d.data, status),
                        builder: (context, targets, _) {
                          final column = tasks
                              .where((t) => t.status == status)
                              .toList();
                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 120),
                            width: width,
                            constraints: const BoxConstraints(minHeight: 160),
                            padding: const EdgeInsets.fromLTRB(10, 11, 10, 10),
                            decoration: BoxDecoration(
                              color: targets.isEmpty
                                  ? colors.surfaceContainerLow
                                  : colors.primaryContainer,
                              border: Border.all(
                                color: targets.isEmpty
                                    ? colors.outlineVariant
                                    : colors.primary,
                              ),
                              borderRadius: BorderRadius.circular(15),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      _statusIcon(status),
                                      size: 17,
                                      color: _statusColor(colors, status),
                                    ),
                                    const SizedBox(width: 7),
                                    Expanded(
                                      child: Text(
                                        taskStatusLabel(status),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      '${column.length}',
                                      style: TextStyle(
                                        color: colors.onSurfaceVariant,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 11),
                                if (column.isEmpty)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 21,
                                    ),
                                    child: Center(
                                      child: Text(
                                        'Drop tasks here',
                                        style: TextStyle(
                                          color: colors.onSurfaceVariant,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  ),
                                for (final t in column)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 7),
                                    child: LongPressDraggable<TaskRecord>(
                                      data: t,
                                      maxSimultaneousDrags: 1,
                                      feedback: Material(
                                        color: Colors.transparent,
                                        child: SizedBox(
                                          width: width - 24,
                                          child: _card(t, compact: true),
                                        ),
                                      ),
                                      childWhenDragging: Opacity(
                                        opacity: .3,
                                        child: _card(t, compact: true),
                                      ),
                                      child: _card(t, compact: true),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _calendar(List<TaskRecord> tasks) {
    final colors = Theme.of(context).colorScheme;
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    final emptyBefore = month.weekday - 1;
    final byDay = <DateTime, List<TaskRecord>>{};
    for (final t in tasks) {
      if (t.dueAt == null) continue;
      final day = DateUtils.dateOnly(t.dueAt!.toLocal());
      byDay.putIfAbsent(day, () => []).add(t);
    }
    final loc = MaterialLocalizations.of(context);
    const week = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Previous month',
                    onPressed: () => setState(() {
                      month = DateTime(month.year, month.month - 1);
                      selectedDay = month;
                    }),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Expanded(
                    child: Center(
                      child: Text(
                        loc.formatMonthYear(month),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Next month',
                    onPressed: () => setState(() {
                      month = DateTime(month.year, month.month + 1);
                      selectedDay = month;
                    }),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
              Row(
                children: [
                  for (final d in week)
                    Expanded(
                      child: Center(
                        child: Text(
                          d,
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              GridView.builder(
                physics: const NeverScrollableScrollPhysics(),
                shrinkWrap: true,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: 2,
                  crossAxisSpacing: 2,
                  mainAxisExtent: 44,
                ),
                itemCount: days + emptyBefore,
                itemBuilder: (context, i) {
                  if (i < emptyBefore) return const SizedBox.shrink();
                  final d = DateTime(
                    month.year,
                    month.month,
                    i - emptyBefore + 1,
                  );
                  final selected = DateUtils.isSameDay(d, selectedDay);
                  final count = byDay[d]?.length ?? 0;
                  return Semantics(
                    label:
                        '${loc.formatFullDate(d)}; $count due ${count == 1 ? 'task' : 'tasks'}',
                    selected: selected,
                    button: true,
                    child: Material(
                      color: selected
                          ? colors.primaryContainer
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => setState(() => selectedDay = d),
                        child: ExcludeSemantics(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                '${d.day}',
                                style: TextStyle(
                                  color: selected
                                      ? colors.onPrimaryContainer
                                      : colors.onSurface,
                                  fontWeight: selected
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                ),
                              ),
                              if (count > 0)
                                Icon(
                                  Icons.circle,
                                  size: 5,
                                  color: colors.primary,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(
          loc.formatFullDate(selectedDay),
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 7),
        _taskList(
          byDay[selectedDay] ?? const [],
          emptyTitle: 'No tasks due',
          emptyCopy: 'Choose another day or set a due date on a task.',
        ),
      ],
    );
  }
}

IconData _statusIcon(TaskStatus status) => switch (status) {
  TaskStatus.todo => Icons.radio_button_unchecked_rounded,
  TaskStatus.inProgress => Icons.timelapse_rounded,
  TaskStatus.done => Icons.task_alt_rounded,
};

Color _statusColor(ColorScheme colors, TaskStatus status) => switch (status) {
  TaskStatus.todo => colors.onSurfaceVariant,
  TaskStatus.inProgress => colors.primary,
  TaskStatus.done => colors.tertiary,
};

enum _TaskAction { edit, toDo, progress, complete, archive }

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.task,
    required this.onEdit,
    required this.onArchive,
    required this.onMove,
    required this.compact,
  });
  final TaskRecord task;
  final VoidCallback onEdit, onArchive;
  final ValueChanged<TaskStatus> onMove;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final statusColor = _statusColor(c, task.status);
    final due = task.dueAt?.toLocal();
    final dueLabel = due == null
        ? null
        : MaterialLocalizations.of(context).formatShortDate(due);
    final priorityColor = switch (task.priority) {
      TaskPriority.low => c.tertiary,
      TaskPriority.medium => c.primary,
      TaskPriority.high => c.error,
    };
    return Material(
      color: c.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: c.outlineVariant),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onEdit,
        child: Padding(
          padding: EdgeInsets.fromLTRB(compact ? 8 : 10, 7, 4, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!compact)
                IconButton(
                  tooltip: task.status == TaskStatus.done
                      ? 'Reopen task'
                      : 'Mark completed',
                  icon: Icon(
                    _statusIcon(task.status),
                    color: statusColor,
                    size: 20,
                  ),
                  onPressed: task.archived
                      ? null
                      : () => onMove(
                          task.status == TaskStatus.done
                              ? TaskStatus.todo
                              : TaskStatus.done,
                        ),
                ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 3),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (task.description.trim().isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          task.description,
                          maxLines: compact ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: c.onSurfaceVariant,
                          ),
                        ),
                      ],
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 7,
                        runSpacing: 4,
                        children: [
                          _Meta(
                            label: taskPriorityLabel(task.priority),
                            color: priorityColor,
                            icon: Icons.flag_outlined,
                          ),
                          if (!compact)
                            _Meta(
                              label: taskStatusLabel(task.status),
                              color: statusColor,
                            ),
                          if (dueLabel != null)
                            _Meta(
                              label: dueLabel,
                              color: c.onSurfaceVariant,
                              icon: Icons.event_outlined,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              PopupMenuButton<_TaskAction>(
                tooltip: 'Actions for ${task.title}',
                onSelected: (v) {
                  switch (v) {
                    case _TaskAction.edit:
                      onEdit();
                    case _TaskAction.toDo:
                      onMove(TaskStatus.todo);
                    case _TaskAction.progress:
                      onMove(TaskStatus.inProgress);
                    case _TaskAction.complete:
                      onMove(TaskStatus.done);
                    case _TaskAction.archive:
                      onArchive();
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: _TaskAction.edit,
                    child: Text('Edit task'),
                  ),
                  if (!task.archived) ...[
                    PopupMenuItem(
                      value: _TaskAction.toDo,
                      enabled: task.status != TaskStatus.todo,
                      child: const Text('Move to To do'),
                    ),
                    PopupMenuItem(
                      value: _TaskAction.progress,
                      enabled: task.status != TaskStatus.inProgress,
                      child: const Text('Move to In progress'),
                    ),
                    PopupMenuItem(
                      value: _TaskAction.complete,
                      enabled: task.status != TaskStatus.done,
                      child: const Text('Move to Completed'),
                    ),
                    const PopupMenuDivider(),
                  ],
                  PopupMenuItem(
                    value: _TaskAction.archive,
                    child: Text(
                      task.archived ? 'Restore task' : 'Archive task',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.label, required this.color, this.icon});
  final String label;
  final Color color;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .09),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 3),
        ],
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.title, required this.copy});
  final String title, copy;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: c.surfaceContainerLow,
        border: Border.all(color: c.outlineVariant),
        borderRadius: BorderRadius.circular(17),
      ),
      child: Column(
        children: [
          Icon(
            Icons.playlist_add_check_circle_outlined,
            color: c.primary,
            size: 28,
          ),
          const SizedBox(height: 7),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 5),
          Text(
            copy,
            textAlign: TextAlign.center,
            style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
