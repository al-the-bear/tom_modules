/// The item index (D2 §6a): one entry per item of every loaded store, under
/// `tom_query`'s [TomIndex] contract.
library;

import 'dart:async';

import 'package:tom_query/tom_query.dart';

import 'item.dart';
import 'item_store.dart';

/// Answers the computed-type context of an item (its home's kind, the kinds
/// of the containers its memberships name), which only the application
/// knows: a document knows its sections, a todo file has none.
typedef TomItemTypeContextOf =
    TomItemTypeContext Function(TomStoredItem stored);

/// The items of [stores], one [TomItemIndexEntry] each, in store order and,
/// inside a store, in its own order.
///
/// An entry's [TomIndexEntry.ownerId] is its home container (the store
/// itself for a store without containers) and its [TomIndexEntry.origin] the
/// store's id. [valueOf] answers [TomItemIndexEntry.facets]; [query] is the
/// one condition evaluator of `tom_query`, so a board or a smart list asks
/// the index in the condition grammar it already speaks.
///
/// The index is derived: [follow] keeps it current by re-reading the item a
/// store's change names — never by patching an entry from the change — and
/// [changes] says when it moved.
class TomItemIndex with TomIndexQuery<TomItemIndexEntry> {
  TomItemIndex._(this._stores, this._contextOf);

  final List<TomItemStore> _stores;
  final TomItemTypeContextOf _contextOf;
  final _byStore = <String, Map<String, TomIndexEntry<TomItemIndexEntry>>>{};
  final _subscriptions = <StreamSubscription<TomItemChange>>[];
  final _changes = StreamController<void>.broadcast();

  /// Reads every item of [stores]; [contextOf] answers each item's
  /// computed-type context (none by default: only types the item tells by
  /// itself, such as `email`, are computed).
  static Future<TomItemIndex> load(
    Iterable<TomItemStore> stores, {
    TomItemTypeContextOf? contextOf,
  }) async {
    final index = TomItemIndex._(
      List.of(stores),
      contextOf ?? (_) => const TomItemTypeContext(),
    );
    for (final store in index._stores) {
      await index._loadStore(store);
    }
    return index;
  }

  /// The stores, in their order.
  List<TomItemStore> get stores => List.unmodifiable(_stores);

  Future<void> _loadStore(TomItemStore store) async {
    final entries = <String, TomIndexEntry<TomItemIndexEntry>>{};
    await for (final item in store.readAll()) {
      final stored = await store.read(item.id);
      if (stored != null) entries[item.id] = _entryOf(stored);
    }
    _byStore[store.storeId] = entries;
  }

  TomIndexEntry<TomItemIndexEntry> _entryOf(TomStoredItem stored) {
    final payload = TomItemIndexEntry.of(stored, context: _contextOf(stored));
    return TomIndexEntry(
      payload: payload,
      id: payload.id,
      ownerId: stored.home.container ?? stored.home.store,
      origin: stored.home.store,
    );
  }

  @override
  List<TomIndexEntry<TomItemIndexEntry>> get entries => [
    for (final store in _stores) ...?_byStore[store.storeId]?.values,
  ];

  /// The entry of the item [id], in whichever store holds it, or null.
  TomIndexEntry<TomItemIndexEntry>? entryOf(String id) {
    for (final store in _stores) {
      final entry = _byStore[store.storeId]?[id];
      if (entry != null) return entry;
    }
    return null;
  }

  /// The facet [key] of [entry], as `tom_query`'s predicates test it: the
  /// dates as [DateTime] (a date window compares instants), `type` the item
  /// types by wire name — the key a board's grammar names them by — and
  /// every other facet as [TomItemIndexEntry.valueOf] answers it.
  @override
  Object? valueOf(TomIndexEntry<TomItemIndexEntry> entry, String key) =>
      switch (key) {
        'due' => entry.payload.due,
        'start' => entry.payload.start,
        'type' => entry.payload.valueOf('types'),
        _ => entry.payload.valueOf(key),
      };

  @override
  Set<String> get properties => {...TomItemIndexEntry.facets, 'type'};

  /// Fires after the index moved: an item of a followed store was added,
  /// changed or removed.
  Stream<void> get changes => _changes.stream;

  /// Follows every store's [TomItemStore.watch]: an added or changed item is
  /// read again, a removed one dropped. Idempotent.
  void follow() {
    if (_subscriptions.isNotEmpty) return;
    for (final store in _stores) {
      _subscriptions.add(
        store.watch().listen((change) => _apply(store, change)),
      );
    }
  }

  Future<void> _apply(TomItemStore store, TomItemChange change) async {
    final entries = _byStore[store.storeId] ??=
        <String, TomIndexEntry<TomItemIndexEntry>>{};
    if (change.kind == TomItemChangeKind.removed) {
      if (entries.remove(change.id) != null) _changes.add(null);
      return;
    }
    final stored = await store.read(change.id);
    if (stored == null) {
      if (entries.remove(change.id) != null) _changes.add(null);
      return;
    }
    entries[change.id] = _entryOf(stored);
    _changes.add(null);
  }

  /// Reads [store] again from scratch — for a store that cannot watch.
  Future<void> reload(TomItemStore store) async {
    await _loadStore(store);
    _changes.add(null);
  }

  /// Stops following and closes [changes].
  Future<void> dispose() async {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _subscriptions.clear();
    await _changes.close();
  }
}
