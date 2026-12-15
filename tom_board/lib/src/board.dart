/// A board's definition: its columns, each a condition or a manual order.
///
/// A board stores conditions and pins, never cards: what it shows is
/// projected from an item source on every render ([BoardProjection]). How a
/// board is written to a file is its host's business; this is the model the
/// host reads it into.
library;

import 'package:tom_query/tom_query.dart';

/// A pinned card's reference: a record, or one item of a record.
///
/// Written `#<record-id>[!<item-id>]`: fragment-only, because a board pins
/// inside the scope it projects over, where record ids are unique.
class BoardAnchor {
  final String recordId;

  /// The pinned item; null pins the whole record.
  final String? itemId;

  const BoardAnchor({required this.recordId, this.itemId});

  bool get isItem => itemId != null;

  String encode() => '#$recordId${itemId == null ? '' : '!$itemId'}';

  static BoardAnchor parse(String reference) {
    if (!reference.startsWith('#')) {
      throw FormatException(
        'A board anchor must be fragment-only and start with "#": "$reference"',
      );
    }
    final body = reference.substring(1);
    if (body.isEmpty) {
      throw FormatException(
        'Board anchor has an empty record id: "$reference"',
      );
    }
    final bang = body.indexOf('!');
    if (bang < 0) return BoardAnchor(recordId: body);
    final recordId = body.substring(0, bang);
    final itemId = body.substring(bang + 1);
    if (recordId.isEmpty || itemId.isEmpty) {
      throw FormatException('Board anchor has an empty id part: "$reference"');
    }
    return BoardAnchor(recordId: recordId, itemId: itemId);
  }

  @override
  bool operator ==(Object other) =>
      other is BoardAnchor &&
      other.recordId == recordId &&
      other.itemId == itemId;

  @override
  int get hashCode => Object.hash(recordId, itemId);

  @override
  String toString() => encode();
}

/// A manual column's target day — a milestone its pinned items work towards.
class BoardMilestone {
  /// UTC midnight of the target day.
  final DateTime target;

  BoardMilestone({required DateTime target})
    : target = DateTime.utc(target.year, target.month, target.day);

  @override
  bool operator ==(Object other) =>
      other is BoardMilestone && other.target == target;

  @override
  int get hashCode => target.hashCode;
}

/// One column: a **condition** column (cards its `match:` selects, sorted) or
/// a **manual** one (the cards pinned to it, in their order) — never both,
/// never neither. The two constructors carry that rule.
class BoardColumn {
  String name;

  /// The condition; null on a manual column.
  MatchCondition? match;

  /// The column's sort; null falls back to the board's, then source order.
  MatchSortKey? sort;

  /// A manual column's pins, in order.
  List<BoardAnchor> order;

  /// A manual column's milestone, if it has one.
  BoardMilestone? milestone;

  BoardColumn.condition({
    required this.name,
    required MatchCondition this.match,
    this.sort,
  }) : order = [],
       milestone = null;

  BoardColumn.manual({
    required this.name,
    List<BoardAnchor>? order,
    this.milestone,
  }) : match = null,
       sort = null,
       order = order ?? [];

  bool get manual => match == null;
}

/// A board: its columns and its default sort.
class Board {
  /// The sort of a condition column that has none of its own; null is source
  /// order.
  MatchSortKey? sort;

  List<BoardColumn> columns;

  Board({this.sort, List<BoardColumn>? columns}) : columns = columns ?? [];

  /// The manual column [anchor] is pinned in, or null.
  int? manualColumnOf(BoardAnchor anchor) {
    for (var i = 0; i < columns.length; i++) {
      if (columns[i].manual && columns[i].order.contains(anchor)) return i;
    }
    return null;
  }

  /// Pins [anchor] into manual column [column] at [at] (default: the end),
  /// moving it out of the manual column it was in — an anchor is pinned in at
  /// most one place, so a pin is one edit of the board.
  void pin(BoardAnchor anchor, {required int column, int? at}) {
    final target = columns[column];
    if (!target.manual) {
      throw ArgumentError.value(
        column,
        'column',
        'Column "${target.name}" is a condition column; only a manual column '
            'pins a card',
      );
    }
    var index = at ?? target.order.length;
    final existing = target.order.indexOf(anchor);
    if (existing >= 0 && existing < index) index -= 1;
    for (final c in columns) {
      if (c.manual) c.order.remove(anchor);
    }
    target.order.insert(index.clamp(0, target.order.length), anchor);
  }

  /// Refuses a board that pins one anchor twice — in one column or in two.
  void checkAnchorsUnique() {
    final seen = <BoardAnchor, String>{};
    for (final column in columns) {
      if (!column.manual) continue;
      for (final anchor in column.order) {
        final first = seen[anchor];
        if (first != null) {
          throw FormatException(
            'Board anchor ${anchor.encode()} is pinned in '
            '${first == column.name ? 'column "$first" twice' : 'both "$first" and "${column.name}"'}; '
            'a reference may appear in at most one manual column.',
          );
        }
        seen[anchor] = column.name;
      }
    }
  }
}
