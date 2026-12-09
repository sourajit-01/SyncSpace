import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/data/local_repository.dart';

const _maxContentLength = 60000;

const _templates = <String, String>{
  'Blank document': '',
  'Meeting notes':
      '# Meeting notes\n\n## Agenda\n- [ ] Add a topic\n\n## Decisions\n\n## Next steps\n- [ ] Assign follow-ups\n',
  'Project brief':
      '# Project brief\n\n## Goal\n\n## Scope\n\n## Milestones\n- [ ] Define the first milestone\n\n## Risks\n',
};

Future<void> openWorkspaceDocument(
  BuildContext context,
  LocalRepository repository,
  DocumentRecord record,
) => Navigator.of(context).push<void>(
  MaterialPageRoute<void>(
    builder: (_) => _DocumentEditor(repository: repository, record: record),
  ),
);

Future<void> createWorkspaceDocument(
  BuildContext context,
  LocalRepository repository,
  String workspaceId,
) async {
  final template = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const ListTile(
            title: Text('Start a new document'),
            subtitle: Text('Choose a template or start from scratch.'),
          ),
          for (final name in _templates.keys)
            ListTile(
              leading: const Icon(Icons.description_outlined),
              title: Text(name),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.pop(context, name),
            ),
        ],
      ),
    ),
  );
  if (!context.mounted || template == null) return;
  try {
    final record = await repository.createDocument(
      workspaceId: workspaceId,
      title: template == 'Blank document' ? 'Untitled document' : template,
      content: _templates[template]!,
    );
    if (context.mounted) {
      await openWorkspaceDocument(context, repository, record);
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not create this document. Please try again.'),
        ),
      );
    }
  }
}

class DocumentsPage extends StatefulWidget {
  const DocumentsPage({
    super.key,
    required this.repository,
    required this.workspaceId,
  });
  final LocalRepository repository;
  final String workspaceId;

  @override
  State<DocumentsPage> createState() => _DocumentsPageState();
}

class _DocumentsPageState extends State<DocumentsPage> {
  late Stream<List<DocumentRecord>> _documents;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didUpdateWidget(covariant DocumentsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.workspaceId != widget.workspaceId ||
        oldWidget.repository != widget.repository) {
      _query = '';
      _listen();
    }
  }

  void _listen() => _documents = widget.repository.watchDocuments(
    workspaceId: widget.workspaceId,
  );

  Future<void> _open(DocumentRecord record) =>
      openWorkspaceDocument(context, widget.repository, record);

  Future<void> _create() =>
      createWorkspaceDocument(context, widget.repository, widget.workspaceId);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return StreamBuilder<List<DocumentRecord>>(
      stream: _documents,
      builder: (context, snapshot) {
        final docs = [...?snapshot.data]
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
        final filtered = docs
            .where(
              (record) =>
                  _query.isEmpty ||
                  '${record.title}\n${record.content}'.toLowerCase().contains(
                    _query,
                  ),
            )
            .toList();
        return CustomScrollView(
          key: const PageStorageKey<String>('document-library-scroll'),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 22, 24, 12),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: colors.primary.withValues(alpha: .22),
                        ),
                        gradient: LinearGradient(
                          colors: [
                            colors.primaryContainer,
                            colors.secondaryContainer,
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.auto_stories_rounded,
                            color: colors.onPrimaryContainer,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Documents',
                            style: theme.textTheme.headlineMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: colors.onPrimaryContainer,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            'A shared home for project briefs, meeting notes, and ideas.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onPrimaryContainer,
                            ),
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: _create,
                            icon: const Icon(Icons.add),
                            label: const Text('New document'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    TextField(
                      key: ValueKey(widget.workspaceId),
                      decoration: const InputDecoration(
                        labelText: 'Search documents',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (value) =>
                          setState(() => _query = value.trim().toLowerCase()),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'Recently edited',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (snapshot.hasError)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: Text('Could not read documents.')),
              )
            else if (!snapshot.hasData)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: CircularProgressIndicator()),
              )
            else if (filtered.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _query.isEmpty
                                ? Icons.note_add_outlined
                                : Icons.search_off,
                            size: 34,
                            color: colors.primary,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            _query.isEmpty
                                ? 'No documents yet'
                                : 'No matching documents',
                          ),
                          if (_query.isEmpty)
                            TextButton(
                              onPressed: _create,
                              child: const Text('Create your first document'),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
                sliver: SliverList.builder(
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final record = filtered[index];
                    final lines = record.content
                        .split('\n')
                        .where((line) => line.trim().isNotEmpty);
                    return Card(
                      child: ListTile(
                        onTap: () => _open(record),
                        leading: CircleAvatar(
                          backgroundColor: colors.secondaryContainer,
                          foregroundColor: colors.onSecondaryContainer,
                          child: const Icon(Icons.description_outlined),
                        ),
                        title: Text(
                          record.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          lines.isEmpty
                              ? 'Markdown document'
                              : lines
                                    .take(2)
                                    .join(' ')
                                    .replaceFirst(RegExp(r'^#+\s*'), ''),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: const Icon(Icons.chevron_right),
                      ),
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}

class _DocumentEditor extends StatefulWidget {
  const _DocumentEditor({required this.repository, required this.record});
  final LocalRepository repository;
  final DocumentRecord record;

  @override
  State<_DocumentEditor> createState() => _DocumentEditorState();
}

class _DocumentEditorState extends State<_DocumentEditor>
    with WidgetsBindingObserver {
  late DocumentRecord _saved = widget.record;
  late final TextEditingController _title = TextEditingController(
    text: _saved.title,
  );
  late final TextEditingController _content = TextEditingController(
    text: _saved.content,
  );
  late final Stream<List<DocumentRecord>> _history = widget.repository
      .watchDocumentHistory(widget.record.id);
  final _bodyFocus = FocusNode();
  Timer? _debounce;
  Future<bool>? _writing;
  bool _preview = false;
  bool _conflict = false;
  bool _closing = false;
  bool _mayClose = false;
  String? _error;

  bool get _dirty =>
      _saved.title != _title.text || _saved.content != _content.text;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive && !_conflict && !_closing) {
      unawaited(_flush());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _debounce?.cancel();
    _title.dispose();
    _content.dispose();
    _bodyFocus.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {
      if (!_conflict) _error = null;
    });
    _debounce?.cancel();
    if (!_conflict) {
      _debounce = Timer(const Duration(milliseconds: 650), _flush);
    }
  }

  Future<bool> _flush() async {
    _debounce?.cancel();
    final active = _writing;
    if (active != null) {
      if (!await active || !mounted) return false;
      return _flush();
    }
    if (_conflict) return false;
    if (!_dirty) return true;
    final title = _title.text.trim();
    final content = _content.text;
    if (title.isEmpty) {
      setState(() => _error = 'Enter a title before closing or saving.');
      return false;
    }
    if (content.length > _maxContentLength) {
      setState(
        () =>
            _error = 'Shorten the document to 60,000 characters before saving.',
      );
      return false;
    }
    final update = _saved.copyWith(title: title, content: content);
    final task = _persist(update);
    setState(() => _writing = task);
    final success = await task;
    if (mounted) {
      setState(() => _writing = null);
      if (success && _dirty) {
        _debounce = Timer(const Duration(milliseconds: 650), _flush);
      }
    }
    return success;
  }

  Future<bool> _persist(DocumentRecord update) async {
    try {
      await widget.repository.updateDocument(update);
      if (!mounted) return false;
      setState(() {
        _saved = update.copyWith(version: update.version + 1);
        if (_title.text.trim() == update.title && _title.text != update.title) {
          _title.value = TextEditingValue(
            text: update.title,
            selection: TextSelection.collapsed(offset: update.title.length),
          );
        }
        _error = null;
      });
      return true;
    } on LocalVersionConflict {
      if (mounted) {
        setState(() {
          _conflict = true;
          _error =
              'This document changed elsewhere. Your draft is still here. Copy it, save it as a separate document, or explicitly discard it.';
        });
      }
      return false;
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Save failed. Your draft is still open; retry or copy your Markdown.',
        );
      }
      return false;
    }
  }

  void _pop() {
    setState(() => _mayClose = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  Future<void> _leave() async {
    if (_closing || _mayClose) return;
    setState(() => _closing = true);
    var saved = await _flush();
    while (saved && mounted && _dirty) {
      saved = await _flush();
    }
    if (!mounted) return;
    if (saved) {
      _pop();
      return;
    }
    final discard = await _confirm(
      'Discard this unsaved draft?',
      'The last saved document will stay unchanged. You can cancel and copy or save your draft separately first.',
      'Discard draft',
    );
    if (!mounted) return;
    if (discard) {
      _pop();
    } else {
      setState(() => _closing = false);
    }
  }

  Future<bool> _confirm(
    String title,
    String description,
    String action,
  ) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(description),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  void _toast(String message) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _copy() async {
    try {
      await Clipboard.setData(ClipboardData(text: _content.text));
      _toast('Markdown copied to clipboard.');
    } catch (_) {
      _toast('Could not write to the clipboard.');
    }
  }

  Future<void> _paste() async {
    try {
      final incoming = await Clipboard.getData(Clipboard.kTextPlain);
      if (!mounted) return;
      final text = incoming?.text;
      if (text == null || text.isEmpty) {
        _toast('No Markdown text on the clipboard.');
        return;
      }
      if (_preview) setState(() => _preview = false);
      _insert('', '', text);
    } catch (_) {
      _toast('Could not read the clipboard.');
    }
  }

  String _copyTitle() {
    final base = _title.text.trim().isEmpty
        ? 'Untitled document'
        : _title.text.trim();
    return '${base.runes.take(87).map(String.fromCharCode).join()} (draft copy)';
  }

  Future<void> _reloadAfterConflict() async {
    if (!await _confirm(
      'Open the latest version?',
      'This discards the unsaved draft in this editor. Copy or save the draft separately first if needed.',
      'Discard and reload',
    )) {
      return;
    }
    if (!mounted) return;
    try {
      final documents = await widget.repository
          .watchDocuments(workspaceId: _saved.workspaceId)
          .first;
      final matching = documents.where((record) => record.id == _saved.id);
      if (matching.isEmpty) {
        _toast(
          'The original is no longer active. You can still copy or save your draft.',
        );
        return;
      }
      if (!mounted) return;
      final latest = matching.first;
      setState(() {
        _saved = latest;
        _title.text = latest.title;
        _content.text = latest.content;
        _conflict = false;
        _error = null;
      });
    } catch (_) {
      _toast('Could not load the latest version. Your draft is still here.');
    }
  }

  Future<void> _saveCopy() async {
    try {
      await widget.repository.createDocument(
        workspaceId: _saved.workspaceId,
        title: _copyTitle(),
        content: _content.text,
      );
      _toast('Draft saved as a new document. The original was not changed.');
    } catch (_) {
      _toast('Could not save a copy. Your draft is still open.');
    }
  }

  Future<void> _archive() async {
    if (!await _confirm(
      'Archive this document?',
      'It will no longer appear in the active document library.',
      'Archive',
    )) {
      return;
    }
    if (!mounted || !await _flush() || !mounted) return;
    try {
      await widget.repository.updateDocument(_saved.copyWith(archived: true));
      if (mounted) _pop();
    } on LocalVersionConflict {
      if (mounted) {
        setState(() {
          _conflict = true;
          _error =
              'This document changed elsewhere. Reload it before trying to archive.';
        });
      }
    } catch (_) {
      _toast('Could not archive the document.');
    }
  }

  void _insert(String prefix, [String suffix = '', String fallback = '']) {
    final value = _content.value;
    final selection = value.selection;
    final validSelection =
        selection.isValid && selection.end <= value.text.length;
    final start = validSelection ? selection.start : value.text.length;
    final end = validSelection ? selection.end : value.text.length;
    final selected = value.text.substring(start, end);
    final fragment =
        prefix + (fallback.isNotEmpty ? fallback : selected) + suffix;
    if (value.text.length - (end - start) + fragment.length >
        _maxContentLength) {
      _toast('Document limit is 60,000 characters.');
      return;
    }
    _content.value = TextEditingValue(
      text: value.text.replaceRange(start, end, fragment),
      selection: TextSelection.collapsed(
        offset: start + fragment.length - suffix.length,
      ),
    );
    _bodyFocus.requestFocus();
    _changed();
  }

  Future<void> _showHistory() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => FractionallySizedBox(
        heightFactor: .70,
        child: SafeArea(
          child: StreamBuilder<List<DocumentRecord>>(
            stream: _history,
            builder: (context, snapshot) {
              final versions = snapshot.data ?? [];
              return ListView(
                padding: const EdgeInsets.fromLTRB(22, 4, 22, 20),
                children: [
                  Text(
                    'Local version history',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Versions saved to this device. Copy a version without replacing the current document.',
                  ),
                  if (snapshot.hasError)
                    const ListTile(
                      title: Text('Could not load version history.'),
                    )
                  else if (snapshot.data == null)
                    const Center(child: CircularProgressIndicator())
                  else if (versions.isEmpty)
                    const ListTile(title: Text('No versions yet.')),
                  for (final version in versions)
                    ListTile(
                      title: Text(
                        'Version ${version.version}: ${version.title}',
                      ),
                      subtitle: Text(
                        MaterialLocalizations.of(
                          context,
                        ).formatMediumDate(version.updatedAt.toLocal()),
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.copy_outlined),
                        tooltip: 'Copy version ${version.version}',
                        onPressed: () async {
                          try {
                            await Clipboard.setData(
                              ClipboardData(text: version.content),
                            );
                            _toast('Version ${version.version} copied.');
                          } catch (_) {
                            _toast('Could not write to the clipboard.');
                          }
                        },
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = _conflict
        ? 'Conflict detected'
        : _error != null
        ? 'Not saved'
        : _writing != null
        ? 'Saving locally…'
        : _dirty
        ? 'Unsaved changes'
        : 'Saved on device';
    return PopScope<void>(
      canPop: _mayClose,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Document editor'),
          leading: BackButton(onPressed: _leave),
          actions: [
            PopupMenuButton<String>(
              tooltip: 'Document actions',
              onSelected: (action) {
                switch (action) {
                  case 'copy':
                    unawaited(_copy());
                    break;
                  case 'paste':
                    unawaited(_paste());
                    break;
                  case 'history':
                    unawaited(_showHistory());
                    break;
                  case 'archive':
                    unawaited(_archive());
                    break;
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'copy', child: Text('Copy Markdown')),
                PopupMenuItem(
                  value: 'paste',
                  child: Text('Import Markdown from clipboard'),
                ),
                PopupMenuItem(
                  value: 'history',
                  child: Text('Local version history'),
                ),
                PopupMenuItem(value: 'archive', child: Text('Archive')),
              ],
            ),
          ],
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 32),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Chip(
                          avatar: Icon(
                            _error == null
                                ? Icons.save_outlined
                                : Icons.info_outline,
                            size: 18,
                          ),
                          label: Text(status),
                        ),
                        Text(
                          'Version ${_saved.version}',
                          style: theme.textTheme.labelMedium,
                        ),
                        TextButton.icon(
                          onPressed: _closing || _conflict || _writing != null
                              ? null
                              : _flush,
                          icon: const Icon(Icons.check),
                          label: const Text('Save now'),
                        ),
                      ],
                    ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          _error!,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ),
                    if (_conflict || (_error != null && _dirty))
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _saveCopy,
                            icon: const Icon(Icons.copy_all_outlined),
                            label: const Text('Save draft as a copy'),
                          ),
                          if (_conflict)
                            TextButton(
                              onPressed: _reloadAfterConflict,
                              child: const Text('Discard draft and reload…'),
                            ),
                        ],
                      ),
                    const SizedBox(height: 12),
                    TextField(
                      enabled: !_closing,
                      controller: _title,
                      decoration: const InputDecoration(
                        labelText: 'Title',
                        counterText: '',
                      ),
                      onChanged: (_) => _changed(),
                      maxLength: 100,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: SegmentedButton<bool>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: false,
                            label: Text('Write'),
                            icon: Icon(Icons.edit_outlined),
                          ),
                          ButtonSegment(
                            value: true,
                            label: Text('Preview'),
                            icon: Icon(Icons.visibility_outlined),
                          ),
                        ],
                        selected: {_preview},
                        onSelectionChanged: (choice) =>
                            setState(() => _preview = choice.first),
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (_preview)
                      _MarkdownPreview(source: _content.text)
                    else ...[
                      Wrap(
                        spacing: 2,
                        children: [
                          IconButton(
                            tooltip: 'Heading',
                            onPressed: () => _insert('## '),
                            icon: const Icon(Icons.title),
                          ),
                          IconButton(
                            tooltip: 'Bold',
                            onPressed: () => _insert('**', '**'),
                            icon: const Icon(Icons.format_bold),
                          ),
                          IconButton(
                            tooltip: 'Italic',
                            onPressed: () => _insert('*', '*'),
                            icon: const Icon(Icons.format_italic),
                          ),
                          IconButton(
                            tooltip: 'Underline',
                            onPressed: () => _insert('<u>', '</u>'),
                            icon: const Icon(Icons.format_underline),
                          ),
                          IconButton(
                            tooltip: 'Bullet list',
                            onPressed: () => _insert('- '),
                            icon: const Icon(Icons.format_list_bulleted),
                          ),
                          IconButton(
                            tooltip: 'Numbered list',
                            onPressed: () => _insert('1. '),
                            icon: const Icon(Icons.format_list_numbered),
                          ),
                          IconButton(
                            tooltip: 'Checklist',
                            onPressed: () => _insert('- [ ] '),
                            icon: const Icon(Icons.checklist),
                          ),
                          IconButton(
                            tooltip: 'Quote',
                            onPressed: () => _insert('> '),
                            icon: const Icon(Icons.format_quote),
                          ),
                          IconButton(
                            tooltip: 'Code block',
                            onPressed: () => _insert('\n```\n', '\n```\n'),
                            icon: const Icon(Icons.code),
                          ),
                          IconButton(
                            tooltip: 'Link',
                            onPressed: () => _insert('[', '](https://)'),
                            icon: const Icon(Icons.link),
                          ),
                          IconButton(
                            tooltip: 'Image reference',
                            onPressed: () => _insert('![', '](https://)'),
                            icon: const Icon(Icons.image_outlined),
                          ),
                        ],
                      ),
                      TextField(
                        enabled: !_closing,
                        controller: _content,
                        focusNode: _bodyFocus,
                        keyboardType: TextInputType.multiline,
                        textAlignVertical: TextAlignVertical.top,
                        minLines: 13,
                        maxLines: null,
                        maxLength: _maxContentLength,
                        decoration: const InputDecoration(
                          labelText: 'Markdown',
                          alignLabelWithHint: true,
                          hintText: 'Start writing…',
                        ),
                        onChanged: (_) => _changed(),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Text(
                      'Local saves are versioned. Sync uses version checks, not live simultaneous editing. Image references are not loaded in preview.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MarkdownPreview extends StatelessWidget {
  const _MarkdownPreview({required this.source});
  final String source;

  static final _heading = RegExp(r'^(#{1,6})\s+(.*)$');
  static final _checked = RegExp(r'^[-*]\s+\[([xX ])\]\s+(.*)$');
  static final _list = RegExp(r'^([-*]|\d+\.)\s+(.*)$');
  static final _inline = RegExp(
    r'(!?\[([^\]]*)\]\(([^)]+)\))|(\*\*([^*]+)\*\*)|(\*([^*]+)\*)|(<u>(.*?)</u>)|(`([^`]+)`)',
  );

  List<InlineSpan> _markup(String line, ColorScheme colors) {
    final spans = <InlineSpan>[];
    var previous = 0;
    for (final match in _inline.allMatches(line)) {
      spans.add(TextSpan(text: line.substring(previous, match.start)));
      if (match.group(1) != null) {
        final target = match.group(3);
        final alt = match.group(2) ?? '';
        final isImage = match.group(1)!.startsWith('!');
        spans.add(
          TextSpan(
            text: isImage
                ? '[Image reference${alt.isEmpty ? '' : ': $alt'}]'
                : '${alt.isEmpty ? 'Link' : alt} ($target)',
            style: TextStyle(
              color: colors.primary,
              decoration: isImage ? null : TextDecoration.underline,
            ),
          ),
        );
      } else if (match.group(5) != null) {
        spans.add(
          TextSpan(
            text: match.group(5),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        );
      } else if (match.group(7) != null) {
        spans.add(
          TextSpan(
            text: match.group(7),
            style: const TextStyle(fontStyle: FontStyle.italic),
          ),
        );
      } else if (match.group(9) != null) {
        spans.add(
          TextSpan(
            text: match.group(9),
            style: const TextStyle(decoration: TextDecoration.underline),
          ),
        );
      } else {
        spans.add(
          TextSpan(
            text: match.group(11),
            style: TextStyle(
              fontFamily: 'monospace',
              backgroundColor: colors.surfaceContainerHighest,
            ),
          ),
        );
      }
      previous = match.end;
    }
    spans.add(TextSpan(text: line.substring(previous)));
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final lines = source.split('\n');
    // Bound preview workload on pasted/generated Markdown while keeping all source editable.
    final shown = lines.take(1200).toList();
    final widgets = <Widget>[];
    var code = false;
    var codeLines = <String>[];
    Widget codeBlock() => Container(
      padding: const EdgeInsets.all(12),
      color: colors.surfaceContainerHighest,
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: SelectableText(
        codeLines.join('\n'),
        style: const TextStyle(fontFamily: 'monospace'),
      ),
    );
    for (final line in shown) {
      if (line.trimLeft().startsWith('```')) {
        if (code) {
          widgets.add(codeBlock());
          codeLines = <String>[];
        }
        code = !code;
        continue;
      }
      if (code) {
        codeLines.add(line);
        continue;
      }
      if (line.isEmpty) {
        widgets.add(const SizedBox(height: 8));
        continue;
      }
      final heading = _heading.firstMatch(line);
      final checked = _checked.firstMatch(line);
      final list = _list.firstMatch(line);
      String? marker;
      String body = line;
      TextStyle? style = theme.textTheme.bodyMedium;
      if (heading != null) {
        body = heading.group(2)!;
        style =
            (heading.group(1)!.length == 1
                    ? theme.textTheme.headlineSmall
                    : theme.textTheme.titleLarge)
                ?.copyWith(fontWeight: FontWeight.w700);
      } else if (checked != null) {
        marker = checked.group(1) == ' ' ? '☐' : '✓';
        body = checked.group(2)!;
      } else if (list != null) {
        marker = list.group(1)!.endsWith('.') ? list.group(1) : '•';
        body = list.group(2)!;
      } else if (line.startsWith('> ')) {
        marker = '▎';
        body = line.substring(2);
        style = style?.copyWith(
          fontStyle: FontStyle.italic,
          color: colors.onSurfaceVariant,
        );
      }
      final paragraph = SelectableText.rich(
        TextSpan(style: style, children: _markup(body, colors)),
      );
      widgets.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: marker == null
              ? paragraph
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 24,
                      child: Text(
                        marker,
                        style: TextStyle(
                          color: colors.primary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Expanded(child: paragraph),
                  ],
                ),
        ),
      );
    }
    if (code) widgets.add(codeBlock());
    if (lines.length > shown.length) {
      widgets.add(
        const Text(
          'Preview truncated. All Markdown remains available in Write.',
        ),
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: source.trim().isEmpty
            ? const Text('Nothing to preview yet.')
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: widgets,
              ),
      ),
    );
  }
}
