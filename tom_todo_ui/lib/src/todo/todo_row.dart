/// The one todo row, shared by every surface that shows a todo as a line
/// rather than as a card: a checklist, an annotation panel, a todo file.
///
/// The row is deliberately **controlled** — it owns no state and reports
/// every change — so one host can edit a document body in place while another
/// writes through its own store, without the row knowing which it is in. Two
/// rows would mean two places to keep the checkbox-is-`not-started`↔
/// `completed`-only rule, two row menus, and two answers to what a blank title
/// means.
library;

import 'package:flutter/material.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomAuthorization, TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import 'package:tom_ui_support/tom_ui_support.dart';
import 'todo_agent.dart';
import 'todo_badges.dart';

/// One todo rendered as a row: checkbox, title field, badges, row menu, and —
/// when [index] is given — a reorder handle.
///
/// [index] is null wherever the row is not inside a `ReorderableListView`; a
/// drag handle outside one throws, so the absence of an index is what makes
/// this reusable rather than a flag that asks for the same thing.
///
/// The title is written however its field is left: Enter, a tap outside, Tab,
/// Shift+Tab, or another control taking the focus. Every way of leaving but
/// Enter ends in the field losing focus, so losing focus is the one commit
/// path beside Enter, and each stay in the field writes at most once — Enter
/// then the blur it causes is one write, and so is a tap outside.
///
/// Its words and grades are read under the scope it is constructed in (the
/// package's own, [tomTodoUiScope], when that is none): `row.doneCheckbox`
/// and `row.titleField` below `full` take no input, a menu entry graded
/// `none` is left out and one below `full` is greyed out.
class TomTodoRow extends TomStatefulWidget {
  TomTodoRow({
    super.key,
    this.index,
    required this.item,
    required this.readOnly,
    required this.controller,
    required this.focusNode,
    required this.onToggleDone,
    required this.onCommitTitle,
    this.onSubmitted,
    this.onDetails,
    this.onPromote,
    this.onArchive,
    this.onDelete,
    this.selected,
    this.onSelectedChanged,
    this.dragHandle,
    this.onCut,
    this.onCopy,
    this.readOnlyTooltip,
  });

  /// Whether the row is in its list's selection, shown while the
  /// list is selecting; null outside selection mode.
  final bool? selected;
  final ValueChanged<bool>? onSelectedChanged;

  /// The handle that drags the row (or the selection) to another
  /// list or file; null where nothing may be dragged out.
  final Widget? dragHandle;

  /// Cut and Copy of this row's todo (or the selection), offered
  /// where the host has a clipboard to put it on.
  final VoidCallback? onCut;
  final VoidCallback? onCopy;

  /// Position within the enclosing reorderable list, or null when there is
  /// none.
  final int? index;

  final TomItem item;

  /// A merge view renders base, ours and theirs through this same row. Read-only means no
  /// checkbox, no editable title, no menu and no handle — not a greyed-out copy
  /// of the editing surface.
  final bool readOnly;

  /// Given with [readOnly], the row is the editing surface locked rather
  /// than a merge view's line: a host whose user may only read the file.
  /// The title is a read-only field that can be selected and copied, the
  /// checkbox, the reorder handle and the menu's entries that change the
  /// file stay in place greyed out with this tooltip, and Details and Copy
  /// keep working. Null keeps the merge view's bare row.
  final String? readOnlyTooltip;

  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onToggleDone;
  final ValueChanged<String> onCommitTitle;

  /// Enter behaviour. Null where there is no "next row" to insert (an annotation
  /// panel edits one todo, not a list), in which case Enter commits in place.
  final VoidCallback? onSubmitted;

  /// Opens the details editor — status, priority, due date, estimate,
  /// tags, description and dependencies are edited there, not on the row.
  final VoidCallback? onDetails;

  /// Promotion of the item to a section of its own, offered only where the
  /// item lives in a document body.
  ///
  /// Null where the todo lives in a store rather than a body, and absent from
  /// the menu there rather than disabled: there is nothing to move out.
  final VoidCallback? onPromote;

  /// Deletes the item, offered where the host's list owns deletion.
  ///
  /// Null where deleting is the host's own explicit act with its own control
  /// beside the row, and absent from the menu there.
  final VoidCallback? onDelete;

  /// Moves a completed todo to its file's archived sibling.
  ///
  /// Offered only by a host that has a sibling to move to — a todo file. A
  /// section, an annotation and a board card have no archive, so it is null
  /// and absent from the menu there.
  final VoidCallback? onArchive;

  /// The scope it was constructed in, or the package's own at the root.
  @override
  TomScope get constructionScope => tomTodoUiScopeFor(super.constructionScope);

  @override
  State<TomTodoRow> createState() => _TomTodoRowState();

  /// Below this width the badges go on a line under the title.
  static const double _stackedBadgesBelow = 520;

  /// The most of the row's width the badges may take; they wrap inside it.
  static const double _badgeShare = 0.5;
}

class _TomTodoRowState extends TomState<TomTodoRow> {
  /// The text written during the current stay in the field, or null when
  /// nothing has been written since it took the focus. A blur commits only
  /// text that differs from it, so Enter followed by the blur Enter causes
  /// writes once.
  String? _committed;

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(TomTodoRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode.removeListener(_onFocusChange);
      widget.focusNode.addListener(_onFocusChange);
      _committed = null;
    }
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocusChange);
    super.dispose();
  }

  void _onFocusChange() {
    if (widget.focusNode.hasFocus) {
      _committed = null;
      return;
    }
    if (widget.readOnly) return;
    final text = widget.controller.text;
    if (text == _committed) return;
    _committed = text;
    widget.onCommitTitle(text);
  }

  void _submit() {
    _committed = widget.controller.text;
    (widget.onSubmitted ?? () => widget.onCommitTitle(_committed!))();
  }

  @override
  Widget buildContent(BuildContext context) {
    final widget = this.widget;
    final scope = widget.constructionScope;
    final item = widget.item;
    final readOnly = widget.readOnly;
    final selected = widget.selected;
    final onSelectedChanged = widget.onSelectedChanged;
    final index = widget.index;
    final dragHandle = widget.dragHandle;
    final lockedTooltip = readOnly ? widget.readOnlyTooltip : null;
    Widget locked(Widget child) => lockedTooltip == null
        ? child
        : Tooltip(message: lockedTooltip, child: child);
    final texts = TomTexts(scope);
    // The box reads no text: its grade is asked by its path.
    final doneGrade = TomAuthorization.resolveAuth(
      texts.path('row.doneCheckbox'),
    );
    final titleGrade = TomAuthorization.resolveAuth(
      texts.path('row.titleField'),
    );
    // Graded below `full`, the box keeps its place, greyed out, and says
    // why.
    final doneRefused = doneGrade.isVisible && !doneGrade.isInteractive
        ? texts.text('common.notPermittedText.label')
        : null;
    // A todo that is the user's to do has a purple title, as in the VS Code
    // extension, moved until it reads on the surface in either theme.
    final titleColor = (item.workflow?.userAction ?? false)
        ? tomReadableOn(Colors.purple, Theme.of(context).colorScheme.surface)
        : null;
    final titleStyle = item.isDone || titleColor != null
        ? TextStyle(
            decoration: item.isDone ? TextDecoration.lineThrough : null,
            color: titleColor,
          )
        : null;
    // The title is data, not a text of this package.
    final title = Text(item.headline, style: titleStyle);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      // The row's width decides where the badges go. On a narrow row (a phone,
      // a 260 px annotation panel) they take a line of their own under the
      // title, full width, so the title keeps the row; a title squeezed beside
      // them read 'Draft the bud…' at 390 lp (wonetestb11). On a wide row they
      // sit beside the title, capped at half of it: a `Wrap` placed in a `Row`
      // as a non-flex child is given no width limit, so it never wrapped — a
      // row with a due date, an estimate and three tags ran 450 px past a
      // desktop pane's edge (woneqrc7).
      child: LayoutBuilder(
        builder: (context, constraints) => scope.runInScope(() {
          final narrow = constraints.maxWidth < TomTodoRow._stackedBadgesBelow;
          final line = Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (selected case final isSelected?)
                isSelected
                    ? TomIconButton(
                        key: Key('todo-select-${item.id}'),
                        tomId: 'row.deselectIconButton',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.radio_button_checked, size: 18),
                        onPressed: onSelectedChanged == null
                            ? null
                            : () => onSelectedChanged(false),
                      )
                    : TomIconButton(
                        key: Key('todo-select-${item.id}'),
                        tomId: 'row.selectIconButton',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(
                          Icons.radio_button_unchecked,
                          size: 18,
                        ),
                        onPressed: onSelectedChanged == null
                            ? null
                            : () => onSelectedChanged(true),
                      ),
              if (doneGrade.isVisible)
                _lockedIf(
                  lockedTooltip ?? doneRefused,
                  TomCheckbox(
                    // Keyed per item so the control is addressable rather
                    // than found by type. Hosts' suites stub this row and key
                    // it exactly this way; an unkeyed production checkbox
                    // meant the stub and the real row could not be driven by
                    // the same finder, which is how the join between them
                    // went untested.
                    key: Key('todo-done-${item.id}'),
                    tomId: 'row.doneCheckbox',
                    value: item.isDone,
                    // The checkbox is the `not-started` ↔ `completed` control
                    // only; the other three statuses come from the row menu,
                    // so a blocked item's box is unchecked and stays that way
                    // when clicked into `completed`.
                    // A group (`status: group`) is no work: it completes when
                    // its members do, never by its own box.
                    onChanged:
                        readOnly || item.isGroup || !doneGrade.isInteractive
                        ? null
                        : (_) => widget.onToggleDone(),
                  ),
                ),
              Expanded(
                child:
                    (readOnly && lockedTooltip == null) || !titleGrade.isVisible
                    ? title
                    // A hint and no label: a label, even one that never
                    // floats, takes room above the title and moves it off
                    // the check box's line. The field is graded as
                    // `row.titleField`, its hint is `row.titleHintText`.
                    : TextField(
                        controller: widget.controller,
                        focusNode: widget.focusNode,
                        // Locked, the title can still be selected and
                        // copied; the focus listener writes nothing.
                        readOnly: readOnly || !titleGrade.isInteractive,
                        decoration: InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          hintText: texts.text('row.titleHintText.label'),
                        ),
                        style: titleStyle,
                        // No rich-text toolbar binds to a title — it is a
                        // plain single-line string, and this is the whole editor
                        // for it.
                        // Exactly two commit paths, Enter and losing focus;
                        // a tap outside only takes the focus away. There is
                        // deliberately no `onEditingComplete` — it fires *in
                        // addition to* `onSubmitted` on a done action, so one
                        // keypress would run two writes and yield two
                        // inverses for a single user action.
                        onSubmitted: readOnly || !titleGrade.isInteractive
                            ? null
                            : (_) => _submit(),
                        onTapOutside: (_) => widget.focusNode.unfocus(),
                      ),
              ),
              if (!narrow)
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: constraints.maxWidth.isFinite
                        ? constraints.maxWidth * TomTodoRow._badgeShare
                        : double.infinity,
                  ),
                  child: TomTodoBadges(item: item),
                ),
              if (!readOnly || lockedTooltip != null)
                TomTodoRowMenu(
                  onDetails: widget.onDetails,
                  onPromote: widget.onPromote,
                  onArchive: widget.onArchive,
                  onDelete: widget.onDelete,
                  onCut: widget.onCut,
                  onCopy: widget.onCopy,
                  readOnlyTooltip: lockedTooltip,
                ),
              if (!readOnly && dragHandle != null) dragHandle,
              if (!readOnly && index != null)
                ReorderableDragStartListener(
                  index: index,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: Icon(Icons.drag_handle, size: 18),
                  ),
                ),
              // Locked, the handle stays where it was, greyed out and
              // outside the drag listener.
              if (lockedTooltip != null && index != null)
                locked(
                  Padding(
                    key: Key('todo-reorder-locked-${item.id}'),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Icon(
                      Icons.drag_handle,
                      size: 18,
                      color: Theme.of(context).disabledColor,
                    ),
                  ),
                ),
            ],
          );
          if (!narrow || !TomTodoBadges.hasAny(item)) return line;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              line,
              Padding(
                key: Key('tom-todo-badges-below-${item.id}'),
                // Under the title, past the checkbox.
                padding: const EdgeInsets.only(left: 48, bottom: 4),
                child: TomTodoBadges(item: item),
              ),
            ],
          );
        }),
      ),
    );
  }
}

/// [child] under [tooltip], or bare when there is none.
Widget _lockedIf(String? tooltip, Widget child) =>
    tooltip == null ? child : Tooltip(message: tooltip, child: child);

/// The row's menu: the details editor, promotion and deletion.
///
/// Short on purpose. The facets — status, priority, due date, estimate, tags,
/// description, dependencies — are edited in the details dialog; a menu that
/// listed every status and priority as its own entry grew to fifteen entries
/// and filled the window.
///
/// Each entry is an element of its own (`row.detailsMenuItem`, ...): graded
/// `none` it is left out, below `full` it is greyed out with the
/// not-permitted tooltip.
class TomTodoRowMenu extends TomStatelessWidget {
  TomTodoRowMenu({
    super.key,
    this.onDetails,
    this.onPromote,
    this.onArchive,
    this.onDelete,
    this.onCut,
    this.onCopy,
    this.readOnlyTooltip,
  });

  final VoidCallback? onDetails;
  final VoidCallback? onPromote;
  final VoidCallback? onArchive;
  final VoidCallback? onDelete;
  final VoidCallback? onCut;
  final VoidCallback? onCopy;

  /// Set while the user may only read the file: the entries that change it
  /// (Promote, Cut, Archive, Delete) are disabled and carry this tooltip;
  /// Details and Copy stay enabled.
  final String? readOnlyTooltip;

  @override
  Widget buildContent(BuildContext context) {
    final scope = TomScope.current;
    final texts = TomTexts(scope);
    final notPermitted = texts.text('common.notPermittedText.label');
    TomAuthState grade(String? path) => TomAuthorization.resolveAuth(path!);

    PopupMenuItem<void>? item(
      String key,
      VoidCallback? onTap,
      IconData icon,
      String? path,
      Widget label, {
      bool changes = false,
    }) {
      if (onTap == null) return null;
      final auth = grade(path);
      if (!auth.isVisible) return null;
      final refused = !auth.isInteractive
          ? notPermitted
          : (changes ? readOnlyTooltip : null);
      final Widget row = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16),
          const SizedBox(width: 8),
          Flexible(child: label),
        ],
      );
      return PopupMenuItem<void>(
        key: Key(key),
        enabled: refused == null,
        onTap: refused == null ? onTap : null,
        child: refused == null ? row : Tooltip(message: refused, child: row),
      );
    }

    return TomPopupMenuButton<void>(
      tomId: 'row.optionsSelect',
      icon: const Icon(Icons.more_horiz, size: 18),
      itemBuilder: (context) {
        final details = item(
          'tom-todo-details',
          onDetails,
          Icons.edit_note,
          TomCtr.resolvePath('row.detailsMenuItem', scope),
          TomText(
            tomId: 'row.detailsMenuItem',
            overflow: TextOverflow.ellipsis,
          ),
        );
        final promote = item(
          'tom-todo-promote',
          onPromote,
          Icons.call_split,
          TomCtr.resolvePath('row.promoteMenuItem', scope),
          TomText(
            tomId: 'row.promoteMenuItem',
            overflow: TextOverflow.ellipsis,
          ),
          changes: true,
        );
        final cut = item(
          'tom-todo-row-cut',
          onCut,
          Icons.content_cut,
          TomCtr.resolvePath('row.cutMenuItem', scope),
          TomText(tomId: 'row.cutMenuItem', overflow: TextOverflow.ellipsis),
          changes: true,
        );
        final copy = item(
          'tom-todo-row-copy',
          onCopy,
          Icons.content_copy,
          TomCtr.resolvePath('row.copyMenuItem', scope),
          TomText(tomId: 'row.copyMenuItem', overflow: TextOverflow.ellipsis),
        );
        final archive = item(
          'tom-todo-archive',
          onArchive,
          Icons.archive_outlined,
          TomCtr.resolvePath('row.archiveMenuItem', scope),
          TomText(
            tomId: 'row.archiveMenuItem',
            overflow: TextOverflow.ellipsis,
          ),
          changes: true,
        );
        final delete = item(
          'tom-todo-delete',
          onDelete,
          Icons.delete_outline,
          TomCtr.resolvePath('row.deleteMenuItem', scope),
          TomText(tomId: 'row.deleteMenuItem', overflow: TextOverflow.ellipsis),
          changes: true,
        );
        final first = [?details, ?promote];
        final transfer = [?cut, ?copy];
        final relocation = [?archive, ?delete];
        return [
          ...first,
          if (transfer.isNotEmpty) ...[
            if (first.isNotEmpty) const PopupMenuDivider(),
            ...transfer,
          ],
          if (relocation.isNotEmpty) ...[
            if (first.isNotEmpty || transfer.isNotEmpty)
              const PopupMenuDivider(),
            ...relocation,
          ],
        ];
      },
    );
  }
}
