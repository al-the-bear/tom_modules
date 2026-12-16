/// The `repeat` rule ↔ RFC 5545 RRULE, both directions, one round trip per
/// rule form of the mapping table (webwork D9 §6.3, amended by 03a_woneb12),
/// and the `key=value` pair encoding of the rules without an RRULE.
library;

import 'package:test/test.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

/// Each form: the stored rule and the exact RRULE it is written as.
final List<(String, Map<String, Object?>, String)> _forms = [
  ('daily', {'rule': 'daily'}, 'FREQ=DAILY'),
  ('daily every 3', {'rule': 'daily', 'every': 3}, 'FREQ=DAILY;INTERVAL=3'),
  (
    'weekly on days',
    {
      'rule': 'weekly',
      'every': 2,
      'weekdays': ['mon', 'wed'],
    },
    'FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,WE',
  ),
  (
    'monthly day 1–28',
    {'rule': 'monthly', 'day': 15},
    'FREQ=MONTHLY;BYMONTHDAY=15',
  ),
  (
    'monthly day 29',
    {'rule': 'monthly', 'day': 29},
    'FREQ=MONTHLY;BYMONTHDAY=28,29;BYSETPOS=-1',
  ),
  (
    'monthly day 31',
    {'rule': 'monthly', 'day': 31},
    'FREQ=MONTHLY;BYMONTHDAY=28,29,30,31;BYSETPOS=-1',
  ),
  (
    'monthly last day',
    {'rule': 'monthly', 'day': 'last'},
    'FREQ=MONTHLY;BYMONTHDAY=-1',
  ),
  (
    'monthly nth weekday',
    {'rule': 'monthly', 'nth': 2, 'weekday': 'tue'},
    'FREQ=MONTHLY;BYDAY=2TU',
  ),
  (
    'monthly last weekday',
    {'rule': 'monthly', 'nth': 'last', 'weekday': 'fri'},
    'FREQ=MONTHLY;BYDAY=-1FR',
  ),
  (
    'monthly first working day',
    {'rule': 'monthly', 'working_day': 'first'},
    'FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=1',
  ),
  (
    'monthly last working day',
    {'rule': 'monthly', 'working_day': 'last'},
    'FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1',
  ),
  (
    'yearly month and day',
    {'rule': 'yearly', 'month': 3, 'day': 14},
    'FREQ=YEARLY;BYMONTH=3;BYMONTHDAY=14',
  ),
  (
    'yearly day 30',
    {'rule': 'yearly', 'month': 4, 'day': 30},
    'FREQ=YEARLY;BYMONTH=4;BYMONTHDAY=28,29,30;BYSETPOS=-1',
  ),
  (
    'yearly last day',
    {'rule': 'yearly', 'month': 2, 'day': 'last'},
    'FREQ=YEARLY;BYMONTH=2;BYMONTHDAY=-1',
  ),
  (
    'yearly nth weekday',
    {'rule': 'yearly', 'month': 11, 'nth': 4, 'weekday': 'thu'},
    'FREQ=YEARLY;BYMONTH=11;BYDAY=4TH',
  ),
  (
    'yearly working day',
    {'rule': 'yearly', 'month': 1, 'working_day': 'first'},
    'FREQ=YEARLY;BYMONTH=1;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=1',
  ),
  (
    'count',
    {
      'rule': 'weekly',
      'weekdays': ['fri'],
      'count': 6,
    },
    'FREQ=WEEKLY;COUNT=6;BYDAY=FR',
  ),
  (
    'until, no time',
    {'rule': 'daily', 'until': '2027-06-30'},
    'FREQ=DAILY;UNTIL=20270630',
  ),
  (
    'until with a time',
    {'rule': 'daily', 'time': '08:00', 'until': '2027-06-30'},
    'FREQ=DAILY;UNTIL=20270630T235959',
  ),
];

void main() {
  group('REPEATRRULE-1 every rule form round-trips', () {
    for (final (name, map, rrule) in _forms) {
      test('REPEATRRULE-1: $name', () {
        final repeat = TomTodoRepeat.fromMap(map);
        expect(repeat.toRRule(), rrule);
        final back = TomTodoRepeat.fromRRule(
          rrule,
          time: map['time'] as String?,
        );
        expect(back, isNotNull);
        expect(back!.toMap(), repeat.toMap());
      });
    }
  });

  group('REPEATRRULE-2 reading', () {
    test('REPEATRRULE-2-A: the parts in another order, lower case and '
        'WKST=MO read the same', () {
      final r = TomTodoRepeat.fromRRule(
        'bysetpos=-1;BYMONTHDAY=28,29,30;wkst=MO;freq=monthly;interval=2',
      );
      expect(r?.toMap(), {'rule': 'monthly', 'every': 2, 'day': 30});
    });

    test('REPEATRRULE-2-B: a UTC UNTIL reads as its date', () {
      expect(
        TomTodoRepeat.fromRRule('FREQ=DAILY;UNTIL=20270630T120000Z')?.until,
        '2027-06-30',
      );
    });

    test('REPEATRRULE-2-C: shapes the table does not write are no rule', () {
      for (final rrule in [
        'FREQ=HOURLY',
        'FREQ=DAILY;BYHOUR=9',
        'FREQ=WEEKLY',
        'FREQ=WEEKLY;BYDAY=2MO',
        'FREQ=MONTHLY;BYMONTHDAY=31',
        'FREQ=MONTHLY;BYMONTHDAY=-2',
        'FREQ=MONTHLY;BYMONTHDAY=27,28,29;BYSETPOS=-1',
        'FREQ=MONTHLY;BYMONTHDAY=28,30;BYSETPOS=-1',
        'FREQ=MONTHLY;BYDAY=MO,TU;BYSETPOS=1',
        'FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=2',
        'FREQ=MONTHLY;BYDAY=2TU,3TU',
        'FREQ=YEARLY',
        'FREQ=YEARLY;BYMONTH=3,4;BYMONTHDAY=1',
        'FREQ=MONTHLY;BYMONTH=3;BYMONTHDAY=1',
        'FREQ=DAILY;WKST=SU',
        'FREQ=DAILY;FREQ=DAILY',
        'FREQ=DAILY;UNTIL=tomorrow',
        'garbage',
      ]) {
        expect(TomTodoRepeat.fromRRule(rrule), isNull, reason: rrule);
      }
    });

    test('REPEATRRULE-2-D: after and manual have no RRULE', () {
      expect(
        TomTodoRepeat(rule: TomTodoRepeatRule.after, unit: 'weeks').toRRule(),
        isNull,
      );
      expect(TomTodoRepeat(rule: TomTodoRepeatRule.manual).toRRule(), isNull);
    });
  });

  group('REPEATRRULE-3 the key=value pairs', () {
    final rules = <Map<String, Object?>>[
      {'rule': 'after', 'every': 2, 'unit': 'weeks'},
      {'rule': 'manual'},
      {
        'rule': 'weekly',
        'weekdays': ['mon', 'fri'],
        'time': '08:30',
        'count': 4,
      },
      {
        'rule': 'monthly',
        'nth': 'last',
        'weekday': 'sun',
        'until': '2027-01-31',
      },
      {'rule': 'yearly', 'month': 2, 'day': 'last'},
    ];
    for (final map in rules) {
      test('REPEATRRULE-3: ${map['rule']} round-trips', () {
        final repeat = TomTodoRepeat.fromMap(map);
        expect(
          TomTodoRepeat.fromPairs(repeat.toPairs()).toMap(),
          repeat.toMap(),
        );
      });
    }

    test('REPEATRRULE-3-A: the pairs are the schema\'s keys in its order', () {
      expect(
        TomTodoRepeat.fromMap({
          'rule': 'after',
          'every': 2,
          'unit': 'weeks',
        }).toPairs(),
        'rule=after;every=2;unit=weeks',
      );
      expect(
        () => TomTodoRepeat.fromPairs('rule=after'),
        throwsFormatException,
      );
    });
  });
}
