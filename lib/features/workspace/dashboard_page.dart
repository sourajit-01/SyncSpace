import 'package:flutter/material.dart';

import '../../core/data/local_repository.dart';
import '../tasks/task_editor.dart';
import '../documents/documents_page.dart';
import 'workspace_search.dart';
import 'workspace_picker.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({
    super.key,
    required this.repository,
    required this.workspaceId,
    required this.onWorkspaceChanged,
    this.displayName,
    this.onOpenTasks,
  });
  final LocalRepository repository;
  final String? workspaceId, displayName;
  final ValueChanged<String?> onWorkspaceChanged;
  final VoidCallback? onOpenTasks;
  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  late Stream<List<TaskRecord>> tasks;
  @override
  void initState() {
    super.initState();
    tasks = widget.repository.watchTasks();
  }

  @override
  void didUpdateWidget(covariant DashboardPage old) {
    super.didUpdateWidget(old);
    if (old.repository != widget.repository) {
      tasks = widget.repository.watchTasks();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final typography = Theme.of(context).textTheme;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final name = widget.displayName?.trim() ?? '';
    final greeting = now.hour < 12
        ? 'Good morning'
        : now.hour < 18
        ? 'Good afternoon'
        : 'Good evening';
    return StreamBuilder<List<TaskRecord>>(
      stream: tasks,
      builder: (context, snapshot) {
        final all = (snapshot.data ?? const <TaskRecord>[])
            .where(
              (t) =>
                  !t.archived &&
                  (widget.workspaceId == null ||
                      t.workspaceId == widget.workspaceId),
            )
            .toList();
        final done = all.where((t) => t.status == TaskStatus.done).length;
        final open = all.where((t) => t.status != TaskStatus.done).toList();
        final overdue = open
            .where((t) => t.dueAt?.toLocal().isBefore(today) ?? false)
            .length;
        final dueToday = open.where((t) {
          final d = t.dueAt?.toLocal();
          return d != null && !d.isBefore(today) && d.isBefore(tomorrow);
        }).length;
        final deadlines = open.where((t) => t.dueAt != null).toList()
          ..sort((a, b) => a.dueAt!.compareTo(b.dueAt!));
        return RefreshIndicator(
          onRefresh: () async {
            if (!mounted) return;
            setState(() {
              tasks = widget.repository.watchTasks();
            });
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1000),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'YOUR WORK, IN SYNC',
                        style: typography.labelSmall?.copyWith(
                          color: colors.primary,
                          letterSpacing: 1.8,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        name.isEmpty ? greeting : '$greeting, $name',
                        style: typography.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: -1,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        MaterialLocalizations.of(context).formatFullDate(now),
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                      const SizedBox(height: 18),
                      WorkspacePicker(
                        repository: widget.repository,
                        workspaceId: widget.workspaceId,
                        onWorkspaceChanged: widget.onWorkspaceChanged,
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF102144), Color(0xFF154697)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: const Color(0xff29558f)),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x261668df),
                              blurRadius: 24,
                              offset: Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'WORKSPACE OVERVIEW',
                                    style: TextStyle(
                                      color: Color(0xFFA5CBFF),
                                      letterSpacing: 1.2,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 7),
                                  Text(
                                    !snapshot.hasData
                                        ? 'Loading your workspace'
                                        : all.isEmpty
                                        ? 'Make room for good work'
                                        : '${open.length} open ${open.length == 1 ? 'task' : 'tasks'}',
                                    style: typography.titleLarge?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  const Text(
                                    'Keep working offline. Changes save here first.',
                                    style: TextStyle(
                                      color: Color(0xFFD8E8FF),
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 9),
                            Container(
                              width: 54,
                              height: 54,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: .14),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: const Icon(
                                Icons.space_dashboard_rounded,
                                color: Colors.white,
                                size: 28,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (widget.workspaceId case final workspaceId?) ...[
                        const SizedBox(height: 14),
                        _WorkspaceShortcuts(
                          repository: widget.repository,
                          workspaceId: workspaceId,
                        ),
                      ],
                      const SizedBox(height: 16),
                      if (snapshot.hasError)
                        _DashboardCard(
                          child: Text(
                            'Could not load tasks. Pull down to try again.',
                            style: TextStyle(color: colors.error),
                          ),
                        )
                      else if (!snapshot.hasData)
                        const LinearProgressIndicator()
                      else ...[
                        Row(
                          children: [
                            Expanded(
                              child: _Stat(
                                label: 'Due today',
                                count: dueToday,
                                icon: Icons.today_outlined,
                                color: colors.primary,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _Stat(
                                label: 'Overdue',
                                count: overdue,
                                icon: Icons.flag_outlined,
                                color: colors.error,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _Stat(
                                label: 'Completed',
                                count: done,
                                icon: Icons.task_alt_rounded,
                                color: colors.tertiary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        _DashboardCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Task progress',
                                      style: typography.titleMedium?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    all.isEmpty
                                        ? 'No tasks'
                                        : '${(done * 100 / all.length).round()}%',
                                    style: TextStyle(
                                      color: colors.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: LinearProgressIndicator(
                                  value: all.isEmpty ? 0 : done / all.length,
                                  minHeight: 8,
                                  semanticsLabel: 'Task completion',
                                ),
                              ),
                              const SizedBox(height: 9),
                              Text(
                                '$done of ${all.length} active tasks completed',
                                style: TextStyle(
                                  color: colors.onSurfaceVariant,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        _DashboardCard(
                          child: _DeadlineWeek(today: today, tasks: deadlines),
                        ),
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Deadlines',
                                style: typography.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (widget.onOpenTasks != null)
                              TextButton(
                                onPressed: widget.onOpenTasks,
                                child: const Text('All tasks'),
                              ),
                          ],
                        ),
                        if (deadlines.isEmpty)
                          _DashboardCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.event_available_outlined,
                                  color: colors.primary,
                                ),
                                const SizedBox(height: 8),
                                const Text('Nothing is due yet.'),
                                const SizedBox(height: 4),
                                Text(
                                  'Add a due date to put a task on your radar.',
                                  style: TextStyle(
                                    color: colors.onSurfaceVariant,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          _DashboardCard(
                            child: Column(
                              children: [
                                for (final t in deadlines.take(4))
                                  ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: Icon(
                                      Icons.schedule_rounded,
                                      color: t.dueAt!.toLocal().isBefore(today)
                                          ? colors.error
                                          : colors.primary,
                                    ),
                                    title: Text(
                                      t.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    subtitle: Text(
                                      MaterialLocalizations.of(
                                        context,
                                      ).formatShortDate(t.dueAt!.toLocal()),
                                    ),
                                    trailing: const Icon(
                                      Icons.chevron_right_rounded,
                                    ),
                                    onTap: () => openTaskEditor(
                                      context,
                                      repository: widget.repository,
                                      workspaceId: widget.workspaceId,
                                      task: t,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                      const SizedBox(height: 16),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: FilledButton.icon(
                          onPressed: () => openTaskEditor(
                            context,
                            repository: widget.repository,
                            workspaceId: widget.workspaceId,
                          ),
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('New task'),
                        ),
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
}

class _WorkspaceShortcuts extends StatelessWidget {
  const _WorkspaceShortcuts({
    required this.repository,
    required this.workspaceId,
  });
  final LocalRepository repository;
  final String workspaceId;

  Widget _action(
    BuildContext context,
    IconData icon,
    String label,
    VoidCallback open,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 5),
          child: Column(
            children: [
              Container(
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                width: 38,
                height: 38,
                child: Icon(icon, size: 20, color: colors.primary),
              ),
              const SizedBox(height: 7),
              Text(
                label,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _action(
            context,
            Icons.add_task_rounded,
            'Quick task',
            () => openTaskEditor(
              context,
              repository: repository,
              workspaceId: workspaceId,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _action(
            context,
            Icons.note_add_outlined,
            'Quick note',
            () => createWorkspaceDocument(context, repository, workspaceId),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _action(
            context,
            Icons.search_rounded,
            'Search',
            () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => WorkspaceSearchPage(
                  repository: repository,
                  workspaceId: workspaceId,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.count,
    required this.icon,
    required this.color,
  });
  final String label;
  final int count;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => _DashboardCard(
    padding: 11,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color, size: 21),
        const SizedBox(height: 6),
        Text(
          '$count',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 11,
          ),
        ),
      ],
    ),
  );
}

class _DashboardCard extends StatelessWidget {
  const _DashboardCard({required this.child, this.padding = 16});
  final Widget child;
  final double padding;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(17),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: EdgeInsets.all(padding), child: child),
    );
  }
}

class _DeadlineWeek extends StatelessWidget {
  const _DeadlineWeek({required this.today, required this.tasks});
  final DateTime today;
  final List<TaskRecord> tasks;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final loc = MaterialLocalizations.of(context);
    final days = List.generate(
      7,
      (i) => DateTime(today.year, today.month, today.day + i),
    );
    final counts = days
        .map(
          (day) => tasks
              .where((t) => DateUtils.isSameDay(t.dueAt?.toLocal(), day))
              .length,
        )
        .toList();
    final total = counts.fold<int>(0, (sum, value) => sum + value);
    final peak = counts.fold<int>(
      1,
      (largest, value) => value > largest ? value : largest,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Next 7 days',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          total == 0
              ? 'No open tasks due this week'
              : '$total open ${total == 1 ? 'deadline' : 'deadlines'} coming up',
          style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (var i = 0; i < days.length; i++)
              Expanded(
                child: Semantics(
                  label:
                      '${loc.formatFullDate(days[i])}: ${counts[i]} tasks due',
                  child: ExcludeSemantics(
                    child: Column(
                      children: [
                        Text(
                          '${counts[i]}',
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Container(
                          height: 36,
                          width: 14,
                          alignment: Alignment.bottomCenter,
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Container(
                            height: counts[i] == 0 ? 0 : counts[i] * 36 / peak,
                            width: 14,
                            decoration: BoxDecoration(
                              color: i == 0 ? colors.tertiary : colors.primary,
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          loc.narrowWeekdays[days[i].weekday % 7],
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
