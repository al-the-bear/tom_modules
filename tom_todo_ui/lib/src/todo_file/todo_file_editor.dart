/// The todo-file editor — a `*.todo.yaml` file as a list of todos, edited
/// with [TomTodoRow] and [showTomTodoDetails], with an aggregate over every
/// todo file under a root and the file's YAML source; a board and moving
/// todos to and from other places are the host's to add.
///
/// The editor writes nothing itself: a change is a text edit through the
/// file's session ([TomTodoFileController]), one history entry per gesture,
/// and the host decides where the file is, how it is saved, which schema
/// applies and who the author is ([TomTodoFileEditorHost]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import 'package:tom_file_editors/tom_file_editors.dart';
import 'package:tom_ui_support/tom_ui_support.dart';
import '../todo/todo_agent.dart';
import '../todo/todo_badges.dart';
import '../todo/todo_details.dart';
import '../todo/todo_row.dart';
import 'todo_aggregate.dart';
import 'todo_file_controller.dart';
import 'todo_references.dart';
import 'todo_relocation.dart';
import 'todo_validation.dart';

/// The views of a todo file.
enum TomTodoFileView { list, board, aggregate, source }

/// What the todo-file editor asks of the place it is hosted in: the file's
/// session, name, path, history and notices ([TomFileEditorHost]), the
/// schemas, and the todo file's own needs.
abstract interface class TomTodoFileEditorHost implements TomFileEditorHost {
  /// The schemas the files it opens name.
  TomSchemaCache get schemas;

  /// Checks the file against the schema it names, or the todo model.
  TomTodoFileValidator get validator;

  /// Moves a todo to the file's `-archived` / `-deleted` sibling.
  TomTodoRelocator get relocator;

  /// Today, for date stamps and minted ids.
  DateTime Function() get clock;

  /// Who is editing, as a todo's `completed_by` and a decision's author
  /// record it; null when unknown.
  String? author();

  /// A todo to select and reveal when the editor opens — a link that named
  /// one — taken once; null for none.
  String? takeSelection();

  /// Saves the file through the host's save flow, answering whether it
  /// landed — what a relocation does first when the file has unsaved work.
  Future<bool> save(BuildContext context);

  /// Every todo file under a root, for the aggregate view; null drops the
  /// view.
  TomTodoAggregateSource? get aggregate;

  /// Moving and copying todos to and from other places; null drops the
  /// selection, cut, copy, paste and drag.
  TomTodoFileTransfer? get transfer;

  /// The file as a board, built by the host; null drops the board view.
  Widget Function(BuildContext context, TomTodoFileController controller)?
  get board;
}

/// Moving and copying todos between this file and other places (a host's
/// other todo files, a document's todo lists), as one host does it: its
/// clipboard, its drag payload, its confirmation.
abstract interface class TomTodoFileTransfer {
  /// The selection actions above the list, as the host draws them.
  Widget bar({
    required bool selecting,
    required int selectedCount,
    required VoidCallback onToggleSelecting,
    required VoidCallback? onCut,
    required VoidCallback? onCopy,
    required VoidCallback? onPaste,
  });

  /// Puts [ids] of [controller]'s file on the host's clipboard as a copy.
  Future<void> copy(TomTodoFileController controller, List<String> ids);

  /// Puts [ids] on the clipboard as a move; the editor removes them.
  Future<void> cut(TomTodoFileController controller, List<String> ids);

  /// Lands what the clipboard holds in [controller]'s file after [after],
  /// once the user confirmed it; the todos that landed, or null.
  Future<List<TomItem>?> paste(
    BuildContext context,
    TomTodoFileController controller, {
    String? after,
  });

  /// The handle [ids] are dragged out of the list by; [movedOut] removes them
  /// once a move landed elsewhere.
  Widget dragHandle({
    required TomTodoFileController controller,
    required List<String> ids,
    required String label,
    required VoidCallback movedOut,
  });

  /// The list as a drop target; [landed] reports the todos that landed.
  Widget dropZone({
    required BuildContext context,
    required TomTodoFileController controller,
    required Widget child,
    required String? Function() after,
    required void Function(List<TomItem> todos) landed,
  });
}

/// A todo file's editor.
///
/// Its words and grades are read under the scope it is constructed in (the
/// package's own, [tomTodoUiScope], when that is none): the `todoFile.*`
/// elements, the rows' and the details editor's. A control graded `none` is
/// left out, one below `full` takes no input.
class TomTodoFileEditor extends TomStatefulWidget {
  TomTodoFileEditor({
    super.key,
    required this.host,
    this.readOnly = false,
    this.readOnlyTooltip,
    this.agentOffers,
    this.references,
    this.onControllerChanged,
  });

  final TomTodoFileEditorHost host;

  /// Told of the editor's controller when it makes one, and of null when it
  /// lets it go: a host hands the controller's `store` to its other views of
  /// the file's items, so an edit there is an edit of this session.
  final ValueChanged<TomTodoFileController?>? onControllerChanged;

  /// Where the records of the file's reference entries are read: a pointer
  /// to a todo of another quest is shown as its record (title, status,
  /// description, its quest named), never edited here. Null shows pointers
  /// unresolved.
  final TomTodoReferenceSource? references;

  /// The roles and guideline choices the details editor's *Agent* section
  /// offers, asked for when the editor opens; null offers nothing (both are
  /// typed).
  final Future<TomTodoAgentOffers?> Function()? agentOffers;

  /// The user may only read the file (an authorization that grades the
  /// editor `read`): no field takes input, no todo is added, removed, moved,
  /// archived or has its status changed, and the source takes no edit.
  /// Filtering, expanding the details, selecting, copying and scrolling keep
  /// working; the details open read-only.
  final bool readOnly;

  /// Given with [readOnly], the controls that change the file stay in place
  /// greyed out with this tooltip; without it they are left out.
  final String? readOnlyTooltip;

  /// The scope it was constructed in, or the package's own at the root.
  @override
  TomScope get constructionScope => tomTodoUiScopeFor(super.constructionScope);

  @override
  State<TomTodoFileEditor> createState() => _TodoFileEditorState();
}

class _TodoFileEditorState extends TomState<TomTodoFileEditor> {
  /// The texts outside widgets: history labels, notices, tooltips.
  late final TomTexts texts = TomTexts(widget.constructionScope);

  TomTodoFileController? _controller;
  TomTodoFileView _view = TomTodoFileView.list;
  String? _selected;

  /// whether rows show their selection control, and which are in it.
  bool _selecting = false;
  final Set<String> _selection = {};

  // The list's filters.
  TomTodoStatus? _status;
  bool _hideDone = false;
  final TextEditingController _query = TextEditingController();

  final Map<String, TextEditingController> _titles = {};
  final Map<String, FocusNode> _focus = {};
  final Map<String, GlobalKey> _rowKeys = {};

  /// The file's pointers, resolved for the text in [_refsText].
  TomTodoReferences _refs = TomTodoReferences.empty;
  String? _refsText;
  int _refsRun = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bind();
  }

  @override
  void didUpdateWidget(TomTodoFileEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    _bind();
  }

  /// A controller over the host's session — again when the session changed.
  void _bind() {
    final session = widget.host.session;
    if (_controller?.session != session) {
      if (_controller?.session.beforeSave == _beforeSave) {
        _controller!.session.beforeSave = null;
      }
      _controller?.dispose();
      // Under the editor's scope: the controller words its history labels
      // there.
      _controller = widget.constructionScope.runInScope(
        () => TomTodoFileController(
          session: session,
          absolutePath: widget.host.filePath,
          validator: widget.host.validator,
          relocator: widget.host.relocator,
          clock: widget.host.clock,
          author: widget.host.author,
        ),
      );
      session.beforeSave = _beforeSave;
      _controller!.addListener(_resolveReferences);
      _refsText = null;
      widget.onControllerChanged?.call(_controller);
    }
    _controller!.readOnly = widget.readOnly;
    _resolveReferences();
    final select = widget.host.takeSelection();
    if (select != null) {
      _selected = select;
      _view = TomTodoFileView.list;
      _clearFilters();
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(select));
    }
  }

  @override
  void dispose() {
    final controller = _controller;
    if (controller != null && controller.session.beforeSave == _beforeSave) {
      controller.session.beforeSave = null;
    }
    if (controller != null) widget.onControllerChanged?.call(null);
    controller?.dispose();
    _query.dispose();
    for (final c in _titles.values) {
      c.dispose();
    }
    for (final f in _focus.values) {
      f.dispose();
    }
    super.dispose();
  }

  /// Resolves the file's pointers again when its text changed.
  void _resolveReferences() {
    final controller = _controller;
    final source = widget.references;
    if (controller == null || source == null || controller.file == null) {
      return;
    }
    final text = controller.session.text;
    if (text == _refsText) return;
    _refsText = text;
    final run = ++_refsRun;
    final folders = controller.session.path.split('/');
    unawaited(
      TomTodoReferences.resolve(
        source,
        text: text,
        fileName: controller.fileName,
        fallbackQuest: folders.length > 1 ? folders[folders.length - 2] : null,
      ).then((refs) {
        if (mounted && run == _refsRun) setState(() => _refs = refs);
      }),
    );
  }

  /// The tooltip the locked controls carry, or null when nothing is locked
  /// or the host wants the controls left out.
  String? get _lockedTooltip => widget.readOnly ? widget.readOnlyTooltip : null;

  Widget _locked(Widget child) => _lockedIf(_lockedTooltip, child);

  /// A dialog whose widgets are constructed under the editor's scope.
  Future<T?> _dialog<T>(BuildContext context, WidgetBuilder builder) =>
      showDialog<T>(
        context: context,
        builder: (context) =>
            widget.constructionScope.runInScope(() => builder(context)),
      );

  /// What a finding says: a duplicate id in the package's words, any other
  /// as the validator or the schema worded it.
  String _issueText(TomTodoFileIssue issue) => switch (issue.duplicateOf) {
    final first? => texts.text(
      'todoFile.duplicateIdMessage.text',
      params: {'id': issue.duplicateId, 'number': first + 1},
    ),
    null => issue.message,
  };

  void _clearFilters() {
    _status = null;
    _hideDone = false;
    _query.clear();
  }

  void _reveal(String id) {
    final ctx = _rowKeys[id]?.currentContext;
    if (ctx != null) {
      unawaited(
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 200),
          alignment: 0.3,
        ),
      );
    }
  }

  /// a save is refused while the file is invalid, unless the user
  /// insists after reading what is wrong.
  Future<bool> _beforeSave() async {
    final validation = await _controller?.validateNow();
    if (validation == null || validation.valid || !mounted) return true;
    final ok = await _dialog<bool>(
      context,
      (context) => TomAlertDialog(
        key: const Key('tom-todo-file-invalid'),
        tomId: 'todoFile.invalidDialog',
        content: SizedBox(
          width: 480,
          child: ListView(
            shrinkWrap: true,
            children: [
              if (validation.schemaPath case final schema?)
                TomText(
                  tomId: 'todoFile.schemaRefusesText',
                  params: {'schema': schema},
                )
              else
                TomText(tomId: 'todoFile.modelRefusesText'),
              const SizedBox(height: 8),
              for (final issue in validation.issues.take(20))
                if (issue.index case final index?)
                  TomText(
                    tomId: 'todoFile.todoIssueText',
                    params: {
                      'number': index + 1,
                      'path': issue.path,
                      'issue': _issueText(issue),
                    },
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                else
                  TomText(
                    tomId: 'todoFile.issueText',
                    params: {'issue': _issueText(issue)},
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              if (validation.issues.length > 20)
                TomText(
                  tomId: 'todoFile.moreIssuesText',
                  params: {'count': validation.issues.length - 20},
                ),
            ],
          ),
        ),
        actions: [
          TomTextButton(
            tomId: 'common.cancelButton',
            onPressed: () => Navigator.pop(context, false),
          ),
          TomFilledButton(
            key: const Key('tom-todo-file-save-anyway'),
            tomId: 'todoFile.saveAnywayButton',
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  @override
  Widget buildContent(BuildContext context) {
    final controller = _controller!;
    final scope = widget.constructionScope;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => scope.runInScope(() {
        final file = controller.file;
        // A file the model cannot read opens in its source, below the
        // reason, so it can be repaired here.
        if (file == null) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: TomText(
                  key: const Key('tom-todo-file-unreadable'),
                  tomId: 'todoFile.unreadableText',
                  params: {'reason': controller.parseError},
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: TomTodoFileSource(
                  host: widget.host,
                  readOnly: widget.readOnly,
                ),
              ),
            ],
          );
        }
        return Column(
          key: const Key('tom-todo-file-editor'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _toolbar(context, controller),
            if (_view == TomTodoFileView.list || _view == TomTodoFileView.board)
              _HeaderPanel(
                controller: controller,
                lockedTooltip: _lockedTooltip,
              ),
            if (_view != TomTodoFileView.source)
              _FileIssues(controller: controller),
            const Divider(height: 1),
            Expanded(
              child: switch (_view) {
                TomTodoFileView.list => _list(context, controller, file),
                TomTodoFileView.board =>
                  widget.host.board?.call(context, controller) ??
                      const SizedBox.shrink(),
                TomTodoFileView.aggregate => switch (widget.host.aggregate) {
                  final source? => TomTodoAggregateView(source: source),
                  null => const SizedBox.shrink(),
                },
                TomTodoFileView.source => TomTodoFileSource(
                  host: widget.host,
                  readOnly: widget.readOnly,
                ),
              },
            ),
          ],
        );
      }),
    );
  }

  Widget _toolbar(BuildContext context, TomTodoFileController controller) {
    final validation = controller.validation;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 2),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          TomSegmentedButton<TomTodoFileView>(
            key: const Key('tom-todo-file-view'),
            tomId: 'todoFile.viewSelect',
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: TomTodoFileView.list,
                icon: const Icon(Icons.checklist, size: 16),
                label: TomText(tomId: 'todoFile.listOption'),
              ),
              if (widget.host.board != null)
                ButtonSegment(
                  value: TomTodoFileView.board,
                  icon: const Icon(Icons.view_kanban_outlined, size: 16),
                  label: TomText(tomId: 'todoFile.boardOption'),
                ),
              if (widget.host.aggregate != null)
                ButtonSegment(
                  value: TomTodoFileView.aggregate,
                  icon: const Icon(Icons.folder_copy_outlined, size: 16),
                  label: TomText(tomId: 'todoFile.allFilesOption'),
                ),
              ButtonSegment(
                value: TomTodoFileView.source,
                icon: const Icon(Icons.code, size: 16),
                label: TomText(tomId: 'todoFile.sourceOption'),
              ),
            ],
            selected: {_view},
            onSelectionChanged: (v) => setState(() => _view = v.first),
          ),
          if (_view == TomTodoFileView.list || _view == TomTodoFileView.board)
            _locked(
              TomFilledButton(
                key: const Key('tom-todo-file-add'),
                tomId: 'todoFile.addTodoButton',
                tonal: true,
                onPressed: controller.editable
                    ? () => unawaited(_addTodo(context, controller))
                    : null,
                icon: const Icon(Icons.add, size: 16),
              ),
            ),
          if (validation != null && _view != TomTodoFileView.source)
            Tooltip(
              // The note, when there is one, is the schema cache's.
              message: switch (validation.schemaPath) {
                final schema? => texts.text(
                  'todoFile.checkedAgainstSchemaMessage.text',
                  params: {'schema': schema},
                ),
                null =>
                  validation.note ??
                      texts.text('todoFile.checkedAgainstModelMessage.text'),
              },
              child: Chip(
                key: const Key('tom-todo-file-validity'),
                visualDensity: VisualDensity.compact,
                avatar: Icon(
                  validation.valid
                      ? Icons.check_circle_outline
                      : Icons.error_outline,
                  size: 16,
                  color: validation.valid ? scheme.primary : scheme.error,
                ),
                label: validation.valid
                    ? TomText(tomId: 'todoFile.validText')
                    : Text(
                        texts.count(
                          'todoFile.problemsMessage',
                          validation.issues.length,
                        ),
                      ),
              ),
            ),
          if (controller.session.readOnlyReason != null)
            Text(controller.session.readOnlyReason!),
        ],
      ),
    );
  }

  // ── List ────────────────────────────────────────────────────────────────

  bool get _filtered =>
      _status != null || _hideDone || _query.text.trim().isNotEmpty;

  bool _matches(TomItem todo) {
    if (_status != null && todo.status != _status) return false;
    if (_hideDone && todo.isDone) return false;
    final q = _query.text.trim().toLowerCase();
    if (q.isEmpty) return true;
    return todo.id.toLowerCase().contains(q) ||
        todo.headline.toLowerCase().contains(q) ||
        (todo.description ?? '').toLowerCase().contains(q) ||
        todo.tags.any((t) => t.toLowerCase().contains(q));
  }

  Widget _list(
    BuildContext context,
    TomTodoFileController controller,
    TomTodoFile file,
  ) {
    final entries = [
      for (final e in file.entries)
        if (e.item == null || _matches(_shownItem(e.item!))) e,
    ];
    // A wrap rather than a row: in a pane half a window wide the filters and
    // the transfer bar do not fit one line.
    final filters = Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          SizedBox(
            width: 220,
            child: TomTextField(
              key: const Key('tom-todo-file-search'),
              tomId: 'todoFile.filterSearchField',
              controller: _query,
              decoration: const InputDecoration(
                isDense: true,
                prefixIcon: Icon(Icons.search, size: 18),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          TomDropdownButton<TomTodoStatus?>(
            key: const Key('tom-todo-file-status-filter'),
            tomId: 'todoFile.statusFilterSelect',
            value: _status,
            items: [
              DropdownMenuItem(
                value: null,
                child: TomText(tomId: 'common.anyStatusOption'),
              ),
              for (final s in TomTodoStatus.values)
                DropdownMenuItem(
                  value: s,
                  child: Text(tomTodoStatusText(texts, s)),
                ),
            ],
            onChanged: (v) => setState(() => _status = v),
          ),
          TomFilterChip(
            tomId: 'common.hideDoneChip',
            selected: _hideDone,
            onSelected: (v) => setState(() => _hideDone = v),
          ),
          TomText(
            tomId: 'todoFile.shownCountText',
            params: {'shown': entries.length, 'total': file.entries.length},
            style: Theme.of(context).textTheme.labelSmall,
          ),
          if (widget.host.transfer case final transfer?)
            transfer.bar(
              selecting: _selecting,
              selectedCount: _selection.length,
              onToggleSelecting: () => setState(() {
                _selecting = !_selecting;
                if (!_selecting) _selection.clear();
              }),
              onCut: _selection.isEmpty || !controller.editable
                  ? null
                  : () => unawaited(_cut(controller, _idsFor(file, null))),
              onCopy: _selection.isEmpty
                  ? null
                  : () => unawaited(_copy(controller, _idsFor(file, null))),
              onPaste: controller.editable
                  ? () => unawaited(_paste(context, controller))
                  : null,
            ),
        ],
      ),
    );
    final transfer = widget.host.transfer;
    Widget droppable(Widget child) => !controller.editable || transfer == null
        ? child
        : transfer.dropZone(
            context: context,
            controller: controller,
            child: child,
            after: () => _selected,
            landed: _landed,
          );
    if (file.entries.isEmpty) {
      return Column(
        children: [
          filters,
          Expanded(
            child: droppable(
              Center(child: TomText(tomId: 'todoFile.noTodosText')),
            ),
          ),
        ],
      );
    }
    final reorderable = !_filtered && controller.editable;
    // Locked, the rows keep their handles, greyed out.
    final handles = reorderable || (!_filtered && _lockedTooltip != null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        filters,
        Expanded(
          child: droppable(
            ReorderableListView.builder(
              key: const Key('tom-todo-file-list'),
              buildDefaultDragHandles: false,
              itemCount: entries.length,
              onReorderItem: (from, to) {
                if (!reorderable) return;
                controller.move(entries[from].index, entries[to].index);
              },
              itemBuilder: (context, i) => widget.constructionScope.runInScope(
                () => _row(
                  context,
                  controller,
                  file,
                  entries[i],
                  handles ? i : null,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _row(
    BuildContext context,
    TomTodoFileController controller,
    TomTodoFile file,
    TomTodoFileEntry entry,
    int? index,
  ) {
    final key = _rowKeys.putIfAbsent(entry.id, GlobalKey.new);
    final scheme = Theme.of(context).colorScheme;
    final issues = controller.validation?.forTodo(entry.index) ?? const [];
    final todo = entry.item;
    final Widget body;
    if (todo != null && todo.isPointer) {
      body = _pointerRow(context, todo);
    } else if (todo == null) {
      body = ListTile(
        dense: true,
        leading: Icon(Icons.error_outline, color: scheme.error),
        title: entry.id.isEmpty
            ? TomText(
                tomId: 'todoFile.unnamedTodoText',
                params: {'number': entry.index + 1},
              )
            : Text(entry.id),
        subtitle: TomText(
          tomId: 'todoFile.notEditedText',
          params: {'error': entry.error},
        ),
      );
    } else {
      final title = _titles.putIfAbsent(
        entry.id,
        () => TextEditingController(text: todo.headline),
      );
      final focus = _focus.putIfAbsent(entry.id, FocusNode.new);
      if (!focus.hasFocus && title.text != todo.headline) {
        title.text = todo.headline;
      }
      final editable = controller.editable;
      body = TomTodoRow(
        index: index,
        item: todo,
        readOnly: !editable,
        readOnlyTooltip: _lockedTooltip,
        controller: title,
        focusNode: focus,
        onToggleDone: () => unawaited(controller.toggleDone(entry.index)),
        onCommitTitle: (text) {
          if (text.trim() != todo.headline) {
            unawaited(controller.retitle(entry.index, text));
          }
        },
        onDetails: () => unawaited(_details(context, controller, file, entry)),
        onArchive:
            controller.relocationRefusal(
                  entry.index,
                  TomTodoRelocationKind.archive,
                ) ==
                null
            ? () => unawaited(
                _relocate(
                  context,
                  controller,
                  entry,
                  TomTodoRelocationKind.archive,
                ),
              )
            : null,
        onDelete:
            controller.relocationRefusal(
                  entry.index,
                  TomTodoRelocationKind.delete,
                ) ==
                null
            ? () => unawaited(
                _relocate(
                  context,
                  controller,
                  entry,
                  TomTodoRelocationKind.delete,
                ),
              )
            : null,
        selected: _selecting && widget.host.transfer != null
            ? _selection.contains(entry.id)
            : null,
        onSelectedChanged: (on) => setState(() {
          if (on) {
            _selection.add(entry.id);
          } else {
            _selection.remove(entry.id);
          }
        }),
        // Locked, Cut stays in the menu, greyed out.
        onCut:
            (editable || _lockedTooltip != null) && widget.host.transfer != null
            ? () => unawaited(_cut(controller, _idsFor(file, entry.id)))
            : null,
        onCopy: widget.host.transfer == null
            ? null
            : () => unawaited(_copy(controller, _idsFor(file, entry.id))),
        dragHandle: switch (widget.host.transfer) {
          final transfer? when editable => transfer.dragHandle(
            controller: controller,
            ids: _idsFor(file, entry.id),
            label: _idsFor(file, entry.id).length == 1
                ? todo.headline
                : texts.count(
                    'checklist.dragMessage',
                    _idsFor(file, entry.id).length,
                  ),
            movedOut: () => _movedOut(controller, _idsFor(file, entry.id)),
          ),
          _ => null,
        },
      );
    }
    return Container(
      key: ValueKey('tom-todo-file-row-${entry.id}-${entry.index}'),
      color: _selected == entry.id ? scheme.secondaryContainer : null,
      child: Column(
        key: key,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Text(
                  entry.id,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          body,
          for (final issue in issues)
            Padding(
              padding: const EdgeInsets.fromLTRB(48, 0, 8, 4),
              child: Text(
                '${issue.path.isEmpty ? '' : '${issue.path.substring(1)}: '}'
                '${_issueText(issue)}',
                key: Key('tom-todo-file-issue-${entry.index}'),
                style: TextStyle(color: scheme.error, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  // ── reference entries ──────────────────────────────────────────────────

  /// What the list filters a todo by: a pointer's record when it is
  /// resolved, the todo itself otherwise.
  TomItem _shownItem(TomItem todo) {
    if (!todo.isPointer) return todo;
    final res = _refs.of(todo.id);
    return res != null && res.isResolved && !res.isDeleted
        ? res.record!.item
        : todo;
  }

  /// A reference entry: its record (title, status, description, its quest
  /// named) when it resolves, else the pointer with what the resolver
  /// found. A tap opens the record in its quest where the host can, and
  /// otherwise says where it lives: the pointer is never edited here.
  Widget _pointerRow(BuildContext context, TomItem pointer) {
    final scheme = Theme.of(context).colorScheme;
    final res = _refs.of(pointer.id);
    final (quest, id) = TomTodoResolver.qualify(
      pointer.ref!,
      _refs.quest ?? '',
    );
    void open() => _openRecord(context, quest, id);
    final openButton = TomIconButton(
      key: Key('tom-todo-file-pointer-open-${pointer.id}'),
      tomId: 'todoFile.pointer.openIconButton',
      params: {'quest': quest},
      icon: const Icon(Icons.open_in_new, size: 18),
      onPressed: open,
    );
    if (res != null && res.isResolved && !res.isDeleted) {
      final record = res.record!;
      final item = record.item;
      return ListTile(
        key: Key('tom-todo-file-pointer-${pointer.id}'),
        dense: true,
        leading: TomTodoStatusIcon(status: item.status),
        // The record's title and description are data.
        title: Text(item.headline.isEmpty ? item.id : item.headline),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TomText(
              tomId: 'todoFile.pointer.referenceText',
              params: {
                'quest': record.quest,
                'id': item.id,
                'status': tomTodoStatusText(texts, item.status),
              },
            ),
            if (item.description case final description?
                when description.trim().isNotEmpty)
              Text(
                description.trim(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            for (final finding in res.findings)
              Text(
                _findingText(finding),
                style: TextStyle(color: scheme.tertiary, fontSize: 12),
              ),
          ],
        ),
        trailing: openButton,
        onTap: open,
      );
    }
    final findings = res?.findings ?? const <TomTodoFinding>[];
    return ListTile(
      key: Key('tom-todo-file-pointer-${pointer.id}'),
      dense: true,
      leading: Icon(Icons.link_off, color: scheme.error),
      // The reference is data.
      title: Text(pointer.ref!),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (res == null)
            TomText(
              tomId: 'todoFile.pointer.notResolvedText',
              params: {'ref': pointer.ref},
            ),
          for (final finding in findings)
            Text(
              _findingText(finding),
              key: Key('tom-todo-file-pointer-finding-${pointer.id}'),
              style: TextStyle(color: scheme.error, fontSize: 12),
            ),
        ],
      ),
      trailing: openButton,
      onTap: open,
    );
  }

  /// What the resolver found, in the package's words.
  String _findingText(TomTodoFinding finding) => switch (finding.code) {
    TomTodoFindingCode.refMissing => texts.text(
      'todoFile.pointer.missingMessage.text',
      params: {
        'ref': finding.chain.isEmpty ? finding.todo : finding.chain.last,
      },
    ),
    TomTodoFindingCode.refDeleted => texts.text(
      'todoFile.pointer.deletedMessage.text',
      params: {
        'ref': finding.chain.isEmpty ? finding.todo : finding.chain.last,
      },
    ),
    TomTodoFindingCode.refToRef => texts.text(
      'todoFile.pointer.toPointerMessage.text',
      params: {'ref': finding.chain.length > 1 ? finding.chain[1] : ''},
    ),
    TomTodoFindingCode.refStale => texts.text(
      'todoFile.pointer.renamedMessage.text',
      params: {
        'ref': finding.chain.isEmpty ? finding.todo : finding.chain.last,
      },
    ),
    _ => texts.text(
      'todoFile.pointer.otherMessage.text',
      params: {'finding': finding.message},
    ),
  };

  /// Opens record [id] of [quest] where the host can; otherwise says that
  /// it lives there.
  void _openRecord(BuildContext context, String quest, String id) {
    final open = widget.references?.openRecord;
    if (open != null) {
      open(quest, id);
      return;
    }
    tomShowNotice(
      ScaffoldMessenger.maybeOf(context),
      kind: 'todo-pointer-elsewhere',
      key: const Key('tom-todo-file-pointer-elsewhere'),
      message: texts.text(
        'todoFile.pointer.elsewhereMessage.text',
        params: {'quest': quest, 'id': id},
      ),
    );
  }

  // ── moving and copying, through the host's transfer ────────────────────

  /// The ids a gesture on [id] acts on: the selection when the todo is in
  /// it, the todo alone otherwise; the selection with no todo named.
  List<String> _idsFor(TomTodoFile file, String? id) {
    if (id == null || _selection.contains(id)) {
      return [
        for (final t in file.items)
          if (_selection.contains(t.id)) t.id,
      ];
    }
    return [id];
  }

  Future<void> _copy(TomTodoFileController controller, List<String> ids) async {
    final transfer = widget.host.transfer;
    if (transfer == null || ids.isEmpty) return;
    await transfer.copy(controller, ids);
  }

  Future<void> _cut(TomTodoFileController controller, List<String> ids) async {
    final transfer = widget.host.transfer;
    if (transfer == null || ids.isEmpty || !controller.editable) return;
    await transfer.cut(controller, ids);
    if (!mounted) return;
    controller.removeMany(
      ids.toSet(),
      ids.length == 1
          ? texts.text('history.cutIdMessage.text', params: {'id': ids.single})
          : texts.count('history.cutTodosMessage', ids.length),
    );
    setState(() => _selection.removeAll(ids));
  }

  /// A dragged move landed elsewhere: the todos leave this file.
  void _movedOut(TomTodoFileController controller, List<String> ids) {
    if (!mounted || !controller.editable) return;
    final idSet = ids.toSet();
    controller.removeMany(
      idSet,
      texts.count('history.moveTodosOutMessage', idSet.length),
    );
    setState(() => _selection.removeAll(idSet));
  }

  Future<void> _paste(
    BuildContext context,
    TomTodoFileController controller,
  ) async {
    final transfer = widget.host.transfer;
    if (transfer == null || !controller.editable) return;
    final todos = await transfer.paste(context, controller, after: _selected);
    if (todos != null) _landed(todos);
  }

  /// Todos landed in this file: the last is selected, the filters cleared.
  void _landed(List<TomItem> todos) {
    if (todos.isEmpty || !mounted) return;
    setState(() {
      _selected = todos.last.id;
      _clearFilters();
    });
  }

  Future<void> _details(
    BuildContext context,
    TomTodoFileController controller,
    TomTodoFile file,
    TomTodoFileEntry entry,
  ) async {
    // Read-only, the details are shown to read and copy from.
    final readOnly = !controller.editable;
    final edited = await showTomTodoDetails(
      context,
      scope: widget.constructionScope,
      readOnly: readOnly,
      agentOffers: widget.agentOffers?.call(),
      todo: entry.item!.copy(),
      candidates: [
        for (final other in file.items)
          if (other.id != entry.id)
            TomTodoCandidate(
              id: other.id,
              title: other.headline,
              where: controller.fileName,
            ),
      ],
      author: controller.author(),
    );
    if (edited == null || readOnly || !mounted) return;
    final current = controller.file?.entryFor(entry.id);
    if (current == null) return;
    await controller.write(
      current.index,
      edited,
      texts.text('history.editIdMessage.text', params: {'id': entry.id}),
    );
  }

  Future<void> _relocate(
    BuildContext context,
    TomTodoFileController controller,
    TomTodoFileEntry entry,
    TomTodoRelocationKind kind,
  ) async {
    if (!controller.editable) return;
    final sibling = tomTodoSiblingName(controller.fileName, kind);
    final params = {
      'id': entry.id,
      'sibling': sibling,
      'stamp': kind.stamp,
      'date': TomItem.encodeDate(controller.today),
      'dirty': controller.session.dirty ? true : null,
    };
    final ok = await _dialog<bool>(
      context,
      (context) => switch (kind) {
        TomTodoRelocationKind.archive => TomAlertDialog(
          key: Key('tom-todo-file-confirm-${kind.name}'),
          tomId: 'todoFile.archiveDialog',
          params: {'id': entry.id},
          content: TomText(tomId: 'todoFile.relocateText', params: params),
          actions: [
            TomTextButton(
              tomId: 'common.cancelButton',
              onPressed: () => Navigator.pop(context, false),
            ),
            TomFilledButton(
              key: const Key('tom-todo-file-relocate'),
              tomId: 'todoFile.archiveButton',
              onPressed: () => Navigator.pop(context, true),
            ),
          ],
        ),
        TomTodoRelocationKind.delete => TomAlertDialog(
          key: Key('tom-todo-file-confirm-${kind.name}'),
          tomId: 'todoFile.deleteDialog',
          params: {'id': entry.id},
          content: TomText(tomId: 'todoFile.relocateText', params: params),
          actions: [
            TomTextButton(
              tomId: 'common.cancelButton',
              onPressed: () => Navigator.pop(context, false),
            ),
            TomFilledButton(
              key: const Key('tom-todo-file-relocate'),
              tomId: 'todoFile.deleteButton',
              onPressed: () => Navigator.pop(context, true),
            ),
          ],
        ),
      },
    );
    if (ok != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      if (controller.session.dirty && !await widget.host.save(context)) {
        return;
      }
      final current = controller.file?.entryFor(entry.id);
      if (current == null) return;
      await controller.relocate(current.index, kind);
      tomShowNotice(
        messenger,
        kind: 'todo-relocation',
        message: switch (kind) {
          TomTodoRelocationKind.archive => texts.text(
            'todoFile.archivedMessage.text',
            params: {'id': entry.id, 'sibling': sibling},
          ),
          TomTodoRelocationKind.delete => texts.text(
            'todoFile.deletedMessage.text',
            params: {'id': entry.id, 'sibling': sibling},
          ),
        },
      );
    } on TomTodoRelocationRefused catch (e) {
      // A refusal the package words itself, or the model's own reason.
      tomShowNotice(
        messenger,
        kind: 'todo-relocation',
        message: switch (e.unwritableFile) {
          final file? => texts.text(
            'todoFile.unwritableMessage.text',
            params: {'file': file},
          ),
          null => e.message,
        },
      );
    } on Object catch (e) {
      tomShowNotice(messenger, kind: 'todo-relocation', message: '$e');
    }
  }

  Future<void> _addTodo(
    BuildContext context,
    TomTodoFileController controller,
  ) async {
    if (!controller.editable) return;
    final ids = await controller.folderIds();
    if (!context.mounted) return;
    final todo = await _dialog<TomItem>(
      context,
      (context) => _AddTodoDialog(controller: controller, folderIds: ids),
    );
    if (todo == null || !mounted) return;
    await controller.add(todo);
    setState(() {
      _selected = todo.id;
      _clearFilters();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(todo.id));
  }
}

/// the file-level keys, shown and edited above the list.
class _HeaderPanel extends TomStatelessWidget {
  _HeaderPanel({required this.controller, this.lockedTooltip});

  final TomTodoFileController controller;

  /// The tooltip of the Scope and references button while it is locked.
  final String? lockedTooltip;

  @override
  Widget buildContent(BuildContext context) {
    final header = controller.file!.header;
    final editable = controller.editable;
    final scope = TomScope.current;
    String text(String key) => header[key]?.toString() ?? '';
    Widget field(String key, _FieldBuilder build, {double width = 160}) =>
        SizedBox(
          width: width,
          child: _CommitField(
            key: Key('tom-todo-file-header-$key'),
            value: text(key),
            readOnly: !editable,
            onCommit: (v) =>
                controller.setFileKey(key, v.trim().isEmpty ? null : v.trim()),
            field: build,
          ),
        );
    const dense = InputDecoration(isDense: true);
    final fileScope = header['scope'];
    final references = header['references'];
    final referenceCount = references is List ? references.length : 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.end,
        children: [
          field(
            'quest',
            (controller, focus, submit) => TomTextField(
              tomId: 'todoFile.header.questField',
              controller: controller,
              focusNode: focus,
              readOnly: !editable,
              decoration: dense,
              onSubmitted: submit,
            ),
          ),
          field(
            'author',
            (controller, focus, submit) => TomTextField(
              tomId: 'todoFile.header.authorField',
              controller: controller,
              focusNode: focus,
              readOnly: !editable,
              decoration: dense,
              onSubmitted: submit,
            ),
          ),
          field(
            'created',
            (controller, focus, submit) => TomTextField(
              tomId: 'todoFile.header.createdField',
              controller: controller,
              focusNode: focus,
              readOnly: !editable,
              decoration: dense,
              onSubmitted: submit,
            ),
            width: 110,
          ),
          field(
            'updated',
            (controller, focus, submit) => TomTextField(
              tomId: 'todoFile.header.updatedField',
              controller: controller,
              focusNode: focus,
              readOnly: !editable,
              decoration: dense,
              onSubmitted: submit,
            ),
            width: 110,
          ),
          _lockedIf(
            lockedTooltip,
            TomTextButton(
              key: const Key('tom-todo-file-header-more'),
              tomId: 'todoFile.header.scopeButton',
              params: {
                'scope': fileScope is Map && fileScope.isNotEmpty ? true : null,
                'references': referenceCount > 0 ? referenceCount : null,
              },
              onPressed: editable
                  ? () => unawaited(_editScope(context, controller, scope))
                  : null,
              icon: const Icon(Icons.tune, size: 16),
            ),
          ),
        ],
      ),
    );
  }
}

/// [child] under [tooltip], or bare when there is none.
Widget _lockedIf(String? tooltip, Widget child) =>
    tooltip == null ? child : Tooltip(message: tooltip, child: child);

/// The file's scope and references in one dialog, its widgets and history
/// label under [scope].
Future<void> _editScope(
  BuildContext context,
  TomTodoFileController controller,
  TomScope scope,
) async {
  if (!controller.editable) return;
  final texts = TomTexts(scope);
  final header = controller.file!.header;
  final scopeMap = header['scope'];
  final todoScope = scopeMap is Map
      ? TomTodoScope.fromMap(scopeMap)
      : TomTodoScope();
  final refs = [
    for (final r in (header['references'] as List? ?? const []))
      if (r is Map) TomTodoReference.fromMap(r),
  ];
  final projects = TextEditingController(text: todoScope.projects.join(', '));
  final module = TextEditingController(text: todoScope.module ?? '');
  final area = TextEditingController(text: todoScope.area ?? '');
  final files = TextEditingController(text: todoScope.files.join('\n'));
  final references = TextEditingController(
    text: [
      for (final r in refs)
        [
          r.path ?? r.url ?? '',
          if (r.description != null) r.description,
        ].join(' — '),
    ].join('\n'),
  );
  try {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => scope.runInScope(
        () => TomAlertDialog(
          key: const Key('tom-todo-file-scope-dialog'),
          tomId: 'todoFile.scopeDialog',
          content: SizedBox(
            width: 520,
            child: ListView(
              shrinkWrap: true,
              children: [
                TomTextField(
                  tomId: 'todoFile.scope.projectsField',
                  controller: projects,
                ),
                TomTextField(
                  tomId: 'todoFile.scope.moduleField',
                  controller: module,
                ),
                TomTextField(
                  tomId: 'todoFile.scope.areaField',
                  controller: area,
                ),
                TomTextField(
                  tomId: 'todoFile.scope.filesField',
                  controller: files,
                  maxLines: 4,
                  minLines: 2,
                ),
                TomTextField(
                  key: const Key('tom-todo-file-references'),
                  tomId: 'todoFile.scope.referencesField',
                  controller: references,
                  maxLines: 6,
                  minLines: 2,
                ),
              ],
            ),
          ),
          actions: [
            TomTextButton(
              tomId: 'common.cancelButton',
              onPressed: () => Navigator.pop(context, false),
            ),
            TomFilledButton(
              key: const Key('tom-todo-file-scope-apply'),
              tomId: 'todoFile.applyButton',
              onPressed: () => Navigator.pop(context, true),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    String? or(String v) => v.trim().isEmpty ? null : v.trim();
    final nextScope = TomTodoScope(
      projects: [
        for (final p in projects.text.split(','))
          if (p.trim().isNotEmpty) p.trim(),
      ],
      module: or(module.text),
      area: or(area.text),
      files: [
        for (final f in files.text.split('\n'))
          if (f.trim().isNotEmpty) f.trim(),
      ],
      path: todoScope.path,
    );
    final nextRefs = [
      for (final line in references.text.split('\n'))
        if (line.trim().isNotEmpty) _reference(line.trim()),
    ];
    final file = controller.file!;
    var text = file.withFileKey(
      'scope',
      nextScope.isEmpty ? null : nextScope.toMap(),
    );
    text = TomTodoFile.parse(text).withFileKey(
      'references',
      nextRefs.isEmpty ? null : [for (final r in nextRefs) r.toMap()],
    );
    if (text != controller.session.text) {
      controller.session.edit(
        text,
        texts.text('history.editScopeMessage.text'),
      );
    }
  } finally {
    for (final c in [projects, module, area, files, references]) {
      c.dispose();
    }
  }
}

TomTodoReference _reference(String line) {
  final parts = line.split(' — ');
  final target = parts.first.trim();
  final description = parts.length > 1
      ? parts.sublist(1).join(' — ').trim()
      : null;
  final url = Uri.tryParse(target)?.hasScheme ?? false;
  return TomTodoReference(
    path: url ? null : target,
    url: url ? target : null,
    description: description,
  );
}

/// The file-level problems — those no single todo carries. Their words are
/// the validator's and the schema's.
class _FileIssues extends StatelessWidget {
  const _FileIssues({required this.controller});

  final TomTodoFileController controller;

  @override
  Widget build(BuildContext context) {
    final validation = controller.validation;
    final issues = validation?.fileIssues.toList() ?? const [];
    final note = validation?.note;
    if (issues.isEmpty && note == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (note != null)
            Text(note, style: Theme.of(context).textTheme.bodySmall),
          for (final issue in issues)
            Text(
              issue.message,
              key: const Key('tom-todo-file-file-issue'),
              style: TextStyle(color: scheme.error, fontSize: 12),
            ),
        ],
      ),
    );
  }
}

/// Builds a commit field's text field over its [controller] and [focus];
/// [submit] commits.
typedef _FieldBuilder =
    Widget Function(
      TextEditingController controller,
      FocusNode focus,
      ValueChanged<String> submit,
    );

/// A text field that reports its value when the user commits it — Enter or
/// leaving the field — and shows the stored value otherwise.
class _CommitField extends TomStatefulWidget {
  _CommitField({
    super.key,
    required this.value,
    required this.readOnly,
    required this.onCommit,
    required this.field,
  });

  final String value;

  /// Read-only rather than disabled, so the value can still be selected and
  /// copied.
  final bool readOnly;
  final ValueChanged<String> onCommit;

  /// The text field, built under the field's scope.
  final _FieldBuilder field;

  @override
  State<_CommitField> createState() => _CommitFieldState();
}

class _CommitFieldState extends TomState<_CommitField> {
  late final TextEditingController _text = TextEditingController(
    text: widget.value,
  );
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
  }

  @override
  void didUpdateWidget(_CommitField old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus && _text.text != widget.value) {
      _text.text = widget.value;
    }
  }

  void _commit() {
    if (widget.readOnly) return;
    if (_text.text != widget.value) widget.onCommit(_text.text);
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget buildContent(BuildContext context) =>
      widget.field(_text, _focus, (_) => _commit());
}

/// a new todo — its id by the date-code convention, with the
/// stem-reuse warning, its title and description.
class _AddTodoDialog extends TomStatefulWidget {
  _AddTodoDialog({required this.controller, required this.folderIds});

  final TomTodoFileController controller;
  final Set<String> folderIds;

  @override
  State<_AddTodoDialog> createState() => _AddTodoDialogState();
}

class _AddTodoDialogState extends TomState<_AddTodoDialog> {
  late final TextEditingController _base = TextEditingController(
    text: widget.controller.suggestedBase(widget.folderIds),
  );
  final TextEditingController _title = TextEditingController();
  final TextEditingController _description = TextEditingController();

  @override
  void dispose() {
    _base.dispose();
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  String? get _id {
    final base = _base.text.trim();
    if (!tomIsTodoBase(base)) return null;
    return tomMintTodoId(base, widget.controller.clock(), slug: _title.text);
  }

  @override
  Widget buildContent(BuildContext context) {
    final id = _id;
    final scheme = Theme.of(context).colorScheme;
    final duplicate = id != null && widget.folderIds.contains(id);
    // The model's warning, in its words.
    final warning = id == null
        ? null
        : tomTodoStemReuseWarning(id, tomTodoStemReuse(id, widget.folderIds));
    final ready =
        id != null &&
        !duplicate &&
        _title.text.trim().isNotEmpty &&
        _description.text.trim().isNotEmpty;
    final idStyle = Theme.of(context).textTheme.bodyMedium;
    return TomAlertDialog(
      key: const Key('tom-todo-file-add-dialog'),
      tomId: 'todoFile.addDialog',
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TomTextField(
              key: const Key('tom-todo-file-add-base'),
              tomId: 'todoFile.add.baseField',
              controller: _base,
              onChanged: (_) => setState(() {}),
            ),
            TomTextField(
              key: const Key('tom-todo-file-add-title'),
              tomId: 'todoFile.add.titleField',
              controller: _title,
              autofocus: true,
              onChanged: (_) => setState(() {}),
            ),
            TomTextField(
              key: const Key('tom-todo-file-add-description'),
              tomId: 'todoFile.add.descriptionField',
              controller: _description,
              minLines: 2,
              maxLines: 6,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            if (id == null)
              TomText(
                key: const Key('tom-todo-file-add-id'),
                tomId: 'todoFile.add.invalidBaseText',
                style: idStyle,
              )
            else
              TomText(
                key: const Key('tom-todo-file-add-id'),
                tomId: 'todoFile.add.idText',
                params: {'id': id},
                style: idStyle,
              ),
            if (duplicate)
              TomText(
                tomId: 'todoFile.add.duplicateText',
                style: TextStyle(color: scheme.error),
              ),
            if (warning != null)
              Text(
                warning,
                key: const Key('tom-todo-file-add-warning'),
                style: TextStyle(color: scheme.tertiary),
              ),
          ],
        ),
      ),
      actions: [
        TomTextButton(
          tomId: 'common.cancelButton',
          onPressed: () => Navigator.pop(context),
        ),
        TomFilledButton(
          key: const Key('tom-todo-file-add-confirm'),
          tomId: 'todoFile.add.addButton',
          onPressed: !ready
              ? null
              : () => Navigator.pop(
                  context,
                  TomItem(
                    id: id,
                    headline: _title.text.trim(),
                    description: _description.text.trim(),
                  ),
                ),
        ),
      ],
    );
  }
}

/// A todo file's YAML source: the file's text, edited through its session as
/// the todos are, so the list and the source share the file's one history.
///
/// Its history label is read under the scope it is constructed in (the
/// package's own, [tomTodoUiScope], when that is none).
class TomTodoFileSource extends StatelessWidget {
  TomTodoFileSource({super.key, required this.host, this.readOnly = false})
    : _scope = tomTodoUiScopeFor(TomScope.current);

  final TomFileEditorHost host;

  /// The user may only read the file: the source can be selected, copied
  /// and searched but takes no edit, and its undo keys do nothing.
  final bool readOnly;

  final TomScope _scope;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: TomFileSessionListenable(host.session),
    builder: (context, _) {
      final session = host.session;
      final locked = readOnly || session.readOnlyReason != null;
      final texts = TomTexts(_scope);
      // tom_file_editors' source view, made in its package's scope, where the
      // hosts mount its words.
      return TomFileEditorTexts.atRoot(
        () => TomTextSource(
          key: const Key('tom-todo-file-source'),
          highlighter: tomYamlSourceHighlighter(Theme.of(context).colorScheme),
          text: session.text,
          readOnly: locked,
          onChanged: (text) {
            if (locked) return;
            session.edit(
              text,
              texts.text(
                'history.editSourceMessage.text',
                params: {'name': host.name},
              ),
              group: 'typing',
            );
          },
          onUndo: locked ? null : () => unawaited(host.undo(context)),
          onRedo: locked ? null : () => unawaited(host.redo(context)),
          onSelectionMoved: session.endGesture,
        ),
      );
    },
  );
}
