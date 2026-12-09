import 'package:flutter/material.dart';

import '../../core/data/local_repository.dart';

class WorkspacePicker extends StatelessWidget {
  const WorkspacePicker({
    super.key,
    required this.repository,
    required this.workspaceId,
    required this.onWorkspaceChanged,
  });
  final LocalRepository repository;
  final String? workspaceId;
  final ValueChanged<String?> onWorkspaceChanged;

  static Future<Workspace?> create(
    BuildContext context,
    LocalRepository repository,
  ) => showDialog<Workspace>(
    context: context,
    builder: (_) => _WorkspaceDialog(repository: repository),
  );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return StreamBuilder<List<Workspace>>(
      stream: repository.watchWorkspaces(),
      builder: (context, snapshot) {
        final spaces = snapshot.data ?? const <Workspace>[];
        final selected = spaces.where((w) => w.id == workspaceId).firstOrNull;
        return Container(
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            border: Border.all(color: colors.outlineVariant),
            borderRadius: BorderRadius.circular(18),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          child: Row(
            children: [
              Container(
                height: 36,
                width: 36,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  Icons.layers_rounded,
                  color: colors.onPrimaryContainer,
                  size: 21,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    isExpanded: true,
                    value: selected?.id,
                    hint: const Text(
                      'Select a workspace',
                      overflow: TextOverflow.ellipsis,
                    ),
                    items: [
                      for (final w in spaces)
                        DropdownMenuItem(
                          value: w.id,
                          child: Text(w.name, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: spaces.isEmpty ? null : onWorkspaceChanged,
                  ),
                ),
              ),
              const SizedBox(width: 5),
              IconButton(
                tooltip: 'Create workspace',
                onPressed: () async {
                  final created = await create(context, repository);
                  if (created != null && context.mounted) {
                    onWorkspaceChanged(created.id);
                  }
                },
                icon: const Icon(Icons.add_rounded),
              ),
              if (selected != null &&
                  (selected.role == 'admin' || selected.role == 'owner'))
                PopupMenuButton<String>(
                  tooltip: 'Workspace settings',
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit workspace')),
                    PopupMenuItem(
                      value: 'archive',
                      child: Text('Archive workspace'),
                    ),
                  ],
                  onSelected: (value) async {
                    if (value == 'edit') {
                      await showDialog<Workspace>(
                        context: context,
                        builder: (_) => _WorkspaceDialog(
                          repository: repository,
                          workspace: selected,
                        ),
                      );
                      return;
                    }
                    final approved = await showDialog<bool>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const Text('Archive workspace?'),
                        content: Text(
                          '“${selected.name}” will no longer appear in active views.',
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
                    if (approved != true || !context.mounted) return;
                    try {
                      await repository.archiveWorkspace(selected.id);
                      if (context.mounted) onWorkspaceChanged(null);
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Could not archive this workspace.'),
                          ),
                        );
                      }
                    }
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}

class _WorkspaceDialog extends StatefulWidget {
  const _WorkspaceDialog({required this.repository, this.workspace});
  final LocalRepository repository;
  final Workspace? workspace;
  @override
  State<_WorkspaceDialog> createState() => _WorkspaceDialogState();
}

class _WorkspaceDialogState extends State<_WorkspaceDialog> {
  late final TextEditingController name, description;
  final form = GlobalKey<FormState>();
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    name = TextEditingController(text: widget.workspace?.name);
    description = TextEditingController(text: widget.workspace?.description);
  }

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final existing = widget.workspace;
      if (existing == null) {
        final result = await widget.repository.createWorkspace(
          name.text.trim(),
          description: description.text.trim(),
        );
        if (mounted) Navigator.pop(context, result);
      } else {
        await widget.repository.updateWorkspace(
          existing.copyWith(
            name: name.text.trim(),
            description: description.text.trim(),
          ),
        );
        if (mounted) Navigator.pop(context);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Could not save this workspace. Try again.';
        });
      }
    }
  }

  @override
  void dispose() {
    name.dispose();
    description.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.workspace == null ? 'New workspace' : 'Edit workspace'),
    content: SingleChildScrollView(
      child: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: name,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              maxLength: 80,
              onFieldSubmitted: (_) => submit(),
              decoration: InputDecoration(
                labelText: 'Workspace name',
                hintText: 'e.g. Product Design',
                errorText: error,
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Enter a workspace name'
                  : null,
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: description,
              maxLength: 240,
              minLines: 1,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
              ),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: busy ? null : submit,
        child: Text(
          busy
              ? 'Saving…'
              : widget.workspace == null
              ? 'Create workspace'
              : 'Save changes',
        ),
      ),
    ],
  );
}
