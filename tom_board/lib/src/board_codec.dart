/// A board as a kanban body (Webwork D8 §5): the `match:` facets a condition
/// column is written in, the sort keys, and the codec between the body's
/// mapping and a [Board].
///
/// The body is read and written in the D8 §5.1 key order, byte for byte as it
/// was read, so every application that edits a board document writes the
/// same body.
library;

import 'package:tom_query/tom_query.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import 'board.dart';
import 'board_source.dart';

// ── D8 §5.3 sort keys ─────────────────────────────────────────────────────

/// Board sort keys (D8 §5.3), as `tom_query` sort keys. Absent = source order.
///
/// Direction is a **property of the key**, not a user choice: the format fixes
/// "critical > high > medium > low" and "newest first", so a `descending`
/// flag on the body would be a second way to say something the key already
/// says — and a way to say it wrongly.
abstract final class BoardSortKeys {
  static const headline = MatchSortKey('headline', caseInsensitive: true);
  static const due = MatchSortKey('due');
  static const priority = MatchSortKey('priority', descending: true);
  static const created = MatchSortKey('created', descending: true);
  static const updated = MatchSortKey('updated', descending: true);

  static const values = [headline, due, priority, created, updated];

  static MatchSortKey parse(String name) => MatchSortKey.parse(name, values);
}

// ── D8 §5.2 `match:` conditions ───────────────────────────────────────────

/// The facet names of the D8 §5.2 `match:` grammar, which are also the
/// property keys the lowered query reads. A lookup that guessed a key name
/// would fail silently (an unknown key reads as unset, which reads as "no
/// match"), so the names are stated once.
abstract final class BoardMatchKey {
  static const type = 'type';
  static const category = 'category';
  static const status = 'status';
  static const priority = 'priority';
  static const due = 'due';

  /// D19 §3.3's item facet: the todo items whose `tags` include a listed
  /// value. It lowers onto the item's own `tags` property
  /// ([BoardItemKeys.tags]).
  static const tag = 'tag';
}

/// The D8 §5.2 `match:` grammar: the board's facets over `tom_query`'s
/// [MatchGrammar], which parses, validates, re-encodes and lowers them.
///
/// The table says which facets there are, in the D8 §5.1 order with D19's
/// `tag` last; that a `type` names an item type and a `status` / `priority` a
/// todo's; that `category` matches below a path; that `type`, `status`,
/// `priority`, `due` and `tag` filter a record's items (what makes a column
/// an item-card column, D8 §6.2); and that `due: overdue` holds only on items
/// not in the done group — the open statuses, a todo group being no work.
final MatchGrammar boardMatchGrammar = MatchGrammar([
  MatchValueFacet(
    BoardMatchKey.type,
    item: true,
    check: (v) =>
        (TomItemType.tryWire(v) ??
                (throw FormatException('Unknown item type: "$v"')))
            .wire,
  ),
  const MatchValueFacet(BoardMatchKey.category, hierarchical: true),
  MatchValueFacet(
    BoardMatchKey.status,
    item: true,
    check: (v) => TomTodoStatus.fromWire(v).wire,
  ),
  MatchValueFacet(
    BoardMatchKey.priority,
    item: true,
    check: (v) => TomTodoPriority.fromWire(v).wire,
  ),
  MatchDateFacet(
    BoardMatchKey.due,
    item: true,
    overdueAlso: {
      BoardMatchKey.status: [
        for (final s in TomTodoStatus.values)
          if (s != TomTodoStatus.completed &&
              s != TomTodoStatus.cancelled &&
              s != TomTodoStatus.group)
            s.wire,
      ],
    },
  ),
  const MatchValueFacet(
    BoardMatchKey.tag,
    property: BoardItemKeys.tags,
    item: true,
  ),
], label: 'board match');

// ── D8 §5.1 the body ──────────────────────────────────────────────────────

/// A manual column's pin as format 2.0 writes it (D1 §7.4): `#<id>`
/// for a record and for an item alike, since an id is unique across a
/// document's sections and its light items (D1 §3.7). Format 1's
/// `#<section>!<item>` is read as the item and written in the new form.
String boardEncodeAnchor(BoardAnchor anchor) =>
    '#${anchor.itemId ?? anchor.recordId}';

/// Whether the stored pin [anchor] names the item [itemId] held by
/// [holderId]: written `#<item>` (D1 §7.4), or `#<holder>!<item>` as
/// format 1 wrote it.
bool boardAnchorNamesItem(
  BoardAnchor anchor, {
  required String holderId,
  required String itemId,
}) => anchor.itemId == null
    ? anchor.recordId == itemId
    : anchor.recordId == holderId && anchor.itemId == itemId;

/// The codec between a kanban body (D8 §5.1: `sort`, `columns`) and a [Board].
class BoardCodec {
  const BoardCodec();

  static const _keyOrder = ['sort', 'columns'];

  static const _columnKeyOrder = [
    'name',
    'match',
    'manual',
    'milestone',
    'sort',
    'order',
  ];

  /// The board [content] describes. A key the body does not define, a
  /// column of the wrong shape, or a board pinning one anchor twice (D8 §5.4)
  /// is a [FormatException].
  Board boardFromContent(Map<String, Object?> content) {
    for (final key in content.keys) {
      if (!_keyOrder.contains(key)) {
        throw FormatException(
          'Unknown kanban body key: "$key". Wave 1 accepts '
          '${_keyOrder.join(", ")}.',
        );
      }
    }
    final rawColumns = content['columns'];
    if (rawColumns != null && rawColumns is! List) {
      throw const FormatException('kanban "columns" must be a list');
    }
    return Board(
      sort: content['sort'] == null
          ? null
          : BoardSortKeys.parse(content['sort'].toString()),
      columns: [
        for (final column in (rawColumns as List? ?? const []))
          _columnFromMap(column as Map),
      ],
    )..checkAnchorsUnique();
  }

  /// The body for [board]. Refuses a board that pins one anchor twice
  /// (D8 §5.4), so the invariant holds on the write as well as on the read.
  Map<String, Object?> contentFromBoard(Board board) {
    board.checkAnchorsUnique();
    return {
      if (board.sort != null) 'sort': board.sort!.name,
      'columns': board.columns.map(_columnToMap).toList(),
    };
  }

  /// A column as its D8 §5.1 mapping writes it: keys in the fixed order
  /// `name, match, manual, milestone, sort, order`.
  static Map<String, Object?> _columnToMap(BoardColumn column) => {
    'name': column.name,
    if (column.match != null) 'match': column.match!.toMap(),
    if (column.manual) 'manual': true,
    if (column.milestone != null)
      'milestone': {'target': TomItem.encodeDate(column.milestone!.target)},
    if (column.sort != null) 'sort': column.sort!.name,
    if (column.manual)
      'order': [for (final a in column.order) boardEncodeAnchor(a)],
  };

  /// Reads one D8 §5.1 column: exactly one of `match` or `manual: true`; a
  /// manual column takes no `sort` (its order is the order) and may carry a
  /// D19 milestone; a condition column takes no milestone.
  static BoardColumn _columnFromMap(Map<dynamic, dynamic> map) {
    for (final key in map.keys) {
      if (!_columnKeyOrder.contains(key)) {
        throw FormatException(
          'Unknown board column key: "$key". The keys are '
          '${_columnKeyOrder.join(", ")}.',
        );
      }
    }

    final name = map['name'];
    if (name is! String || name.isEmpty) {
      throw const FormatException('A board column requires a non-empty "name"');
    }

    final hasMatch = map.containsKey('match');
    final isManual = map['manual'] == true;
    if (hasMatch == isManual) {
      throw FormatException(
        'Board column "$name" must have exactly one of "match" or '
        '"manual: true".',
      );
    }

    if (isManual) {
      if (map.containsKey('sort')) {
        throw FormatException(
          'Board column "$name" is manual; "sort" is not meaningful on a '
          'manual column — its "order" list is the order.',
        );
      }
      final rawOrder = map['order'];
      if (rawOrder != null && rawOrder is! List) {
        throw FormatException('Board column "$name": "order" must be a list');
      }
      final rawMilestone = map['milestone'];
      if (rawMilestone != null && rawMilestone is! Map) {
        throw FormatException(
          'Board column "$name": "milestone" must be a mapping',
        );
      }
      return BoardColumn.manual(
        name: name,
        milestone: rawMilestone == null
            ? null
            : _milestoneFromMap(rawMilestone as Map, column: name),
        order: [
          for (final entry in (rawOrder as List? ?? const []))
            BoardAnchor.parse(entry.toString()),
        ],
      );
    }

    if (map.containsKey('milestone')) {
      throw FormatException(
        'Board column "$name" is a condition column; a milestone is a manual '
        'column, because its large todos are an explicit sequence, not a '
        'query (D19 §3.1).',
      );
    }
    final rawMatch = map['match'];
    if (rawMatch is! Map) {
      throw FormatException('Board column "$name": "match" must be a mapping');
    }
    return BoardColumn.condition(
      name: name,
      match: boardMatchGrammar.parse(rawMatch),
      sort: map['sort'] == null
          ? null
          : BoardSortKeys.parse(map['sort'].toString()),
    );
  }

  /// D19 §3.1: `milestone: { target: yyyy-MM-dd }`, nothing else.
  static BoardMilestone _milestoneFromMap(
    Map<dynamic, dynamic> map, {
    required String column,
  }) {
    for (final key in map.keys) {
      if (key != 'target') {
        throw FormatException(
          'Board column "$column": unknown milestone key "$key"',
        );
      }
    }
    final target = map['target'];
    if (target == null) {
      throw FormatException(
        'Board column "$column": a milestone requires a "target" date',
      );
    }
    return BoardMilestone(target: TomItem.decodeDate(target));
  }
}
