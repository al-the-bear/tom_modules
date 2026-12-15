/// A board, projected: the cards each column shows now — pure, live, and
/// never persisted.
///
/// A board stores conditions and pins; the cards are recomputed from the item
/// source on every render. That is why a relative `due` window is safe to
/// write into a column, and why a card may stand in two condition columns at
/// once.
library;

import 'package:tom_query/tom_query.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import 'board.dart';
import 'board_source.dart';

/// What a card stands for.
enum BoardCardKind {
  /// A whole record.
  record,

  /// One item of a record.
  item,

  /// A pin that resolved to nothing. Shown, never removed: a pin outlives
  /// what it names being absent for a while.
  placeholder,
}

/// One card on a board.
class BoardCard {
  final BoardCardKind kind;
  final String recordId;
  final String? itemId;

  /// Null only for a placeholder.
  final BoardRecord? record;

  /// Set only for an item card.
  final BoardItem? boardItem;

  /// The record title resp. the item title.
  final String title;

  /// The pin text, for a placeholder.
  final String? rawReference;

  const BoardCard({
    required this.kind,
    required this.recordId,
    required this.title,
    this.itemId,
    this.record,
    this.boardItem,
    this.rawReference,
  });

  /// The item an item card stands for.
  TomItem? get item => boardItem?.item;

  /// Where an item card's item is stored (the host's tag).
  Object? get origin => boardItem?.origin;

  /// The record's labels.
  Set<String> get labels => record?.labels ?? const {};

  /// An item card's record title, shown as its origin line.
  String? get originTitle => kind == BoardCardKind.item ? record?.title : null;

  /// The anchor that would pin this card into a manual column.
  BoardAnchor get anchor => BoardAnchor(recordId: recordId, itemId: itemId);
}

/// One column with the cards projected into it.
class BoardColumnProjection {
  final BoardColumn column;
  final List<BoardCard> cards;

  const BoardColumnProjection({required this.column, required this.cards});
}

/// What a card sorts by under [key]; null sorts last.
typedef BoardSortValue = Object? Function(BoardCard card, MatchSortKey key);

/// The sort values every item board shares: `headline` the title, `due` and
/// `priority` the item's (priority by its order, not its name); null for any
/// other key, which a host answers in its own [BoardSortValue].
Object? boardSortValue(BoardCard card, MatchSortKey key) => switch (key.name) {
  'headline' || 'title' => card.title,
  'due' => card.item?.due,
  'priority' => card.item?.priority?.index,
  _ => null,
};

/// The whole board, projected.
class BoardProjection {
  final Board board;
  final List<BoardColumnProjection> columns;

  const BoardProjection({required this.board, required this.columns});

  /// Projects [board] over [source].
  ///
  /// [today] fixes the day relative `due` windows resolve against (default:
  /// the local date). [sortValue] answers what a card sorts by; the default
  /// knows the title, the due date and the priority.
  ///
  /// The rules: a manual column shows its pins in order, a pin naming nothing
  /// as a placeholder; a condition column shows the records (when its
  /// condition names no item facet) or the items (when it does) its condition
  /// selects, minus every card pinned in some manual column of the board, in
  /// its sort or the board's, else in source order; a condition that names
  /// nothing shows nothing — a column nobody configured yet is empty, not
  /// everything.
  static BoardProjection build({
    required Board board,
    required BoardSource source,
    DateTime? today,
    BoardSortValue sortValue = boardSortValue,
  }) {
    final now = today ?? DateTime.now();
    final day = DateTime.utc(now.year, now.month, now.day);

    // A pinned card leaves every condition column of the same board. Gathered
    // across all manual columns first: a condition column may precede the
    // manual column that claims one of its cards.
    final pinned = <BoardAnchor>{
      for (final column in board.columns)
        if (column.manual) ...column.order,
    };

    return BoardProjection(
      board: board,
      columns: [
        for (final column in board.columns)
          BoardColumnProjection(
            column: column,
            cards: column.manual
                ? _manualCards(source, column)
                : _conditionCards(
                    source: source,
                    column: column,
                    board: board,
                    pinned: pinned,
                    today: day,
                    sortValue: sortValue,
                  ),
          ),
      ],
    );
  }

  static List<BoardCard> _manualCards(BoardSource source, BoardColumn column) {
    // The `order` list is the order: a manual column is never sorted.
    return [for (final anchor in column.order) _resolve(source, anchor)];
  }

  static BoardCard _resolve(BoardSource source, BoardAnchor anchor) {
    final record = source.record(anchor.recordId);
    if (record == null) return placeholder(anchor);
    if (!anchor.isItem) return recordCard(record);
    final item = record.item(anchor.itemId!);
    return item == null ? placeholder(anchor) : itemCard(record, item);
  }

  static List<BoardCard> _conditionCards({
    required BoardSource source,
    required BoardColumn column,
    required Board board,
    required Set<BoardAnchor> pinned,
    required DateTime today,
    required BoardSortValue sortValue,
  }) {
    final condition = column.match!;
    // An empty condition selects nothing on a board. The evaluator's own
    // reading of an empty query ("no constraint") is right for a filter and
    // wrong for a column, where it would put every record in a column the
    // user has not configured yet.
    if (condition.isEmpty) return const [];
    final query = condition.lower(today: today);
    final cards = <BoardCard>[];
    for (final record in source.records) {
      if (!condition.hasItemFacets) {
        if (!query.matches(record.lookup)) continue;
        final card = recordCard(record);
        if (!pinned.contains(card.anchor)) cards.add(card);
        continue;
      }
      for (final item in record.items) {
        if (!query.matches(record.itemLookup(item.item))) continue;
        final card = itemCard(record, item);
        if (!pinned.contains(card.anchor)) cards.add(card);
      }
    }
    final key = column.sort ?? board.sort;
    if (key == null) return cards;
    return key
        .sorter<BoardCard>(
          value: (card) => sortValue(card, key),
          tieBreak: (card) => [card.recordId, card.itemId ?? ''],
        )
        .sorted(cards);
  }

  /// A card for the whole [record].
  static BoardCard recordCard(BoardRecord record) => BoardCard(
    kind: BoardCardKind.record,
    recordId: record.id,
    record: record,
    title: record.title,
  );

  /// A card for [item] of [record].
  static BoardCard itemCard(BoardRecord record, BoardItem item) => BoardCard(
    kind: BoardCardKind.item,
    recordId: record.id,
    itemId: item.id,
    record: record,
    boardItem: item,
    title: item.item.headline,
  );

  /// A card for a pin that names nothing.
  static BoardCard placeholder(BoardAnchor anchor) => BoardCard(
    kind: BoardCardKind.placeholder,
    recordId: anchor.recordId,
    itemId: anchor.itemId,
    title: anchor.encode(),
    rawReference: anchor.encode(),
  );
}
