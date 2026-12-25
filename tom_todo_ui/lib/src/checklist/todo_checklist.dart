/// The checklist editor: a list of todos edited row by row — the checkbox,
/// the title, Enter to insert the next one, the done group, reordering,
/// details, delete, and selecting to cut, copy and paste.
///
/// It keeps no model of the list. Its host passes the items as they are now
/// on every build and stores what each act asks for: one [TomChecklistEdit]
/// per act, so each act is one write and one undo entry. Promoting a todo,
/// what else names one, the todos a dependency may name and moving todos to
/// and from other places are the host's, through callbacks.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthorization, TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:uuid/uuid.dart';

import '../todo/todo_agent.dart';
import '../todo/todo_details.dart';
import '../todo/todo_row.dart';
import 'checklist_edit.dart';
import 'todo_referrer.dart';
import 'todo_transfer_bar.dart';

/// Moving and copying todos between the checklist and other places (other
/// lists, boards, todo files), as one host does it: its clipboard, its drag
/// payload, its confirmation.
abstract interface class TomTodoChecklistTransfer {
  /// Puts the todos [ids] on the host's clipboard as a copy.
  Future<void> copy(List<String> ids);

  /// Puts the todos [ids] on the clipboard as a move; the checklist then
  /// removes them, one edit.
  Future<void> cut(List<String> ids);

  /// Lands what the clipboard holds after [after], once the user confirmed
  /// it — the host's own write.
  Future<void> paste({String? after});

  /// The handle the todos [ids] are dragged out of the list by, showing
  /// [label]; [movedOut] removes them once a move landed elsewhere.
  Widget dragHandle({
    required List<String> ids,
    required String label,
    required VoidCallback movedOut,
  });

  /// The list as a drop target; [after] answers where dropped todos go.
  Widget dropZone({required Widget child, required String? Function() after});
}

/// One row per todo: checkbox, title, badges, the row's menu and, with a
/// [transfer], selection, drag handle and the cut, copy and paste bar.
///
/// **Enter inserts.** Enter in a title writes it and opens an empty row below;
/// *Add* opens one at the end. An open row is not a todo yet: it is drawn and
/// focused like any row, written when it gets a title (one edit, an insert),
/// and dropped without a write when it is left empty. An emptied stored row is
/// removed — a checklist entry with no text is not a todo anybody can act on —
/// and Backspace in an empty title, or Shift+Command/Control+Backspace in any,
/// deletes the row and moves the cursor to the one above.
///
/// **The done group.** Completed todos can be hidden behind *Hide done*; that
/// is the editor's own view state, per editor and per device, never written
/// into the list. A [focusItemId] that names a hidden todo shows the group.
class TomTodoChecklist extends TomStatefulWidget {
  TomTodoChecklist({
    super.key,
    required this.items,
    required this.onEdit,
    this.readOnly = false,
    this.author,
    this.focusItemId,
    this.onItemFocused,
    this.candidates,
    this.referrersOf,
    this.onPromote,
    this.transfer,
    this.newItemId,
    this.agentOffers,
  });

  /// The todos as they are now, in order.
  final List<TomItem> items;

  /// Stores one edit: the host applies it to its list
  /// ([TomChecklistEdit.applyTo]) and writes it under its label.
  final ValueChanged<TomChecklistEdit> onEdit;

  /// No checkbox, no editable title, no reorder: the content shown, not a
  /// greyed-out copy of the editing surface. A grade below `full` of
  /// `checklist.todoListView` makes the checklist read-only too.
  final bool readOnly;

  /// Who the edits are made as, recorded as a new todo's `author` and a
  /// completed one's `completed_by`; null when unknown.
  final String? author;

  /// The todo the checklist opens on, or null: marked and scrolled into view
  /// once, its title focused when editable.
  final String? focusItemId;

  /// The todo whose title has the focus, or null when it is gone. Losing the
  /// focus does not clear it: writing a comment about the row takes the focus
  /// away, and the row is still what the comment is about.
  final ValueChanged<String?>? onItemFocused;

  /// The todos a dependency may name, for the details editor.
  final List<TomTodoCandidate> Function()? candidates;

  /// What else names the todo [id]; when anything does, deleting it asks
  /// first and lists them.
  final List<TomTodoReferrer> Function(String id)? referrersOf;

  /// Promotes a todo into a place of its own (the host's); null leaves the
  /// row's Promote out.
  final Future<void> Function(TomItem item)? onPromote;

  /// Moving and copying to and from other places; null leaves out selecting,
  /// cut, copy, paste and dragging.
  final TomTodoChecklistTransfer? transfer;

  /// Mints a new todo's id; default a UUID v4.
  final String Function()? newItemId;

  /// The roles and guideline choices the details editor's *Agent* section
  /// offers, asked for when the editor opens; null offers nothing (both are
  /// typed).
  final Future<TomTodoAgentOffers?> Function()? agentOffers;

  @override
  State<TomTodoChecklist> createState() => _TomTodoChecklistState();
}

class _TomTodoChecklistState extends TomState<TomTodoChecklist> {
  /// The texts outside widgets: history labels and the drag label.
  late final TomTexts texts = TomTexts(widget.constructionScope);

  /// The element whose grade governs editing.
  late final String _viewPath = TomCtr.resolvePath(
    'checklist.todoListView',
    widget.constructionScope,
  )!;

  /// Per-editor, per-device view state — deliberately not in the list.
  bool _doneCollapsed = false;

  /// Title controllers, keyed by todo id. Kept across rebuilds so typing does
  /// not reset the cursor; pruned when a todo disappears.
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, FocusNode> _focusNodes = {};

  /// The row to focus once after an insert.
  String? _pendingFocusId;

  /// The open row (see [TomTodoChecklist]): drawn and focused like any row
  /// but not in the list. Writing it on opening would make adding one todo
  /// three history entries, and the first Undo would bring back an invisible
  /// blank row.
  TomItem? _draft;

  /// The todo [_draft] sits after; null for the top. A todo that is no
  /// longer there puts it at the end.
  String? _draftAfter;

  /// Open rows written since the host last passed the items: an act can
  /// follow in the same frame — the checkbox's tap commits the title first,
  /// writing the row, then ticks it — before the host's new list arrives.
  final Map<String, TomItem> _written = {};

  /// The row [TomTodoChecklist.focusItemId] names, and which id that was last
  /// done for, so it is done once.
  final GlobalKey _focusedRowKey = GlobalKey();
  String? _revealed;

  /// The id last reported, so a rebuild that re-focuses the same row does
  /// not report it twice.
  String? _reported;

  /// Whether rows show their selection control, and which are in it.
  bool _selecting = false;
  final Set<String> _selection = {};

  bool get _readOnly =>
      widget.readOnly || !TomAuthorization.resolveAuth(_viewPath).isInteractive;

  @override
  void dispose() {
    widget.onItemFocused?.call(null);
    for (final c in _controllers.values) {
      c.dispose();
    }
    for (final f in _focusNodes.values) {
      f.dispose();
    }
    super.dispose();
  }

  void _report(String? id) {
    if (id == _reported) return;
    _reported = id;
    widget.onItemFocused?.call(id);
  }

  TomItem? _stored(String id) {
    for (final item in widget.items) {
      if (item.id == id) return item;
    }
    return _written[id];
  }

  @override
  void didUpdateWidget(TomTodoChecklist oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The host's list is the list again.
    _written.clear();
  }

  void _edit(TomChecklistEdit edit) {
    if (_readOnly) return;
    widget.onEdit(edit);
  }

  TextEditingController _controllerFor(TomItem item) {
    final existing = _controllers[item.id];
    if (existing != null) {
      // Keep the field in step with the list when the change came from
      // elsewhere (an undo, a merge, a reload) without stomping on typing.
      if (existing.text != item.headline && !_focusNodes[item.id]!.hasFocus) {
        existing.text = item.headline;
      }
      return existing;
    }
    final node = FocusNode();
    final id = item.id;
    node.addListener(() {
      if (node.hasFocus) _report(id);
    });
    // The two keyboard deletes, handled on the title's own focus node, which
    // sees a key before the text field's editing shortcuts do — Backspace in
    // an empty field would otherwise be consumed as a no-op character delete.
    node.onKeyEvent = (node, event) {
      if (_readOnly || event is! KeyDownEvent) return KeyEventResult.ignored;
      if (event.logicalKey != LogicalKeyboardKey.backspace) {
        return KeyEventResult.ignored;
      }
      final keyboard = HardwareKeyboard.instance;
      final command = keyboard.isMetaPressed || keyboard.isControlPressed;
      final shortcut = command && keyboard.isShiftPressed;
      final emptied = _controllers[id]?.text.isEmpty ?? false;
      if (!shortcut && !emptied) return KeyEventResult.ignored;
      if (id == _draft?.id) {
        _dropDraft(focusNeighbour: true);
        return KeyEventResult.handled;
      }
      final item = _stored(id);
      if (item == null) return KeyEventResult.ignored;
      unawaited(_delete(item, fromKeyboard: true));
      return KeyEventResult.handled;
    };
    _focusNodes[id] = node;
    return _controllers[id] = TextEditingController(text: item.headline);
  }

  void _pruneControllers(Set<String> liveIds) {
    for (final id in _controllers.keys.toList()) {
      if (liveIds.contains(id)) continue;
      // The reported row is gone (deleted, or moved out by a promotion), so
      // the id names nothing any more.
      if (id == _reported) _report(null);
      _controllers.remove(id)!.dispose();
      _focusNodes.remove(id)!.dispose();
    }
  }

  // ── acts ────────────────────────────────────────────────────────────────

  void _toggleDone(TomItem item) {
    if (_isDraft(item)) {
      // Ticking the open row writes it, completed, as one edit — when it has
      // a title; a row with none is not a todo yet.
      final title = _controllers[item.id]!.text.trim();
      if (title.isEmpty) return;
      _writeDraft(
        title,
        (draft) => draft.changeStatus(
          TomTodoStatus.completed,
          on: DateTime.now(),
          by: widget.author,
        ),
      );
      return;
    }
    // The checkbox's tap takes the focus from the title field, whose commit
    // runs first; [item] is the row as it was drawn, so the stored one decides.
    final stored = _stored(item.id);
    if (stored == null) return;
    _edit(
      TomChecklistStatusChange(
        stored.isDone
            ? texts.text('history.reopenTodoMessage.text')
            : texts.text('history.completeTodoMessage.text'),
        id: item.id,
        status: stored.isDone
            ? TomTodoStatus.notStarted
            : TomTodoStatus.completed,
        on: DateTime.now(),
        by: widget.author,
      ),
    );
  }

  bool _isDraft(TomItem item) => item.id == _draft?.id;

  /// The items with the open row in its place.
  List<TomItem> _shown() {
    final draft = _draft;
    if (draft == null) return widget.items;
    final items = widget.items;
    final after = _draftAfter;
    final at = after == null
        ? 0
        : switch (items.indexWhere((item) => item.id == after)) {
            < 0 => items.length,
            final i => i + 1,
          };
    return [...items]..insert(at, draft);
  }

  /// Opens a new, empty row after [after] (null for the top) and focuses it.
  /// Nothing is written.
  void _openDraft(String? after) {
    final draft = TomItem(
      id: widget.newItemId?.call() ?? const Uuid().v4(),
      headline: '',
    )..recordCreation(on: DateTime.now(), author: widget.author);
    setState(() {
      _draft = draft;
      _draftAfter = after;
    });
    _pendingFocusId = draft.id;
  }

  /// Closes the open row without writing anything; with [focusNeighbour],
  /// the row above it takes the cursor.
  void _dropDraft({bool focusNeighbour = false}) {
    final after = _draftAfter;
    setState(() => _draft = null);
    if (focusNeighbour && after != null) _pendingFocusId = after;
  }

  /// Writes the open row with [title] — one edit, an insert — after [also]
  /// has been applied to it, and returns its id.
  String _writeDraft(String title, [void Function(TomItem draft)? also]) {
    final draft = _draft!..headline = title;
    also?.call(draft);
    final after = _draftAfter;
    _draft = null;
    _written[draft.id] = draft;
    _edit(
      TomChecklistInsert(
        texts.text('history.addTodoMessage.text'),
        todos: [draft],
        after: after,
      ),
    );
    return draft.id;
  }

  /// Opens the details editor for [item] and stores what it returns as one
  /// edit, however many fields changed.
  Future<void> _editDetails(TomItem item) async {
    final edited = await showTomTodoDetails(
      context,
      todo: item,
      scope: widget.constructionScope,
      candidates: widget.candidates?.call() ?? const [],
      author: widget.author,
      agentOffers: widget.agentOffers?.call(),
    );
    if (edited == null || !mounted) return;
    _edit(
      TomChecklistDetails(
        texts.text('history.editDetailsMessage.text'),
        id: item.id,
        edited: edited,
      ),
    );
  }

  Future<void> _promote(TomItem item) async {
    await widget.onPromote?.call(item);
    if (mounted) setState(() {});
  }

  /// Deletes [item]: one edit. When something else names it, the user is
  /// asked first with those places listed; they are left as they are. From
  /// the keyboard the cursor moves to the row above (or the next one), so
  /// deleting several is a run of keypresses.
  Future<void> _delete(TomItem item, {bool fromKeyboard = false}) async {
    final references = widget.referrersOf?.call(item.id) ?? const [];
    if (references.isNotEmpty) {
      final confirmed = await TomDialogs.showDialog<bool>(
        context: context,
        builder: (context) => TomAlertDialog(
          tomId: 'checklist.deleteDialog',
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TomText(
                tomId: 'checklist.namedElsewhereText',
                params: {'title': item.headline.isEmpty ? null : item.headline},
              ),
              const SizedBox(height: 8),
              for (final reference in references)
                TomText(
                  tomId: 'checklist.referenceText',
                  params: {'reference': reference.description},
                ),
              const SizedBox(height: 8),
              TomText(tomId: 'checklist.referencesStayText'),
            ],
          ),
          actions: [
            TomTextButton(
              tomId: 'common.cancelButton',
              onPressed: () => Navigator.of(context).pop(false),
            ),
            TomFilledButton(
              key: const Key('tom-todo-delete-confirm'),
              tomId: 'checklist.deleteButton',
              onPressed: () => Navigator.of(context).pop(true),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    final items = widget.items;
    final at = items.indexWhere((i) => i.id == item.id);
    if (at < 0) return;
    final neighbour = at > 0
        ? items[at - 1].id
        : (at + 1 < items.length ? items[at + 1].id : null);
    _edit(
      TomChecklistRemove(
        texts.text('history.deleteTodoMessage.text'),
        ids: {item.id},
      ),
    );
    if (fromKeyboard && neighbour != null) _pendingFocusId = neighbour;
  }

  void _commitTitle(TomItem item, String title) {
    final trimmed = title.trim();
    if (_isDraft(item)) {
      // The open row is written when it has a title and closed when it has
      // none — either way one act, at most one edit.
      if (trimmed.isEmpty) {
        _dropDraft();
      } else {
        _writeDraft(trimmed);
      }
      return;
    }
    if (trimmed.isEmpty) {
      _edit(
        TomChecklistRemove(
          texts.text('history.removeTodoMessage.text'),
          ids: {item.id},
        ),
      );
      return;
    }
    if (trimmed == item.headline) return;
    _edit(
      TomChecklistRetitle(
        texts.text('history.editTodoMessage.text'),
        id: item.id,
        title: trimmed,
      ),
    );
  }

  /// Commits [item]'s title and opens a fresh row below it; the new row is
  /// the open row, so Enter writes at most the title.
  void _commitAndInsertBelow(TomItem item) {
    final typed = _controllers[item.id]!.text.trim();
    if (_isDraft(item)) {
      // Enter on an empty open row leaves it where it is.
      if (typed.isEmpty) return;
      _openDraft(_writeDraft(typed));
      return;
    }
    if (typed.isEmpty) {
      // An emptied row is removed — Enter included — and the new row opens
      // in its place.
      final items = widget.items;
      final at = items.indexWhere((i) => i.id == item.id);
      final before = at > 0 ? items[at - 1].id : null;
      _edit(
        TomChecklistRemove(
          texts.text('history.removeTodoMessage.text'),
          ids: {item.id},
        ),
      );
      _openDraft(before);
      return;
    }
    if (typed != item.headline) {
      _edit(
        TomChecklistRetitle(
          texts.text('history.editTodoMessage.text'),
          id: item.id,
          title: typed,
        ),
      );
    }
    _openDraft(item.id);
  }

  /// *Add*: an open row at the end. Nothing is written until it has a title.
  void _appendItem() {
    final items = widget.items;
    _openDraft(items.isEmpty ? null : items.last.id);
  }

  // ── moving and copying ──────────────────────────────────────────────────

  /// The ids a gesture on [item] acts on: the selection when the item is in
  /// it (or no item is named), the item alone otherwise.
  List<String> _idsFor(TomItem? item) {
    if (item == null || _selection.contains(item.id)) {
      return [
        for (final t in widget.items)
          if (_selection.contains(t.id)) t.id,
      ];
    }
    return [item.id];
  }

  Future<void> _copy(List<String> ids) async {
    final transfer = widget.transfer;
    if (ids.isEmpty || transfer == null) return;
    await transfer.copy(ids);
  }

  Future<void> _cut(List<String> ids) async {
    final transfer = widget.transfer;
    if (ids.isEmpty || transfer == null || _readOnly) return;
    await transfer.cut(ids);
    if (!mounted) return;
    _edit(
      TomChecklistRemove(
        texts.count('history.cutTodosMessage', ids.length),
        ids: ids.toSet(),
      ),
    );
    setState(() => _selection.removeAll(ids));
  }

  void _movedOut(List<String> ids) {
    if (!mounted) return;
    _edit(
      TomChecklistRemove(
        texts.count('history.moveTodosOutMessage', ids.length),
        ids: ids.toSet(),
      ),
    );
    setState(() => _selection.removeAll(ids));
  }

  String _dragLabel(TomItem item, List<String> ids) =>
      ids.length == 1 && item.headline.isNotEmpty
      ? item.headline
      : texts.count('checklist.dragMessage', ids.length);

  // ── build ───────────────────────────────────────────────────────────────

  @override
  Widget buildContent(BuildContext context) {
    if (!TomAuthorization.resolveAuth(_viewPath).isVisible) {
      return const SizedBox.shrink();
    }
    final readOnly = _readOnly;
    final shown = _shown();
    _pruneControllers({for (final i in shown) i.id});

    // Controllers before the frame, so a pending focus target exists.
    for (final item in shown) {
      _controllerFor(item);
    }
    final focusId = _pendingFocusId;
    if (focusId != null && _focusNodes.containsKey(focusId)) {
      _pendingFocusId = null;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _focusNodes[focusId]?.requestFocus(),
      );
    }

    final target = widget.focusItemId;
    final targetItem = target == null ? null : _stored(target);
    if (target != null && target != _revealed && targetItem != null) {
      _revealed = target;
      // A collapsed done group would hide the very row being asked for.
      if (targetItem.isDone) _doneCollapsed = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final row = _focusedRowKey.currentContext;
        if (row == null || !mounted) return;
        unawaited(Scrollable.ensureVisible(row, alignment: 0.3));
        if (!_readOnly) _focusNodes[target]?.requestFocus();
      });
    }

    final visible = [
      for (final item in shown)
        if (!(_doneCollapsed && item.isDone)) item,
    ];
    final doneCount = widget.items.where((item) => item.isDone).length;
    final transfer = widget.transfer;
    final scope = TomScope.current;

    // The list fills what is left where there is a bottom to fill to, and
    // takes only what it needs where there is not: a host that lays the
    // checklist out inside a `Column` hands it an unbounded height, where an
    // `Expanded` is an assertion during layout. The items are the content,
    // so the unbounded arm shows all of them and lets the host scroll.
    return LayoutBuilder(
      builder: (context, constraints) => scope.runInScope(
        () => Semantics(
          label: TomCtr.text(_viewPath, 'title'),
          container: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _ChecklistHeader(
                total: widget.items.length,
                doneCount: doneCount,
                collapsed: _doneCollapsed,
                onToggleCollapse: doneCount == 0
                    ? null
                    : () => setState(() => _doneCollapsed = !_doneCollapsed),
                onAdd: readOnly ? null : _appendItem,
                transfer: readOnly || transfer == null
                    ? null
                    : TomTodoTransferBar(
                        selecting: _selecting,
                        selectedCount: _selection.length,
                        onToggleSelecting: () => setState(() {
                          _selecting = !_selecting;
                          if (!_selecting) _selection.clear();
                        }),
                        onCut: _selection.isEmpty
                            ? null
                            : () => unawaited(_cut(_idsFor(null))),
                        onCopy: _selection.isEmpty
                            ? null
                            : () => unawaited(_copy(_idsFor(null))),
                        onPaste: () =>
                            unawaited(transfer.paste(after: _reported)),
                      ),
              ),
              _fill(
                bounded: constraints.hasBoundedHeight,
                child: readOnly || transfer == null
                    ? _rows(
                        visible,
                        readOnly,
                        scope,
                        shrinkWrap: !constraints.hasBoundedHeight,
                      )
                    : transfer.dropZone(
                        after: () => _reported,
                        child: _rows(
                          visible,
                          readOnly,
                          scope,
                          shrinkWrap: !constraints.hasBoundedHeight,
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fill({required bool bounded, required Widget child}) =>
      bounded ? Expanded(child: child) : child;

  Widget _rows(
    List<TomItem> visible,
    bool readOnly,
    TomScope scope, {
    required bool shrinkWrap,
  }) => ReorderableListView.builder(
    shrinkWrap: shrinkWrap,
    // Shrink-wrapped, the list is one element of the host's flow and the host
    // scrolls; a list that scrolled on its own inside one would swallow the
    // host's gesture.
    physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
    buildDefaultDragHandles: false,
    itemCount: visible.length,
    // `onReorderItem` reports `newIndex` against the list with the dragged
    // row already removed, so the drop target is read from that same list.
    onReorderItem: (oldIndex, newIndex) {
      final rest = [...visible]..removeAt(oldIndex);
      // The open row is not in the list, so the target is the first stored
      // row from the drop position on.
      final before = [
        for (var i = newIndex; i < rest.length; i++)
          if (!_isDraft(rest[i])) rest[i].id,
      ];
      _edit(
        TomChecklistReorder(
          texts.text('history.reorderTodosMessage.text'),
          id: visible[oldIndex].id,
          before: before.isEmpty ? null : before.first,
        ),
      );
    },
    itemBuilder: (context, index) =>
        scope.runInScope(() => _row(visible[index], index, readOnly)),
  );

  Widget _row(TomItem item, int index, bool readOnly) {
    // The open row offers typing, its checkbox and nothing else: it is not in
    // the list yet, so there is nothing to detail, promote, delete, select or
    // move.
    if (_isDraft(item)) {
      return KeyedSubtree(
        key: ValueKey(item.id),
        child: TomTodoRow(
          index: index,
          item: item,
          readOnly: readOnly,
          controller: _controllers[item.id]!,
          focusNode: _focusNodes[item.id]!,
          onToggleDone: () => _toggleDone(item),
          onCommitTitle: (text) => _commitTitle(item, text),
          onSubmitted: () => _commitAndInsertBelow(item),
        ),
      );
    }
    final transfer = widget.transfer;
    final ids = _idsFor(item);
    final Widget row = TomTodoRow(
      index: index,
      item: item,
      readOnly: readOnly,
      controller: _controllers[item.id]!,
      focusNode: _focusNodes[item.id]!,
      onToggleDone: () => _toggleDone(item),
      onCommitTitle: (text) => _commitTitle(item, text),
      onSubmitted: () => _commitAndInsertBelow(item),
      onDetails: readOnly ? null : () => _editDetails(item),
      onPromote: readOnly || widget.onPromote == null
          ? null
          : () => _promote(item),
      onDelete: readOnly ? null : () => _delete(item),
      selected: _selecting ? _selection.contains(item.id) : null,
      onSelectedChanged: (on) => setState(() {
        if (on) {
          _selection.add(item.id);
        } else {
          _selection.remove(item.id);
        }
      }),
      onCut: readOnly || transfer == null
          ? null
          : () => unawaited(_cut(_idsFor(item))),
      onCopy: transfer == null ? null : () => unawaited(_copy(_idsFor(item))),
      dragHandle: readOnly || transfer == null
          ? null
          : transfer.dragHandle(
              ids: ids,
              label: _dragLabel(item, ids),
              movedOut: () => _movedOut(ids),
            ),
    );
    return KeyedSubtree(
      key: ValueKey(item.id),
      child: item.id == widget.focusItemId
          ? _FocusedRow(key: _focusedRowKey, itemId: item.id, child: row)
          : row,
    );
  }
}

/// The row the checklist was opened on, marked so the eye lands on it.
class _FocusedRow extends StatelessWidget {
  const _FocusedRow({super.key, required this.itemId, required this.child});

  final String itemId;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return DecoratedBox(
      key: Key('tom-todo-focused-$itemId'),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        border: Border(left: BorderSide(width: 3, color: color)),
      ),
      child: child,
    );
  }
}

class _ChecklistHeader extends TomStatelessWidget {
  _ChecklistHeader({
    required this.total,
    required this.doneCount,
    required this.collapsed,
    required this.onToggleCollapse,
    required this.onAdd,
    this.transfer,
  });

  /// Select, cut, copy, paste.
  final Widget? transfer;

  final int total;
  final int doneCount;
  final bool collapsed;
  final VoidCallback? onToggleCollapse;
  final VoidCallback? onAdd;

  @override
  Widget buildContent(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
    // A wrap rather than a row: the count, the transfer bar and the two
    // buttons do not fit one line on a phone, less so with large text. At the
    // full width, so `spaceBetween` puts the controls at the right edge.
    child: SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 2,
        children: [
          TomText(
            tomId: 'checklist.doneCountText',
            params: {'done': doneCount, 'total': total},
            style: Theme.of(context).textTheme.bodySmall,
          ),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ?transfer,
              if (onToggleCollapse != null)
                collapsed
                    ? TomTextButton(
                        key: const Key('tom-todo-done-toggle'),
                        tomId: 'checklist.showDoneButton',
                        icon: const Icon(Icons.expand_more),
                        onPressed: onToggleCollapse,
                      )
                    : TomTextButton(
                        key: const Key('tom-todo-done-toggle'),
                        tomId: 'checklist.hideDoneButton',
                        icon: const Icon(Icons.expand_less),
                        onPressed: onToggleCollapse,
                      ),
              if (onAdd != null)
                TomIconButton(
                  key: const Key('tom-todo-add'),
                  tomId: 'checklist.addIconButton',
                  icon: const Icon(Icons.add),
                  onPressed: onAdd,
                ),
            ],
          ),
        ],
      ),
    ),
  );
}
