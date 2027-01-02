/// The smart lists of the Reminders and Todos areas (webwork D8 §11.3): the
/// built-in lists Today, Scheduled, Flagged, All and Completed over items
/// that ring or are due, and the filters a smart list keeps with it (D1
/// §7.11), shown as chips above it.
///
/// What an item is and when it rings is `tom_todo_model`'s; a user's own
/// smart list (a `match:` condition and these filters) is evaluated by its
/// host over the host's item index, which knows the item types, lists and
/// stores in context.
library;

import 'package:tom_todo_model/tom_todo_model.dart';

/// Whether [item] is open in a smart list's sense: it is not done,
/// cancelled, waiting for its next repetition, or a group.
bool tomSmartListOpen(TomItem item) => switch (item.status) {
  TomTodoStatus.completed ||
  TomTodoStatus.cancelled ||
  TomTodoStatus.waitingForRepeat ||
  TomTodoStatus.group => false,
  _ => true,
};

/// Whether [item] rings or is due (D8 §11.3): open, with a due date, a
/// reminder, a reminder schedule or a flag.
bool tomRingsOrIsDue(TomItem item) =>
    tomSmartListOpen(item) &&
    (item.due != null ||
        item.reminders.isNotEmpty ||
        item.remind != null ||
        item.flag);

/// The moment [item] is scheduled at: the earliest of its due date (at
/// [dueTime], the date-only time) and its reminder entries — a snoozed entry
/// at its snooze moment. Null when it has neither.
DateTime? tomScheduledMoment(
  TomItem item, {
  String dueTime = tomDefaultReminderTime,
}) {
  final moments = <DateTime>[
    if (item.due case final due?) tomDueMoment(due, dueTime),
    for (final entry in item.reminders)
      ?(tomParseMoment(entry.snoozedUntil) ??
          tomReminderEntryMoment(entry, item.due)),
  ]..sort();
  return moments.isEmpty ? null : moments.first;
}

/// How a smart list's rows are grouped.
enum TomSmartListGrouping {
  /// One group, in the host's order.
  none,

  /// By the day each item is scheduled on, earliest first; unscheduled
  /// items last.
  day,

  /// By the list each item is in, as the host names it.
  list,

  /// By the day each item was completed, newest first.
  completed,
}

/// The open statuses, as a `match:` condition writes them.
List<String> get _openStatuses => [
  for (final s in TomTodoStatus.values)
    if (s != TomTodoStatus.completed &&
        s != TomTodoStatus.cancelled &&
        s != TomTodoStatus.waitingForRepeat &&
        s != TomTodoStatus.group &&
        s != TomTodoStatus.none)
      s.wire,
];

/// The built-in smart lists (D8 §11.3), shown in Reminders and Todos.
enum TomBuiltInSmartList {
  /// Open items due today or overdue, or with a reminder ringing today.
  today('today', TomSmartListGrouping.none),

  /// Open items with a due date or a reminder, grouped by day.
  scheduled('scheduled', TomSmartListGrouping.day),

  /// Open items with a flag.
  flagged('flagged', TomSmartListGrouping.none),

  /// Every open item, grouped by list.
  all('all', TomSmartListGrouping.list),

  /// Items done, newest first.
  completed('completed', TomSmartListGrouping.completed);

  const TomBuiltInSmartList(this.wire, this.grouping);

  final String wire;
  final TomSmartListGrouping grouping;

  /// Whether [item] is in this list at [now] (a date-only due counted at
  /// [dueTime]).
  bool contains(
    TomItem item,
    DateTime now, {
    String dueTime = tomDefaultReminderTime,
  }) {
    switch (this) {
      case TomBuiltInSmartList.completed:
        return item.status == TomTodoStatus.completed;
      case TomBuiltInSmartList.all:
        return tomSmartListOpen(item);
      case TomBuiltInSmartList.flagged:
        return tomSmartListOpen(item) && item.flag;
      case TomBuiltInSmartList.scheduled:
        return tomSmartListOpen(item) &&
            (item.due != null || item.reminders.isNotEmpty);
      case TomBuiltInSmartList.today:
        if (!tomSmartListOpen(item)) return false;
        final today = DateTime.utc(now.year, now.month, now.day);
        if (item.due case final due? when !due.isAfter(today)) return true;
        for (final entry in item.reminders) {
          final at =
              tomParseMoment(entry.snoozedUntil) ??
              tomReminderEntryMoment(entry, item.due);
          if (at == null) continue;
          final local = at.toLocal();
          if (local.year == now.year &&
              local.month == now.month &&
              local.day == now.day) {
            return true;
          }
        }
        return false;
    }
  }

  /// The `match:` condition "Duplicate as new smart list" copies (D1
  /// §7.11). The `match:` grammar has no "due today or overdue" and no "has
  /// a due date", so Today copies `due: today` and Scheduled the open
  /// statuses sorted by due date; the others copy what they select.
  Map<String, Object?> get match => switch (this) {
    TomBuiltInSmartList.today => {'due': 'today'},
    TomBuiltInSmartList.scheduled => {'status': _openStatuses},
    TomBuiltInSmartList.flagged => {'status': _openStatuses},
    TomBuiltInSmartList.all => {'status': _openStatuses},
    TomBuiltInSmartList.completed => {
      'status': [TomTodoStatus.completed.wire],
    },
  };

  /// The filters its duplicate starts from.
  TomSmartListFilters get filters => this == TomBuiltInSmartList.flagged
      ? const TomSmartListFilters(flagged: true)
      : const TomSmartListFilters();

  /// The sort key its duplicate keeps (D8 §5.3), or null.
  String? get sort => switch (this) {
    TomBuiltInSmartList.scheduled || TomBuiltInSmartList.today => 'due',
    _ => null,
  };

  /// The body of a new smart list copying this list's condition with
  /// [filters] (D1 §7.11): "Duplicate as new smart list".
  Map<String, Object?> duplicate(TomSmartListFilters filters) => {
    'match': match,
    if (!this.filters.merge(filters).isEmpty)
      'filters': this.filters.merge(filters).toMap(),
    'sort': ?sort,
  };
}

/// One chip of a smart list's filters: a filter key and one of its values.
class TomSmartListChip {
  const TomSmartListChip(this.key, this.value);

  /// One of [TomSmartListFilters.keys].
  final String key;

  /// The value as the filters write it (`true` / `false` for `flagged`).
  final String value;

  @override
  bool operator ==(Object other) =>
      other is TomSmartListChip && other.key == key && other.value == value;

  @override
  int get hashCode => Object.hash(key, value);
}

/// A smart list's filters (D1 §7.11, D8 §11.3): item types, lists or
/// journals, stores, categories, tags, priorities and the flag. Each value
/// is a chip above the list; no filters lets everything through.
class TomSmartListFilters {
  const TomSmartListFilters({
    this.types = const [],
    this.lists = const [],
    this.stores = const [],
    this.categories = const [],
    this.tags = const [],
    this.priorities = const [],
    this.flagged,
  });

  /// The keys in the order D1 §7.11 writes them.
  static const keys = [
    'types',
    'lists',
    'stores',
    'categories',
    'tags',
    'priorities',
    'flagged',
  ];

  final List<String> types;
  final List<String> lists;
  final List<String> stores;
  final List<String> categories;
  final List<String> tags;
  final List<String> priorities;
  final bool? flagged;

  /// The filters of a smart list's body (`filters:`); unknown keys are
  /// ignored, a malformed value is a [FormatException].
  factory TomSmartListFilters.fromMap(Map<dynamic, dynamic>? map) {
    if (map == null) return const TomSmartListFilters();
    List<String> listOf(String key) {
      final value = map[key];
      if (value == null) return const [];
      if (value is! List) {
        throw FormatException('Smart list filter "$key" must be a list');
      }
      return [for (final v in value) '$v'];
    }

    final flagged = map['flagged'];
    if (flagged != null && flagged is! bool) {
      throw const FormatException(
        'Smart list filter "flagged" must be true or false',
      );
    }
    return TomSmartListFilters(
      types: listOf('types'),
      lists: listOf('lists'),
      stores: listOf('stores'),
      categories: listOf('categories'),
      tags: listOf('tags'),
      priorities: listOf('priorities'),
      flagged: flagged as bool?,
    );
  }

  /// The filters as a smart list's body writes them, in D1 §7.11's order;
  /// empty keys left out.
  Map<String, Object?> toMap() => {
    if (types.isNotEmpty) 'types': types,
    if (lists.isNotEmpty) 'lists': lists,
    if (stores.isNotEmpty) 'stores': stores,
    if (categories.isNotEmpty) 'categories': categories,
    if (tags.isNotEmpty) 'tags': tags,
    if (priorities.isNotEmpty) 'priorities': priorities,
    'flagged': ?flagged,
  };

  bool get isEmpty => chips.isEmpty;

  List<String> _valuesOf(String key) => switch (key) {
    'types' => types,
    'lists' => lists,
    'stores' => stores,
    'categories' => categories,
    'tags' => tags,
    'priorities' => priorities,
    'flagged' => [?flagged?.toString()],
    _ => throw ArgumentError.value(key, 'key'),
  };

  /// Every value as a chip, in D1 §7.11's order.
  List<TomSmartListChip> get chips => [
    for (final key in keys)
      for (final value in _valuesOf(key)) TomSmartListChip(key, value),
  ];

  /// These filters with [chip] added (a `flagged` chip replaces the flag).
  TomSmartListFilters adding(TomSmartListChip chip) => _with(
    chip.key,
    (values) => [...values.where((v) => v != chip.value), chip.value],
  );

  /// These filters without [chip].
  TomSmartListFilters without(TomSmartListChip chip) =>
      _with(chip.key, (values) => [...values.where((v) => v != chip.value)]);

  /// These filters with [other]'s values added.
  TomSmartListFilters merge(TomSmartListFilters other) {
    var out = this;
    for (final chip in other.chips) {
      out = out.adding(chip);
    }
    return out;
  }

  TomSmartListFilters _with(
    String key,
    List<String> Function(List<String> values) change,
  ) {
    if (key == 'flagged') {
      final next = change(_valuesOf(key));
      return _copy(
        flagged: next.isEmpty ? null : next.last == 'true',
        clearFlag: next.isEmpty,
      );
    }
    final next = change(_valuesOf(key));
    return switch (key) {
      'types' => _copy(types: next),
      'lists' => _copy(lists: next),
      'stores' => _copy(stores: next),
      'categories' => _copy(categories: next),
      'tags' => _copy(tags: next),
      'priorities' => _copy(priorities: next),
      _ => throw ArgumentError.value(key, 'key'),
    };
  }

  TomSmartListFilters _copy({
    List<String>? types,
    List<String>? lists,
    List<String>? stores,
    List<String>? categories,
    List<String>? tags,
    List<String>? priorities,
    bool? flagged,
    bool clearFlag = false,
  }) => TomSmartListFilters(
    types: types ?? this.types,
    lists: lists ?? this.lists,
    stores: stores ?? this.stores,
    categories: categories ?? this.categories,
    tags: tags ?? this.tags,
    priorities: priorities ?? this.priorities,
    flagged: clearFlag ? null : (flagged ?? this.flagged),
  );

  @override
  bool operator ==(Object other) =>
      other is TomSmartListFilters && _sameChips(other.chips, chips);

  static bool _sameChips(List<TomSmartListChip> a, List<TomSmartListChip> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(chips);
}
