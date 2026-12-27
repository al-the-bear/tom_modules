/// The journal view (webwork D8 §11.4): a journal's entries grouped by day,
/// each with its title, the first lines of its text, its date and the other
/// journals it is in; paged for journals of thousands of entries; the
/// journal toolbar with quick add (a title and a text in one go); a migrated
/// entry shown read-only and live, with "Migrated to todo", its status and
/// its three actions; an entry of a document that is not loaded shown as
/// such with Open.
///
/// Controlled: the host passes the entries in the journal's order
/// (`tomJournalEntries`) and stores what each act asks for; the rules are
/// `tom_todo_model`'s journal rules.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import '../todo/todo_agent.dart' show tomTodoUiScopeFor;
import '../todo/todo_badges.dart' show tomTodoStatusText;

/// One entry of a journal view.
class TomJournalRow {
  const TomJournalRow({
    required this.key,
    required this.item,
    this.date,
    this.otherJournals = const [],
    this.readOnly = false,
    this.notLoaded = false,
  });

  /// The host's key of the entry.
  final String key;
  final TomItem item;

  /// Its entry date in this journal; null when it has none.
  final DateTime? date;

  /// The names of the other journals it is in.
  final List<String> otherJournals;

  /// Its home is read-only: nothing changes it here.
  final bool readOnly;

  /// Its document is not loaded: shown as such, with Open.
  final bool notLoaded;

  /// Moved to todo: shown read-only with its status.
  bool get migrated => tomIsMigratedEntry(item);
}

/// The first [lines] lines of [text] as plain text: Markdown marks and
/// blank lines dropped.
String tomJournalExcerpt(String? text, {int lines = 2}) {
  if (text == null) return '';
  final kept = <String>[];
  for (final raw in text.split('\n')) {
    final line = raw
        .replaceAll(RegExp(r'^\s{0,3}(#{1,6}\s+|[-*+]\s+|>\s?|\d+\.\s+)'), '')
        .replaceAll(RegExp(r'[*_`~]'), '')
        .replaceAllMapped(RegExp(r'\[([^\]]*)\]\([^)]*\)'), (m) => m[1]!)
        .trim();
    if (line.isEmpty) continue;
    kept.add(line);
    if (kept.length == lines) break;
  }
  return kept.join('\n');
}

String _time(DateTime at) {
  final local = at.toLocal();
  return '${local.hour.toString().padLeft(2, '0')}:'
      '${local.minute.toString().padLeft(2, '0')}';
}

/// A journal's view.
class TomJournalView extends TomStatefulWidget {
  TomJournalView({
    super.key,
    required this.title,
    required this.rows,
    this.description,
    this.pageSize = 50,
    this.onQuickAdd,
    this.onOpen,
    this.onMoveToTodo,
    this.onRemove,
    this.onEditAsTodo,
    this.onOpenAsTodo,
    this.onOpenInTodoView,
    this.onOpenDocument,
  });

  final String title;
  final String? description;

  /// The entries in the journal's order.
  final List<TomJournalRow> rows;

  /// How many entries are drawn before "Show more".
  final int pageSize;

  /// Quick add: a title and a text in one go; null leaves the toolbar's
  /// quick add out (a read-only journal).
  final void Function(String title, String text)? onQuickAdd;

  /// Opens an entry's editor.
  final ValueChanged<TomJournalRow>? onOpen;
  final ValueChanged<TomJournalRow>? onMoveToTodo;
  final ValueChanged<TomJournalRow>? onRemove;
  final ValueChanged<TomJournalRow>? onEditAsTodo;
  final ValueChanged<TomJournalRow>? onOpenAsTodo;
  final ValueChanged<TomJournalRow>? onOpenInTodoView;

  /// Opens the document of an entry that is not loaded.
  final ValueChanged<TomJournalRow>? onOpenDocument;

  @override
  TomScope get constructionScope => tomTodoUiScopeFor(super.constructionScope);

  @override
  State<TomJournalView> createState() => _TomJournalViewState();
}

class _TomJournalViewState extends TomState<TomJournalView> {
  late final TomTexts texts = TomTexts(widget.constructionScope);
  final TextEditingController _title = TextEditingController();
  final TextEditingController _text = TextEditingController();
  late int _shown = widget.pageSize;
  bool _adding = false;

  @override
  void dispose() {
    _title.dispose();
    _text.dispose();
    super.dispose();
  }

  void _add() {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    widget.onQuickAdd?.call(title, _text.text);
    setState(() {
      _title.clear();
      _text.clear();
      _adding = false;
    });
  }

  @override
  Widget buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final rows = widget.rows.take(_shown).toList();
    final groups = <String, List<TomJournalRow>>{};
    for (final row in rows) {
      final day = row.date == null
          ? texts.text('journal.noDateText.label')
          : tomJournalDay(row.date!);
      (groups[day] ??= []).add(row);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.title,
                  key: const Key('tom-journal-title'),
                  style: theme.textTheme.titleLarge,
                ),
              ),
              Text(
                texts.count('journal.countMessage', widget.rows.length),
                key: const Key('tom-journal-count'),
                style: theme.textTheme.bodySmall,
              ),
              if (widget.onQuickAdd != null)
                TomIconButton(
                  key: const Key('tom-journal-new-entry'),
                  tomId: 'journal.newEntryIconButton',
                  icon: const Icon(Icons.edit_note),
                  onPressed: () => setState(() => _adding = !_adding),
                ),
            ],
          ),
        ),
        if (widget.description case final description?
            when description.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(description, style: theme.textTheme.bodySmall),
          ),
        if (_adding && widget.onQuickAdd != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TomTextField(
                  key: const Key('tom-journal-quick-title'),
                  tomId: 'journal.quickTitleField',
                  controller: _title,
                  autofocus: true,
                  onChanged: (_) => setState(() {}),
                ),
                TomTextField(
                  key: const Key('tom-journal-quick-text'),
                  tomId: 'journal.quickTextField',
                  controller: _text,
                  minLines: 2,
                  maxLines: 6,
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TomFilledButton(
                    key: const Key('tom-journal-quick-add'),
                    tomId: 'journal.addEntryButton',
                    onPressed: _title.text.trim().isEmpty ? null : _add,
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: widget.rows.isEmpty
              ? Center(
                  child: TomText(
                    key: const Key('tom-journal-empty'),
                    tomId: 'journal.emptyText',
                  ),
                )
              : ListView(
                  key: const Key('tom-journal-entries'),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  children: [
                    for (final MapEntry(key: day, value: dayRows)
                        in groups.entries) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 12, 4, 2),
                        child: Text(day, style: theme.textTheme.titleSmall),
                      ),
                      for (final row in dayRows) _entry(context, row),
                    ],
                    if (widget.rows.length > _shown)
                      Center(
                        child: TomTextButton(
                          key: const Key('tom-journal-show-more'),
                          tomId: 'journal.showMoreButton',
                          params: {'count': widget.rows.length - _shown},
                          onPressed: () =>
                              setState(() => _shown += widget.pageSize),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _entry(BuildContext context, TomJournalRow row) {
    final theme = Theme.of(context);
    final item = row.item;
    final excerpt = tomJournalExcerpt(item.description);
    final others = row.otherJournals;
    final details = [
      ?(row.date == null ? null : _time(row.date!)),
      if (others.isNotEmpty)
        texts.text(
          'journal.alsoInText.label',
          params: {'journals': others.join(', ')},
        ),
    ].join(' · ');
    final actions = <Widget>[
      if (row.notLoaded) ...[
        TomText(
          key: ValueKey('tom-journal-not-loaded-${row.key}'),
          tomId: 'journal.notLoadedText',
          style: theme.textTheme.bodySmall,
        ),
        if (widget.onOpenDocument != null)
          TomTextButton(
            key: ValueKey('tom-journal-open-document-${row.key}'),
            tomId: 'journal.openDocumentButton',
            onPressed: () => widget.onOpenDocument!(row),
          ),
      ] else if (row.migrated) ...[
        TomText(
          key: ValueKey('tom-journal-migrated-${row.key}'),
          tomId: 'journal.migratedText',
          params: {'status': tomTodoStatusText(texts, item.status)},
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
        if (widget.onRemove != null && !row.readOnly)
          TomTextButton(
            key: ValueKey('tom-journal-remove-${row.key}'),
            tomId: 'journal.removeButton',
            onPressed: () => widget.onRemove!(row),
          ),
        if (widget.onOpenAsTodo != null)
          TomTextButton(
            key: ValueKey('tom-journal-open-as-todo-${row.key}'),
            tomId: 'journal.openAsTodoButton',
            onPressed: () => widget.onOpenAsTodo!(row),
          ),
        if (widget.onOpenInTodoView != null)
          TomTextButton(
            key: ValueKey('tom-journal-open-in-todos-${row.key}'),
            tomId: 'journal.openInTodoViewButton',
            onPressed: () => widget.onOpenInTodoView!(row),
          ),
      ],
    ];
    final menu = row.notLoaded || row.migrated
        ? null
        : TomPopupMenuButton<String>(
            key: ValueKey('tom-journal-menu-${row.key}'),
            tomId: 'journal.entryOptionsSelect',
            icon: const Icon(Icons.more_vert, size: 18),
            onSelected: (choice) => switch (choice) {
              'todo' => widget.onMoveToTodo?.call(row),
              'fields' => widget.onEditAsTodo?.call(row),
              'remove' => widget.onRemove?.call(row),
              _ => null,
            },
            itemBuilder: (_) => [
              if (widget.onMoveToTodo != null && !row.readOnly)
                TomPopupMenuItem(
                  key: ValueKey('tom-journal-move-to-todo-${row.key}'),
                  tomId: 'journal.moveToTodoMenuItem',
                  value: 'todo',
                  scope: widget.constructionScope,
                  child: Text(texts.text('journal.moveToTodoMenuItem.label')),
                ),
              if (widget.onEditAsTodo != null)
                TomPopupMenuItem(
                  key: ValueKey('tom-journal-edit-as-todo-${row.key}'),
                  tomId: 'journal.editAsTodoMenuItem',
                  value: 'fields',
                  scope: widget.constructionScope,
                  child: Text(texts.text('journal.editAsTodoMenuItem.label')),
                ),
              if (widget.onRemove != null && !row.readOnly)
                TomPopupMenuItem(
                  key: ValueKey('tom-journal-remove-menu-${row.key}'),
                  tomId: 'journal.removeMenuItem',
                  value: 'remove',
                  scope: widget.constructionScope,
                  child: Text(texts.text('journal.removeMenuItem.label')),
                ),
            ],
          );
    return InkWell(
      key: ValueKey('tom-journal-entry-${row.key}'),
      onTap: row.notLoaded || row.migrated || widget.onOpen == null
          ? null
          : () => widget.onOpen!(row),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.headline,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: row.notLoaded ? theme.disabledColor : null,
                    ),
                  ),
                  if (excerpt.isNotEmpty)
                    Text(
                      excerpt,
                      key: ValueKey('tom-journal-excerpt-${row.key}'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  if (details.isNotEmpty)
                    Text(
                      details,
                      key: ValueKey('tom-journal-details-${row.key}'),
                      style: theme.textTheme.labelSmall,
                    ),
                  if (actions.isNotEmpty)
                    Wrap(
                      spacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: actions,
                    ),
                ],
              ),
            ),
            ?menu,
          ],
        ),
      ),
    );
  }
}

/// What the entry editor answers: the title, the Markdown text and the
/// entry date.
typedef TomJournalEntryEdit = ({String headline, String? text, DateTime date});

/// Opens the entry editor: the title, the text in a plain Markdown field
/// and the entry date (a date and a time). Answers the edit on Save, null
/// on Cancel; [readOnly] shows it without changing anything.
Future<TomJournalEntryEdit?> showTomJournalEntryEditor(
  BuildContext context, {
  required TomItem item,
  required DateTime date,
  bool readOnly = false,
}) {
  final uiScope = tomTodoUiScopeFor(TomScope.current);
  return showDialog<TomJournalEntryEdit>(
    context: context,
    builder: (context) => uiScope.runInScope(
      () => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 640),
          child: TomJournalEntryEditor(
            item: item,
            date: date,
            readOnly: readOnly,
            onDone: (edit) => Navigator.of(context).pop(edit),
          ),
        ),
      ),
    ),
  );
}

/// The entry editor's form; [onDone] gets the edit, or null on Cancel.
class TomJournalEntryEditor extends TomStatefulWidget {
  TomJournalEntryEditor({
    super.key,
    required this.item,
    required this.date,
    required this.onDone,
    this.readOnly = false,
  });

  final TomItem item;
  final DateTime date;
  final ValueChanged<TomJournalEntryEdit?> onDone;
  final bool readOnly;

  @override
  TomScope get constructionScope => tomTodoUiScopeFor(super.constructionScope);

  @override
  State<TomJournalEntryEditor> createState() => _TomJournalEntryEditorState();
}

class _TomJournalEntryEditorState extends TomState<TomJournalEntryEditor> {
  late final TextEditingController _title = TextEditingController(
    text: widget.item.headline,
  );
  late final TextEditingController _text = TextEditingController(
    text: widget.item.description ?? '',
  );
  late DateTime _date = widget.date.toLocal();

  @override
  void dispose() {
    _title.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final day = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_date),
    );
    if (!mounted) return;
    setState(
      () => _date = DateTime(
        day.year,
        day.month,
        day.day,
        time?.hour ?? _date.hour,
        time?.minute ?? _date.minute,
      ),
    );
  }

  /// Sets the entry date (the date picker's answer).
  void setDate(DateTime date) => setState(() => _date = date);

  @override
  Widget buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final readOnly = widget.readOnly;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
          child: TomText(
            tomId: 'journalEntry.headingText',
            style: theme.textTheme.titleLarge,
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TomTextField(
                  key: const Key('tom-journal-entry-title'),
                  tomId: 'journalEntry.titleField',
                  controller: _title,
                  readOnly: readOnly,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                TomInputChip(
                  key: const Key('tom-journal-entry-date'),
                  tomId: 'journalEntry.dateChip',
                  params: {'day': tomJournalDay(_date), 'time': _time(_date)},
                  avatar: const Icon(Icons.event, size: 18),
                  onPressed: readOnly ? null : _pickDate,
                ),
                const SizedBox(height: 12),
                TomTextField(
                  key: const Key('tom-journal-entry-text'),
                  tomId: 'journalEntry.textField',
                  controller: _text,
                  readOnly: readOnly,
                  minLines: 6,
                  maxLines: 16,
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (readOnly)
                TomTextButton(
                  key: const Key('tom-journal-entry-cancel'),
                  tomId: 'journalEntry.closeButton',
                  onPressed: () => widget.onDone(null),
                )
              else ...[
                TomTextButton(
                  key: const Key('tom-journal-entry-cancel'),
                  tomId: 'common.cancelButton',
                  onPressed: () => widget.onDone(null),
                ),
                const SizedBox(width: 8),
                TomFilledButton(
                  key: const Key('tom-journal-entry-save'),
                  tomId: 'journalEntry.saveButton',
                  onPressed: _title.text.trim().isEmpty
                      ? null
                      : () => widget.onDone((
                          headline: _title.text.trim(),
                          text: _text.text.trim().isEmpty ? null : _text.text,
                          date: _date,
                        )),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
