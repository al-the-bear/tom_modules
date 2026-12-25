/// The kanban board widget over a [BoardProjection].
///
/// The widget renders the projection it is given and keeps no card list of
/// its own: the host projects again on every build, which is what makes a
/// relative `due` window and a condition-directed drop both correct without a
/// refresh step. The board's storage and the items' writes are the host's,
/// through callbacks: the widget plans, asks and reports, and changes
/// nothing itself.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_board/tom_board.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_query/tom_query.dart';
import 'package:tom_todo_ui/tom_todo_ui.dart';
import 'package:tom_ui_support/tom_ui_support.dart';

import 'board_dialogs.dart';

/// What a card drag carries: the card, the column it came from and the board
/// it started on.
///
/// An interface, so a host's drag can be something else as well — a transfer
/// another list of the host accepts — and still be a card of this board.
abstract interface class BoardCardDrag {
  /// The dragged card.
  BoardCard get card;

  /// The column the drag started in.
  int get fromColumn;

  /// The board the drag started on; a board's own targets take only its own
  /// cards.
  Object? get owner;
}

/// The drag a board makes when its host makes none.
class BoardCardDragData implements BoardCardDrag {
  const BoardCardDragData(this.card, this.fromColumn, {this.owner});

  @override
  final BoardCard card;

  @override
  final int fromColumn;

  @override
  final Object? owner;
}

/// A host's drag for [card] from [column]; [owner] is the board, to be
/// returned as [BoardCardDrag.owner].
typedef BoardCardDragFactory =
    BoardCardDrag Function(BoardCard card, int column, Object owner);

/// An entry a host adds to a card's menu: [value] comes back through
/// [TomBoardView.onCardMenuSelected].
class TomBoardCardMenuEntry {
  const TomBoardCardMenuEntry({
    required this.value,
    required this.child,
    this.key,
  });

  final String value;

  /// The entry's caption, the host's own text.
  final Widget child;
  final Key? key;
}

/// What a host does through a board that is not a callback of its own: the
/// non-drag move of a card, for a host that offers it in a menu of its own.
class TomBoardController {
  _TomBoardViewState? _state;

  /// Asks where [card], in column [column], goes and moves it there, as a
  /// drag would.
  Future<void> moveCard(BoardCard card, int column) =>
      _state?._moveCardPrompt(card, column) ?? Future<void>.value();
}

/// The kanban board.
///
/// Columns render [projection]; a column is a condition column (the cards
/// its condition selects, sorted) or a manual one (the cards pinned to it,
/// in their order). Dragging a card onto a manual column pins it; onto a
/// condition column it is planned with [BoardDrop.plan] and, when the item
/// can be made to match, handed to [onApplyDrop]. Column management (add,
/// rename, convert, delete, sort, reorder, edit the condition, pin a record)
/// goes through [onEditBoard]. A [readOnly] board shows its columns and
/// moves nothing; so does one whose moving is not granted (`card.moveMenuItem`
/// below `read`).
class TomBoardView extends TomStatefulWidget {
  TomBoardView({
    super.key,
    required this.projection,
    required this.grammar,
    this.facets = const [],
    this.sortKeys = const [],
    this.readOnly = false,
    this.today,
    this.onEditBoard,
    this.onApplyDrop,
    this.refuseConditionDrop,
    this.onOpenCard,
    this.pinCandidates,
    this.describeRecord,
    this.knownValues,
    this.dragOf,
    this.cardMenuEntries,
    this.onCardMenuSelected,
    this.onCardMenu,
    this.onFocusCard,
    this.controller,
    this.toolbar = const [],
    this.wrapColumns,
    this.recordLeading,
    this.itemBadges,
    this.onRefuse,
  });

  /// The board as projected now.
  final BoardProjection projection;

  /// The grammar the board's conditions are written in.
  final MatchGrammar grammar;

  /// The condition editor's rows, in order.
  final List<TomBoardFacetRow> facets;

  /// The sort keys a condition column may choose.
  final List<MatchSortKey> sortKeys;

  final bool readOnly;

  /// Fixes the day relative `due` windows resolve against; default today.
  final DateTime? today;

  /// Applies an edit of the board's columns: the host loads its board, runs
  /// [edit] on it and stores it, as one write named [label]. Null: the
  /// columns cannot be changed here.
  final void Function(String label, void Function(Board board) edit)?
  onEditBoard;

  /// Applies an accepted condition-directed drop of [card] into column
  /// [column]: [plan]'s change on the item, where the host stores it, and
  /// the un-pin from every manual column (`Board.columns[*].order`), as one
  /// write. Null: a card is only pinned, never moved into a condition column.
  final Future<void> Function(BoardCard card, int column, BoardDropPlan plan)?
  onApplyDrop;

  /// A host's refusal of a condition-directed drop before it is planned (the
  /// item is stored where this board cannot write); null lets it through.
  final String? Function(BoardCard card)? refuseConditionDrop;

  /// Opens [card] — the host's own view of the record or item.
  final ValueChanged<BoardCard>? onOpenCard;

  /// The records "Pin…" offers; null leaves the entry out.
  final List<BoardRecord> Function()? pinCandidates;

  /// A record's second line in the pin picker.
  final String Function(BoardRecord record)? describeRecord;

  /// Values per facet the condition editor offers beside a row's choices.
  final Map<String, Set<String>> Function()? knownValues;

  /// The drag a card starts; null makes a [BoardCardDragData].
  final BoardCardDragFactory? dragOf;

  /// Entries a host adds to a card's menu.
  final List<TomBoardCardMenuEntry> Function(BoardCard card)? cardMenuEntries;

  /// A host entry of a card's menu was chosen.
  final void Function(BoardCard card, int column, String value)?
  onCardMenuSelected;

  /// A host that draws the card's menu itself, at [at]: answers whether it
  /// did; when not, the board draws its own.
  final Future<bool> Function(BoardCard card, int column, Offset at)?
  onCardMenu;

  /// The card the user is on, for a host that acts on it.
  final void Function(BoardCard card, int column)? onFocusCard;

  final TomBoardController? controller;

  /// Widgets after "Add column" in the board's tool bar.
  final List<Widget> toolbar;

  /// Wraps the column list: a host's drop zone for drags from elsewhere.
  final Widget Function(Widget columns)? wrapColumns;

  /// The leading icon of a record card.
  final Widget Function(BoardCard card)? recordLeading;

  /// The badges of an item card; default [TomTodoBadges].
  final Widget Function(BoardCard card)? itemBadges;

  /// Reports a refused move; default a notice.
  final ValueChanged<String>? onRefuse;

  /// The height the columns take where nothing bounds the board: a
  /// horizontal list of vertical lists has no intrinsic height, so the
  /// unbounded arm is a band rather than a shrink-wrap.
  static const double embeddedHeight = 360;

  @override
  State<TomBoardView> createState() => _TomBoardViewState();
}

class _TomBoardViewState extends TomState<TomBoardView> {
  /// The texts outside widgets: refusals.
  late final TomTexts texts = TomTexts(widget.constructionScope);

  /// The path whose grade governs moving cards: dragging and "Move to…".
  late final String _movePath = TomCtr.resolvePath(
    'card.moveMenuItem',
    widget.constructionScope,
  )!;

  /// The horizontal scroll of the column list, shared with its scrollbar.
  final ScrollController _columnScroll = ScrollController();

  Board get _board => widget.projection.board;

  bool get _canEdit => !widget.readOnly && widget.onEditBoard != null;

  bool get _canMove =>
      !widget.readOnly && TomAuthorization.resolveAuth(_movePath).isInteractive;

  @override
  void initState() {
    super.initState();
    widget.controller?._state = this;
  }

  @override
  void didUpdateWidget(TomBoardView old) {
    super.didUpdateWidget(old);
    if (!identical(old.controller, widget.controller)) {
      if (identical(old.controller?._state, this)) {
        old.controller!._state = null;
      }
      widget.controller?._state = this;
    }
  }

  @override
  void dispose() {
    if (identical(widget.controller?._state, this)) {
      widget.controller!._state = null;
    }
    _columnScroll.dispose();
    super.dispose();
  }

  void _edit(String label, void Function(Board board) edit) {
    if (!_canEdit) return;
    widget.onEditBoard!(label, edit);
  }

  void _refuse(String message) {
    final report = widget.onRefuse;
    if (report != null) {
      report(message);
      return;
    }
    tomShowNotice(
      ScaffoldMessenger.maybeOf(context),
      kind: 'board-refused',
      message: message,
    );
  }

  BoardCardDrag _dragOf(BoardCard card, int column) =>
      widget.dragOf?.call(card, column, this) ??
      BoardCardDragData(card, column, owner: this);

  bool _owns(BoardCardDrag drag) => identical(drag.owner, this);

  // ── moving cards ──────────────────────────────────────────────────────

  /// Drops [drag] onto column [target] at [at] (an index into that column's
  /// cards, or null for the end).
  void _drop(BoardCardDrag drag, int target, int? at) {
    if (!_canMove) return;
    final column = _board.columns[target];
    if (column.manual) {
      // A pin is an anchor insert, not an item edit; a card pinned anywhere
      // on the board moves (an anchor is pinned in at most one place).
      _edit(
        texts.text('history.pinCardMessage.text'),
        (board) => board.pin(drag.card.anchor, column: target, at: at),
      );
      return;
    }
    if (drag.fromColumn == target) {
      // A condition column has no order of its own to drop into: its sort
      // places every card. Said, rather than swallowed.
      final sort = column.sort ?? _board.sort;
      _refuse(
        texts.text(
          'refusals.ownOrderMessage.text',
          params: {'column': column.name, 'sort': sort?.name},
        ),
      );
      return;
    }
    unawaited(_applyDrop(drag.card, target));
  }

  Future<void> _applyDrop(BoardCard card, int target) async {
    final column = _board.columns[target];
    if (card.kind != BoardCardKind.item || card.item == null) {
      _refuse(texts.text('refusals.onlyItemsMessage.text'));
      return;
    }
    if (widget.refuseConditionDrop?.call(card) case final reason?) {
      _refuse(reason);
      return;
    }
    final record = card.record;
    final apply = widget.onApplyDrop;
    if (record == null || apply == null) return;
    final plan = BoardDrop.plan(
      column: column,
      item: card.item!,
      record: record,
      today: widget.today,
    );
    if (!plan.accepted) {
      _refuse(_refusal(plan.refusal!, column));
      return;
    }
    await apply(card, target, plan);
  }

  String _refusal(BoardDropRefusal refusal, BoardColumn column) =>
      switch (refusal) {
        BoardDropRefusal.manualColumn => texts.text(
          'refusals.manualColumnMessage.text',
        ),
        BoardDropRefusal.noCondition => texts.text(
          'refusals.noConditionMessage.text',
          params: {'column': column.name},
        ),
        BoardDropRefusal.stillNoMatch => texts.text(
          'refusals.stillNoMatchMessage.text',
          params: {'column': column.name},
        ),
      };

  /// The non-drag move: pick a column, then the same drop a drag makes.
  Future<void> _moveCardPrompt(BoardCard card, int column) async {
    if (!_canMove) return;
    final target = await showTomBoardMoveDialog(
      context,
      board: _board,
      card: card,
      from: column,
    );
    if (target == null || !mounted) return;
    _drop(_dragOf(card, column), target, null);
  }

  void _focus(BoardCard card, int column) {
    if (widget.readOnly) return;
    widget.onFocusCard?.call(card, column);
  }

  Future<void> _showCardMenu(BoardCard card, int column, Offset at) async {
    if (widget.readOnly) return;
    _focus(card, column);
    final host = widget.onCardMenu;
    if (host != null && await host(card, column, at)) return;
    if (!mounted) return;
    final entries = widget.cardMenuEntries?.call(card) ?? const [];
    // A menu with nothing in it is not opened at all.
    if (!_canMove && entries.isEmpty) return;
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final chosen = await widget.constructionScope.runInScope(
      () => showMenu<String>(
        context: context,
        position: RelativeRect.fromRect(
          at & const Size(1, 1),
          Offset.zero & overlay.size,
        ),
        items: [
          if (_canMove)
            TomPopupMenuItem<String>(
              key: const Key('tom-board-card-move'),
              tomId: 'card.moveMenuItem',
              value: _moveValue,
              child: TomText(tomId: 'card.moveMenuItem'),
            ),
          for (final entry in entries)
            PopupMenuItem<String>(
              key: entry.key,
              value: entry.value,
              child: entry.child,
            ),
        ],
      ),
    );
    if (!mounted || chosen == null) return;
    if (chosen == _moveValue) {
      await _moveCardPrompt(card, column);
    } else {
      widget.onCardMenuSelected?.call(card, column, chosen);
    }
  }

  static const _moveValue = 'tom-board-move';

  // ── column management ─────────────────────────────────────────────────

  Future<void> _addColumn() async {
    final name = await showTomBoardColumnNameDialog(context);
    if (name == null) return;
    _edit(
      texts.text('history.addColumnMessage.text'),
      (board) => board.columns.add(BoardColumn.manual(name: name)),
    );
  }

  Future<void> _renameColumn(int index) async {
    final name = await showTomBoardColumnNameDialog(
      context,
      initial: _board.columns[index].name,
    );
    if (name == null) return;
    _edit(
      texts.text('history.renameColumnMessage.text'),
      (b) => b.columns[index].name = name,
    );
  }

  Future<void> _deleteColumn(int index) async {
    final confirmed = await showTomBoardDeleteColumnDialog(
      context,
      column: _board.columns[index],
    );
    if (!confirmed) return;
    _edit(
      texts.text('history.deleteColumnMessage.text'),
      (b) => b.columns.removeAt(index),
    );
  }

  Future<void> _convertColumn(int index) async {
    final column = _board.columns[index];
    final toManual = !column.manual;
    final confirmed = await showTomBoardConvertColumnDialog(
      context,
      column: column,
    );
    if (!confirmed) return;
    _edit(texts.text('history.convertColumnMessage.text'), (b) {
      final old = b.columns[index];
      b.columns[index] = toManual
          ? BoardColumn.manual(name: old.name)
          : BoardColumn.condition(
              name: old.name,
              match: widget.grammar.condition(),
            );
    });
  }

  void _setColumnSort(int index, MatchSortKey? sort) => _edit(
    texts.text('history.sortColumnMessage.text'),
    (b) => b.columns[index].sort = sort,
  );

  void _moveColumn(int from, int to) =>
      _edit(texts.text('history.reorderColumnsMessage.text'), (b) {
        final at = to > from ? to - 1 : to;
        b.columns.insert(
          at.clamp(0, b.columns.length - 1),
          b.columns.removeAt(from),
        );
      });

  Future<void> _editCondition(int index) async {
    final column = _board.columns[index];
    final edited = await showTomBoardConditionEditor(
      context,
      column: column.name,
      initial: column.match!,
      rows: widget.facets,
      known: widget.knownValues?.call() ?? const {},
    );
    if (edited == null) return;
    _edit(
      texts.text('history.editConditionMessage.text'),
      (b) => b.columns[index].match = edited,
    );
  }

  Future<void> _pinRecord(int index) async {
    final candidates = widget.pinCandidates;
    if (candidates == null) return;
    final board = _board;
    final picked = await showTomBoardPinPicker(
      context,
      column: board.columns[index].name,
      records: candidates(),
      describe: widget.describeRecord,
      pinnedIn: (recordId) {
        final at = board.manualColumnOf(BoardAnchor(recordId: recordId));
        return at == null ? null : board.columns[at].name;
      },
    );
    if (picked == null) return;
    _edit(
      texts.text('history.pinRecordMessage.text'),
      (b) => b.pin(BoardAnchor(recordId: picked), column: index),
    );
  }

  // ── build ─────────────────────────────────────────────────────────────

  @override
  Widget buildContent(BuildContext context) => LayoutBuilder(
    // Layout builds outside the zone: the scope is entered again so the
    // widgets made here read their texts under the board's path.
    builder: (context, constraints) =>
        widget.constructionScope.runInScope(() => _layout(constraints)),
  );

  Widget _layout(BoxConstraints constraints) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      if (!widget.readOnly)
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          // A wrap: at a phone's width with large text the tool bar does
          // not fit one line.
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (widget.onEditBoard != null)
                TomTextButton(
                  key: const Key('tom-board-add-column'),
                  tomId: 'board.addColumnButton',
                  icon: const Icon(Icons.add),
                  onPressed: _addColumn,
                ),
              ...widget.toolbar,
            ],
          ),
        ),
      _fill(
        bounded: constraints.hasBoundedHeight,
        child: widget.wrapColumns?.call(_columns()) ?? _columns(),
      ),
    ],
  );

  Widget _fill({required bool bounded, required Widget child}) => bounded
      ? Expanded(child: child)
      : SizedBox(height: TomBoardView.embeddedHeight, child: child);

  // A read-only board is usually narrower than its columns, and nobody hovers
  // a view to find out it scrolls: its scrollbar is always drawn.
  Widget _columns() => Scrollbar(
    key: const Key('tom-board-scrollbar'),
    controller: _columnScroll,
    thumbVisibility: widget.readOnly,
    child: ListView.builder(
      controller: _columnScroll,
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.all(8),
      itemCount: widget.projection.columns.length,
      itemBuilder: (context, index) => _column(index),
    ),
  );

  Widget _column(int index) {
    final projection = widget.projection.columns[index];
    final canMove = _canMove;
    return widget.constructionScope.runInScope(
      () => _BoardColumnView(
        key: ValueKey('column-$index-${projection.column.name}'),
        index: index,
        projection: projection,
        editable: _canEdit,
        movable: canMove,
        sortKeys: widget.sortKeys,
        pinnable: widget.pinCandidates != null,
        onDropCard: (drag, at) => _drop(drag, index, at),
        dragOf: (card) => _dragOf(card, index),
        owns: _owns,
        onMoveColumn: (from) => _moveColumn(from, index),
        onRename: () => _renameColumn(index),
        onDelete: () => _deleteColumn(index),
        onConvert: () => _convertColumn(index),
        onEditCondition: () => _editCondition(index),
        onPin: () => _pinRecord(index),
        onSort: (key) => _setColumnSort(index, key),
        onOpenCard: (card) {
          _focus(card, index);
          widget.onOpenCard?.call(card);
        },
        onCardMenu: widget.readOnly
            ? null
            : (card, at) => _showCardMenu(card, index, at),
        recordLeading: widget.recordLeading,
        itemBadges: widget.itemBadges,
      ),
    );
  }
}

class _BoardColumnView extends TomStatelessWidget {
  _BoardColumnView({
    super.key,
    required this.index,
    required this.projection,
    required this.editable,
    required this.movable,
    required this.sortKeys,
    required this.pinnable,
    required this.onDropCard,
    required this.onMoveColumn,
    required this.onRename,
    required this.onDelete,
    required this.onConvert,
    required this.onEditCondition,
    required this.onPin,
    required this.onSort,
    required this.onOpenCard,
    required this.dragOf,
    required this.owns,
    this.onCardMenu,
    this.recordLeading,
    this.itemBadges,
  });

  final int index;
  final BoardColumnProjection projection;
  final bool editable;
  final bool movable;
  final List<MatchSortKey> sortKeys;
  final bool pinnable;
  final void Function(BoardCardDrag drag, int? at) onDropCard;
  final ValueChanged<int> onMoveColumn;
  final VoidCallback onRename;
  final VoidCallback onDelete;
  final VoidCallback onConvert;
  final VoidCallback onEditCondition;
  final VoidCallback onPin;
  final ValueChanged<MatchSortKey?> onSort;
  final ValueChanged<BoardCard> onOpenCard;
  final BoardCardDrag Function(BoardCard card) dragOf;
  final bool Function(BoardCardDrag drag) owns;
  final void Function(BoardCard card, Offset at)? onCardMenu;
  final Widget Function(BoardCard card)? recordLeading;
  final Widget Function(BoardCard card)? itemBadges;

  static const double _width = 280;

  @override
  Widget buildContent(BuildContext context) {
    final cards = projection.cards;
    // The card list builds outside the zone; its tiles are made in the
    // column's scope.
    final scope = TomScope.current;
    return Container(
      width: _width,
      margin: const EdgeInsets.only(right: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(context, projection.column, cards.length),
          Expanded(
            child: DragTarget<BoardCardDrag>(
              onWillAcceptWithDetails: (details) =>
                  movable && owns(details.data),
              onAcceptWithDetails: (details) => onDropCard(details.data, null),
              builder: (context, candidate, _) => Container(
                color: candidate.isEmpty
                    ? null
                    : Theme.of(
                        context,
                      ).colorScheme.primary.withValues(alpha: 0.08),
                child: ListView.builder(
                  padding: const EdgeInsets.all(6),
                  itemCount: cards.length,
                  itemBuilder: (context, i) => scope.runInScope(
                    () => _CardTile(
                      card: cards[i],
                      draggable: movable,
                      drag: () => dragOf(cards[i]),
                      owns: owns,
                      onTap: () => onOpenCard(cards[i]),
                      onMenu: switch (onCardMenu) {
                        final menu? => (at) => menu(cards[i], at),
                        null => null,
                      },
                      onDropBefore: movable
                          ? (drag) => onDropCard(drag, i)
                          : null,
                      recordLeading: recordLeading,
                      itemBadges: itemBadges,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(BuildContext context, BoardColumn column, int count) {
    final label = Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
      child: Row(
        children: [
          if (column.manual)
            const Padding(
              padding: EdgeInsets.only(right: 4),
              child: Icon(Icons.push_pin_outlined, size: 14),
            ),
          Expanded(
            child: Text(
              column.name,
              style: const TextStyle(fontWeight: FontWeight.bold),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Text(count.toString(), style: Theme.of(context).textTheme.bodySmall),
          if (editable) _menu(column),
        ],
      ),
    );

    if (!editable) return label;

    // The header is both the column's drag handle and its drop target — the
    // gesture that reorders columns.
    return DragTarget<int>(
      onAcceptWithDetails: (details) => onMoveColumn(details.data),
      builder: (context, candidate, _) => Draggable<int>(
        data: index,
        feedback: Material(
          elevation: 4,
          child: SizedBox(width: _width, child: label),
        ),
        childWhenDragging: Opacity(opacity: 0.4, child: label),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(
                width: 3,
                color: candidate.isEmpty
                    ? Colors.transparent
                    : Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
          child: label,
        ),
      ),
    );
  }

  Widget _menu(BoardColumn column) => TomPopupMenuButton<String>(
    key: const Key('tom-board-column-options'),
    tomId: 'column.optionsSelect',
    icon: const Icon(Icons.more_vert, size: 18),
    onSelected: (value) => switch (value) {
      _rename => onRename(),
      _delete => onDelete(),
      _convert => onConvert(),
      _condition => onEditCondition(),
      _pin => onPin(),
      _sourceOrder => onSort(null),
      _ => onSort(MatchSortKey.parse(value, sortKeys)),
    },
    itemBuilder: (context) => [
      TomPopupMenuItem(
        tomId: 'column.renameMenuItem',
        value: _rename,
        child: TomText(tomId: 'column.renameMenuItem'),
      ),
      if (column.manual && pinnable)
        TomPopupMenuItem(
          key: const Key('tom-board-pin'),
          tomId: 'column.pinMenuItem',
          value: _pin,
          child: TomText(tomId: 'column.pinMenuItem'),
        ),
      if (!column.manual)
        TomPopupMenuItem(
          key: const Key('tom-board-edit-condition'),
          tomId: 'column.conditionMenuItem',
          value: _condition,
          child: TomText(tomId: 'column.conditionMenuItem'),
        ),
      if (column.manual)
        TomPopupMenuItem(
          tomId: 'column.toConditionMenuItem',
          value: _convert,
          child: TomText(tomId: 'column.toConditionMenuItem'),
        )
      else
        TomPopupMenuItem(
          tomId: 'column.toManualMenuItem',
          value: _convert,
          child: TomText(tomId: 'column.toManualMenuItem'),
        ),
      TomPopupMenuItem(
        tomId: 'column.deleteMenuItem',
        value: _delete,
        child: TomText(tomId: 'column.deleteMenuItem'),
      ),
      if (!column.manual) ...[
        const PopupMenuDivider(),
        TomPopupMenuItem(
          tomId: 'column.sourceOrderMenuItem',
          value: _sourceOrder,
          child: TomText(tomId: 'column.sourceOrderMenuItem'),
        ),
        for (final key in sortKeys)
          TomPopupMenuItem(
            tomId: 'column.sortMenuItem',
            value: key.name,
            child: TomText(
              tomId: 'column.sortMenuItem',
              params: {'key': key.name},
            ),
          ),
      ],
    ],
  );

  static const _rename = 'tom-board-rename';
  static const _delete = 'tom-board-delete';
  static const _convert = 'tom-board-convert';
  static const _condition = 'tom-board-condition';
  static const _pin = 'tom-board-pin';
  static const _sourceOrder = 'tom-board-source-order';
}

class _CardTile extends TomStatelessWidget {
  _CardTile({
    required this.card,
    required this.draggable,
    required this.onTap,
    required this.onDropBefore,
    required this.drag,
    required this.owns,
    this.onMenu,
    this.recordLeading,
    this.itemBadges,
  });

  final BoardCard card;
  final bool draggable;
  final VoidCallback onTap;
  final void Function(BoardCardDrag drag)? onDropBefore;
  final BoardCardDrag Function() drag;
  final bool Function(BoardCardDrag drag) owns;

  /// Opens the card's context menu at a global position.
  final ValueChanged<Offset>? onMenu;
  final Widget Function(BoardCard card)? recordLeading;
  final Widget Function(BoardCard card)? itemBadges;

  @override
  Widget buildContent(BuildContext context) {
    final body = _body(context);
    if (!draggable) return body;

    final draggableCard = Draggable<BoardCardDrag>(
      data: drag(),
      feedback: Material(
        elevation: 6,
        child: SizedBox(width: 260, child: body),
      ),
      childWhenDragging: Opacity(opacity: 0.35, child: body),
      child: body,
    );

    final onDrop = onDropBefore;
    if (onDrop == null) return draggableCard;
    return DragTarget<BoardCardDrag>(
      onWillAcceptWithDetails: (details) => owns(details.data),
      onAcceptWithDetails: (details) => onDrop(details.data),
      builder: (context, candidate, _) => Container(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              width: 2,
              color: candidate.isEmpty
                  ? Colors.transparent
                  : Theme.of(context).colorScheme.primary,
            ),
          ),
        ),
        child: draggableCard,
      ),
    );
  }

  Widget _body(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: ValueKey(card.anchor.encode()),
      margin: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        onTap: onTap,
        onSecondaryTapDown: switch (onMenu) {
          final menu? => (details) => menu(details.globalPosition),
          null => null,
        },
        onLongPress: switch (onMenu) {
          final menu? => () {
            final box = context.findRenderObject() as RenderBox?;
            menu(
              box == null
                  ? Offset.zero
                  : box.localToGlobal(box.size.center(Offset.zero)),
            );
          },
          null => null,
        },
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: switch (card.kind) {
              // A placeholder is rendered, never removed: the pin may resolve
              // again, and a board that quietly dropped it would lose the
              // user's ordering.
              BoardCardKind.placeholder => _placeholder(theme),
              BoardCardKind.item => _item(theme),
              BoardCardKind.record => _record(),
            },
          ),
        ),
      ),
    );
  }

  List<Widget> _placeholder(ThemeData theme) => [
    Row(
      children: [
        Icon(
          Icons.link_off,
          size: 14,
          color: theme.colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 4),
        Expanded(
          child: TomText(
            tomId: 'card.unresolvedText',
            style: theme.textTheme.bodySmall?.copyWith(
              fontStyle: FontStyle.italic,
            ),
          ),
        ),
      ],
    ),
    Text(
      card.rawReference ?? '',
      style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
    ),
  ];

  List<Widget> _item(ThemeData theme) {
    final item = card.item!;
    final origin = card.originTitle;
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            item.isDone ? Icons.check_box : Icons.check_box_outline_blank,
            size: 16,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              card.title,
              style: item.isDone
                  ? const TextStyle(decoration: TextDecoration.lineThrough)
                  : null,
            ),
          ),
        ],
      ),
      const SizedBox(height: 4),
      itemBadges?.call(card) ?? TomTodoBadges(item: item),
      if (origin != null && origin.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            origin,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
          ),
        ),
    ];
  }

  List<Widget> _record() => [
    Row(
      children: [
        if (recordLeading case final leading?) ...[
          leading(card),
          const SizedBox(width: 6),
        ],
        Expanded(child: Text(card.title)),
      ],
    ),
    if (card.labels.isNotEmpty)
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Wrap(
          spacing: 4,
          children: [
            for (final label in card.labels)
              Chip(
                label: Text(label, style: const TextStyle(fontSize: 10)),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
          ],
        ),
      ),
  ];
}
