/// 07_woneb7 — the smart lists (webwork D8 §11.3, D1 §7.11): the built-in
/// lists, the filters and their chips, "Duplicate as new smart list", the
/// grouping.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_todo_ui/tom_todo_ui.dart';

TomItem _item(
  String id, {
  DateTime? due,
  List<TomItemReminder> reminders = const [],
  bool flag = false,
  TomTodoStatus status = TomTodoStatus.notStarted,
  DateTime? completed,
}) {
  final item = TomItem(
    id: id,
    headline: id,
    due: due,
    reminders: reminders,
    status: status,
  )..flag = flag;
  if (completed != null) item.completedDate = completed;
  return item;
}

void main() {
  final now = DateTime(2026, 12, 27, 10);

  group('SL-1: the built-in lists [1227]', () {
    final overdue = _item('overdue', due: DateTime.utc(2026, 12, 20));
    final dueToday = _item('today', due: DateTime.utc(2026, 12, 27));
    final tomorrow = _item('tomorrow', due: DateTime.utc(2026, 12, 28));
    final ringsToday = _item(
      'rings',
      reminders: [
        TomItemReminder(at: tomFormatMoment(DateTime(2026, 12, 27, 18))),
      ],
    );
    final flagged = _item('flagged', flag: true);
    final plain = _item('plain');
    final done = _item(
      'done',
      due: DateTime.utc(2026, 12, 27),
      status: TomTodoStatus.completed,
      flag: true,
    );
    final waiting = _item(
      'waiting',
      due: DateTime.utc(2026, 12, 27),
      status: TomTodoStatus.waitingForRepeat,
    );
    final all = [
      overdue,
      dueToday,
      tomorrow,
      ringsToday,
      flagged,
      plain,
      done,
      waiting,
    ];

    List<String> ids(TomBuiltInSmartList list) => [
      for (final item in all)
        if (list.contains(item, now)) item.id,
    ];

    test('Today: due today or overdue, or a reminder ringing today', () {
      expect(ids(TomBuiltInSmartList.today), ['overdue', 'today', 'rings']);
    });
    test('Scheduled: open with a due date or a reminder', () {
      expect(ids(TomBuiltInSmartList.scheduled), [
        'overdue',
        'today',
        'tomorrow',
        'rings',
      ]);
    });
    test('Flagged: open and flagged', () {
      expect(ids(TomBuiltInSmartList.flagged), ['flagged']);
    });
    test('All: every open item', () {
      expect(ids(TomBuiltInSmartList.all), [
        'overdue',
        'today',
        'tomorrow',
        'rings',
        'flagged',
        'plain',
      ]);
    });
    test('Completed: the items done', () {
      expect(ids(TomBuiltInSmartList.completed), ['done']);
    });
    test('what rings or is due', () {
      expect(
        [
          for (final item in all)
            if (tomRingsOrIsDue(item)) item.id,
        ],
        ['overdue', 'today', 'tomorrow', 'rings', 'flagged'],
      );
    });
  });

  test('SL-2: filters read and write D1 §7.11 in its order; chips add, '
      'remove and replace the flag [1227]', () {
    final filters = TomSmartListFilters.fromMap({
      'flagged': true,
      'tags': ['errand'],
      'types': ['todo', 'reminder'],
      'lists': ['#abc'],
    });
    expect(filters.toMap().keys, ['types', 'lists', 'tags', 'flagged']);
    expect(filters.chips.map((c) => '${c.key}=${c.value}'), [
      'types=todo',
      'types=reminder',
      'lists=#abc',
      'tags=errand',
      'flagged=true',
    ]);
    final fewer = filters.without(const TomSmartListChip('types', 'todo'));
    expect(fewer.types, ['reminder']);
    final notFlagged = fewer.adding(const TomSmartListChip('flagged', 'false'));
    expect(notFlagged.flagged, isFalse);
    final cleared = notFlagged.without(
      const TomSmartListChip('flagged', 'false'),
    );
    expect(cleared.flagged, isNull);
    expect(const TomSmartListFilters().isEmpty, isTrue);
    expect(TomSmartListFilters.fromMap(filters.toMap()), filters);
    expect(
      () => TomSmartListFilters.fromMap({'tags': 'errand'}),
      throwsFormatException,
    );
  });

  test('SL-3: Duplicate as new smart list copies the condition with the '
      'current filters [1227]', () {
    final body = TomBuiltInSmartList.flagged.duplicate(
      const TomSmartListFilters(tags: ['work']),
    );
    expect(body['match'], {'status': isA<List<String>>()});
    expect(body['filters'], {
      'tags': ['work'],
      'flagged': true,
    });
    final today = TomBuiltInSmartList.today.duplicate(
      const TomSmartListFilters(),
    );
    expect(today, {
      'match': {'due': 'today'},
      'sort': 'due',
    });
    expect(TomBuiltInSmartList.completed.match['status'], [
      TomTodoStatus.completed.wire,
    ]);
  });

  test('SL-4: grouping by day, by list and by completion [1227]', () {
    TomSmartListRow row(TomItem item, [String? list]) =>
        TomSmartListRow(key: item.id, item: item, listLabel: list);
    final rows = [
      row(_item('b', due: DateTime.utc(2026, 12, 29)), 'Home'),
      row(_item('none'), 'Work'),
      row(_item('a', due: DateTime.utc(2026, 12, 28)), 'Home'),
    ];
    final byDay = tomGroupSmartListRows(
      rows,
      TomSmartListGrouping.day,
      noDate: 'No date',
    );
    expect(byDay.map((g) => g.heading), [
      '2026-12-28',
      '2026-12-29',
      'No date',
    ]);
    final byList = tomGroupSmartListRows(
      rows,
      TomSmartListGrouping.list,
      noDate: '',
    );
    expect(byList.map((g) => (g.heading, g.rows.length)), [
      ('Home', 2),
      ('Work', 1),
    ]);
    final done = tomGroupSmartListRows(
      [
        row(_item('old', completed: DateTime.utc(2026, 12, 1))),
        row(_item('new', completed: DateTime.utc(2026, 12, 20))),
      ],
      TomSmartListGrouping.completed,
      noDate: '',
    );
    expect(done.map((g) => g.rows.single.key), ['new', 'old']);
  });
}
