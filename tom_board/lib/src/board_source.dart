/// What a board projects over: records, each with its items.
///
/// A record is whatever a host groups items in — a list, a section, a file —
/// and a card stands for a record or for one item of it. The board reads a
/// record's own facets through [BoardRecord.lookup] and an item's through
/// [boardItemProperty], so a `match:` condition can name either.
library;

import 'package:tom_query/tom_query.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

/// The property names a board reads off an item (a `TomItem`).
abstract final class BoardItemKeys {
  static const id = 'id';
  static const title = 'title';
  static const status = 'status';
  static const priority = 'priority';
  static const due = 'due';
  static const tags = 'tags';

  /// The item's types (D1 §3.1): the stored ones and those the item alone
  /// tells (`email`), by their wire names.
  static const type = 'type';
}

/// An item's property [key], by the workspace todo schema's field names;
/// null for a key the item does not carry.
///
/// One function, so a condition, an index and a sort read `status` the same
/// way (the wire name, not the enum).
Object? boardItemProperty(TomItem item, String key) => switch (key) {
  BoardItemKeys.id => item.id,
  BoardItemKeys.title => item.headline,
  'description' => item.description,
  BoardItemKeys.status => item.status.wire,
  BoardItemKeys.priority => item.priority?.wire,
  BoardItemKeys.due => item.due,
  'estimate' => item.estimate,
  BoardItemKeys.tags => item.tags,
  BoardItemKeys.type => [for (final t in item.types()) t.wire],
  'dependencies' => item.dependencies,
  'blocked_by' => item.blockedBy,
  'blocked_until' => item.blockedUntil,
  'notes' => item.notes,
  'author' => item.author,
  'completed_by' => item.completedBy,
  'created' => item.created,
  'updated' => item.updated,
  'completed_date' => item.completedDate,
  _ => null,
};

/// One item of a record, with where it is stored ([origin], the host's to
/// interpret: a host keeping items in two stores tells them apart by it).
class BoardItem {
  final TomItem item;
  final Object? origin;

  const BoardItem(this.item, {this.origin});

  String get id => item.id;
}

/// One record a board projects: its id, its title, its own facets, its items.
class BoardRecord {
  final String id;
  final String title;

  /// The record's own facets (its type, its categories, …). An item card is
  /// matched with the item's properties first and these after.
  final TomPropertyLookup lookup;

  /// Labels shown on the record's cards (categories, tags).
  final Set<String> labels;

  /// The record's items, in order. When two share an id the first wins a
  /// pin, so a host puts the items it owns most directly first.
  final List<BoardItem> items;

  /// The host's own object behind the record.
  final Object? payload;

  BoardRecord({
    required this.id,
    required this.title,
    TomPropertyLookup? lookup,
    this.labels = const {},
    this.items = const [],
    this.payload,
  }) : lookup = lookup ?? ((_) => null);

  /// The item [itemId] names, or null.
  BoardItem? item(String itemId) {
    for (final item in items) {
      if (item.id == itemId) return item;
    }
    return null;
  }

  /// The lookup an item of this record is matched with: the item's properties,
  /// then the record's facets.
  TomPropertyLookup itemLookup(TomItem item) =>
      (key) => boardItemProperty(item, key) ?? lookup(key);
}

/// The records a board projects over, in the order the board shows them.
abstract interface class BoardSource {
  Iterable<BoardRecord> get records;

  /// The record [id] names, or null — a pin on it is then a placeholder.
  BoardRecord? record(String id);
}

/// A [BoardSource] over records held in memory.
class InMemoryBoardSource implements BoardSource {
  final List<BoardRecord> _records;

  InMemoryBoardSource(Iterable<BoardRecord> records)
    : _records = List.of(records);

  @override
  Iterable<BoardRecord> get records => _records;

  @override
  BoardRecord? record(String id) {
    for (final record in _records) {
      if (record.id == id) return record;
    }
    return null;
  }
}
