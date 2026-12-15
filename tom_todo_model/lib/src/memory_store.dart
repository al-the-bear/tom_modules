/// An item store held in memory (D2 §2.4): tests, a scratch store, and an
/// application that persists the items itself.
library;

import 'dart:async';

import 'item.dart';
import 'item_store.dart';

/// Items held in memory, each with its container, holding [heldFields]
/// (every field unless narrowed).
///
/// A write of a field outside [heldFields] is refused with
/// [TomFieldsNotHeldException], as every store refuses one; a read-only store
/// refuses every write. The items keep their insertion order.
class TomInMemoryItemStore implements TomItemStore {
  TomInMemoryItemStore({
    this.storeId = 'memory',
    TomFieldSet? heldFields,
    Iterable<TomItem> items = const [],
    String? container,
    this.readOnly = false,
  }) : heldFields = heldFields ?? TomFieldSet.all {
    for (final item in items) {
      _check(item);
      _items[item.id] = (item.copy(), container);
    }
  }

  @override
  final String storeId;

  @override
  final TomFieldSet heldFields;

  @override
  final bool readOnly;

  final _items = <String, (TomItem, String?)>{};
  final _changes = StreamController<TomItemChange>.broadcast();

  void _check(TomItem item) {
    final lacking = heldFields.lacking(item);
    if (lacking.isNotEmpty) {
      throw TomFieldsNotHeldException(storeId, item.id, lacking);
    }
  }

  TomStoredItem _stored(TomItem item, String? container) => TomStoredItem(
    item.copy(),
    TomItemHome(store: storeId, container: container),
  );

  @override
  Future<TomStoredItem?> read(String id) async {
    final entry = _items[id];
    return entry == null ? null : _stored(entry.$1, entry.$2);
  }

  @override
  Stream<TomItem> readAll() async* {
    for (final entry in _items.values.toList()) {
      yield entry.$1.copy();
    }
  }

  @override
  Future<TomStoredItem> write(TomItem item, {String? container}) async {
    if (readOnly) throw TomStoreReadOnlyException(storeId);
    _check(item);
    final before = _items[item.id];
    final home = container ?? before?.$2;
    _items[item.id] = (item.copy(), home);
    if (before == null) {
      _changes.add(
        TomItemChange(TomItemChangeKind.added, item.id, store: storeId),
      );
    } else if (before.$1 != item || before.$2 != home) {
      _changes.add(
        TomItemChange(TomItemChangeKind.changed, item.id, store: storeId),
      );
    }
    return _stored(item, home);
  }

  @override
  Future<bool> delete(String id) async {
    if (readOnly) throw TomStoreReadOnlyException(storeId);
    if (_items.remove(id) == null) return false;
    _changes.add(TomItemChange(TomItemChangeKind.removed, id, store: storeId));
    return true;
  }

  @override
  Stream<TomItemChange> watch() => _changes.stream;

  /// Closes [watch].
  Future<void> dispose() => _changes.close();
}
