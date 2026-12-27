/// How items ring and repeat (D8 §11.2): every rule of
/// `lib/src/todo_reminders.dart`, the ones shared with the VS Code
/// extension's `todoRemind.ts`, `todoSnooze.ts`, `todoDue.ts` and
/// `todoRepeat.ts`.
library;

import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

DateTime _l(int y, int m, int d, [int h = 0, int min = 0]) =>
    DateTime(y, m, d, h, min);

TomItem _item({
  TomTodoStatus status = TomTodoStatus.notStarted,
  DateTime? due,
  List<TomItemReminder> reminders = const [],
  TomTodoRepeat? repeat,
  TomTodoRepeat? remind,
  String? nextRemind,
  String? nextRepeat,
  int? repeatCount,
  DateTime? created,
}) => TomItem(
  id: 'r1',
  headline: 'Water the plants',
  status: status,
  due: due,
  reminders: reminders,
  repeat: repeat,
  remind: remind,
  nextRemind: nextRemind,
  nextRepeat: nextRepeat,
  repeatCount: repeatCount,
  created: created,
);

void main() {
  group('R0 moments', () {
    test('R0-1: a moment is written with its local offset and read back', () {
      final at = _l(2026, 12, 27, 9, 5);
      final text = tomFormatMoment(at);
      expect(text, startsWith('2026-12-27T09:05'));
      expect(text, matches(RegExp(r'[+-]\d{2}:\d{2}$')));
      expect(tomParseMoment(text), at);
      expect(tomParseMoment('2026-12-27'), isNull);
    });

    test('R0-2: acknowledged is a UTC timestamp to the second', () {
      final now = DateTime.utc(2026, 12, 27, 8, 4, 9);
      expect(tomAcknowledgedStamp(now), '2026-12-27T08:04:09Z');
    });

    test('R0-3: a date-only due rings at the time passed in, 09:00 by '
        'default', () {
      expect(tomReminderTime(null), '09:00');
      expect(tomReminderTime('7:00'), '09:00');
      expect(tomReminderTime('07:30'), '07:30');
      expect(
        tomDueMoment(DateTime.utc(2026, 12, 27), '07:30'),
        _l(2026, 12, 27, 7, 30),
      );
    });
  });

  group('R1 the due date', () {
    final due = DateTime.utc(2026, 12, 27);

    test('R1-1: rings from its day at the default time, not before', () {
      final item = _item(due: due);
      expect(tomRingAt(item, _l(2026, 12, 27, 8, 59)), isNull);
      final ring = tomRingAt(item, _l(2026, 12, 27, 9))!;
      expect(ring.due, isTrue);
      expect(ring.since, _l(2026, 12, 27, 9));
      expect(
        tomRingAt(item, _l(2026, 12, 27, 7), dueTime: '06:00')!.due,
        isTrue,
      );
    });

    test('R1-2: overdue rings once — due_reminded stops it — and stays '
        'overdue', () {
      final item = _item(due: due);
      final now = _l(2026, 12, 29, 10);
      final ring = tomRingAt(item, now)!;
      tomRecordRing(item, ring, now);
      expect(item.workflow!.dueReminded, tomFormatMoment(now));
      expect(tomRingAt(item, _l(2026, 12, 30, 10)), isNull);
      expect(tomIsOverdue(item, _l(2026, 12, 30)), isTrue);
      expect(tomIsOverdue(item, _l(2026, 12, 27)), isFalse);
    });

    test('R1-3: done, cancelled and waiting items never ring', () {
      for (final status in [
        TomTodoStatus.completed,
        TomTodoStatus.cancelled,
        TomTodoStatus.waitingForRepeat,
      ]) {
        final item = _item(
          status: status,
          due: due,
          reminders: [TomItemReminder(at: '2026-12-27T08:00Z')],
        );
        expect(tomRingAt(item, _l(2027, 1, 5)), isNull, reason: '$status');
        expect(tomUpcomingRings(item, _l(2026, 12, 1)), isEmpty);
        expect(tomIsOverdue(item, _l(2027, 1, 5)), isFalse);
      }
    });
  });

  group('R2 reminders entries', () {
    test('R2-1: an at entry rings at its instant, once', () {
      final at = _l(2026, 12, 27, 14);
      final item = _item(reminders: [TomItemReminder(at: tomFormatMoment(at))]);
      expect(tomRingAt(item, at.subtract(const Duration(minutes: 1))), isNull);
      final ring = tomRingAt(item, at)!;
      expect(ring.entries, [0]);
      tomRecordRing(item, ring, at);
      expect(item.reminders.single.acknowledged, tomAcknowledgedStamp(at));
      expect(tomRingAt(item, at.add(const Duration(days: 1))), isNull);
    });

    test('R2-2: a before entry rings that long before due at its time', () {
      final item = _item(
        due: DateTime.utc(2026, 12, 30),
        reminders: [TomItemReminder(before: 'P1DT2H', time: '17:00')],
      );
      final moment = tomReminderEntryMoment(item.reminders.single, item.due)!;
      expect(moment, _l(2026, 12, 29, 15));
      expect(tomRingAt(item, _l(2026, 12, 29, 14, 59)), isNull);
      expect(tomRingAt(item, _l(2026, 12, 29, 15))!.entries, [0]);
      // A before entry without a due names no moment.
      expect(
        tomReminderEntryMoment(TomItemReminder(before: 'PT1H'), null),
        isNull,
      );
    });

    test('R2-3: an entry does not ring before its snoozed_until', () {
      final item = _item(
        reminders: [
          TomItemReminder(
            at: tomFormatMoment(_l(2026, 12, 27, 9)),
            snoozedUntil: tomFormatMoment(_l(2026, 12, 27, 10)),
          ),
        ],
      );
      expect(tomRingAt(item, _l(2026, 12, 27, 9, 30)), isNull);
      expect(tomRingAt(item, _l(2026, 12, 27, 10))!.entries, [0]);
      expect(tomUpcomingRings(item, _l(2026, 12, 27, 9, 30)), [
        _l(2026, 12, 27, 10),
      ]);
    });

    test('R2-4: what one item has due rings as one ring', () {
      final item = _item(
        due: DateTime.utc(2026, 12, 27),
        reminders: [
          TomItemReminder(at: tomFormatMoment(_l(2026, 12, 27, 8))),
          TomItemReminder(at: tomFormatMoment(_l(2026, 12, 27, 20))),
        ],
      );
      final ring = tomRingAt(item, _l(2026, 12, 27, 10))!;
      expect(ring.due, isTrue);
      expect(ring.entries, [0]);
      expect(ring.since, _l(2026, 12, 27, 8));
    });
  });

  group('R3 the remind schedule', () {
    test('R3-1: rings at next_remind; a calendar rule keeps its schedule, '
        'missed moments ring once', () {
      final item = _item(
        remind: TomTodoRepeat(rule: TomTodoRepeatRule.daily, time: '08:00'),
        nextRemind: tomFormatMoment(_l(2026, 12, 25, 8)),
      );
      final now = _l(2026, 12, 27, 12);
      final ring = tomRingAt(item, now)!;
      expect(ring.remind, isTrue);
      tomRecordRing(item, ring, now);
      expect(item.remindCount, 1);
      expect(item.nextRemind, tomFormatMoment(_l(2026, 12, 28, 8)));
      expect(tomRingAt(item, _l(2026, 12, 27, 23)), isNull);
    });

    test('R3-2: after counts from the reminder sent', () {
      final item = _item(
        remind: TomTodoRepeat(
          rule: TomTodoRepeatRule.after,
          unit: 'days',
          every: 2,
          time: '09:00',
        ),
        nextRemind: tomFormatMoment(_l(2026, 12, 20, 9)),
      );
      final now = _l(2026, 12, 27, 15);
      tomRecordRing(item, tomRingAt(item, now)!, now);
      expect(item.nextRemind, tomFormatMoment(_l(2026, 12, 29, 9)));
    });

    test('R3-3: count and until end the schedule', () {
      final counted = _item(
        remind: TomTodoRepeat(rule: TomTodoRepeatRule.daily, count: 2),
        nextRemind: tomFormatMoment(_l(2026, 12, 27)),
      )..remindCount = 1;
      final now = _l(2026, 12, 27, 1);
      tomRecordRing(counted, tomRingAt(counted, now)!, now);
      expect(counted.remindCount, 2);
      expect(counted.nextRemind, isNull);
      expect(counted.remind, isNotNull, reason: 'the rule is kept');

      final until = _item(
        remind: TomTodoRepeat(
          rule: TomTodoRepeatRule.daily,
          until: '2026-12-27',
        ),
        nextRemind: tomFormatMoment(_l(2026, 12, 27)),
      );
      tomRecordRing(until, tomRingAt(until, now)!, now);
      expect(until.nextRemind, isNull);
    });

    test('R3-4: the first moment of a schedule set now', () {
      final rule = TomTodoRepeat(rule: TomTodoRepeatRule.daily, time: '18:00');
      expect(
        tomFirstRemind(rule, _l(2026, 12, 27, 12)),
        tomFormatMoment(_l(2026, 12, 27, 18)),
      );
      expect(
        tomFirstRemind(
          TomTodoRepeat(rule: TomTodoRepeatRule.daily, count: 3),
          _l(2026, 12, 27),
          sent: 3,
        ),
        isNull,
      );
    });
  });

  group('R4 snooze and dismiss', () {
    test('R4-1: the steps — 5 min, 1 h, tomorrow at the default time, a '
        'time, a moment', () {
      final now = _l(2026, 12, 27, 10, 30);
      expect(tomSnoozeMoment('5m', now), _l(2026, 12, 27, 10, 35));
      expect(tomSnoozeMoment('1h', now), _l(2026, 12, 27, 11, 30));
      expect(
        tomSnoozeMoment('tomorrow', now, defaultTime: '08:15'),
        _l(2026, 12, 28, 8, 15),
      );
      expect(tomSnoozeMoment('14:00', now), _l(2026, 12, 27, 14));
      expect(tomSnoozeMoment('09:00', now), _l(2026, 12, 28, 9));
      expect(tomSnoozeMoment('2026-12-31 07:45', now), _l(2026, 12, 31, 7, 45));
      expect(tomSnoozeMoment('2026-12-01 07:45', now), isNull, reason: 'past');
      expect(tomSnoozeMoment('soon', now), isNull);
    });

    test('R4-2: Snooze writes snoozed_until and drops acknowledged; the due '
        'date gets an at entry; the schedule its next_remind', () {
      final item = _item(
        due: DateTime.utc(2026, 12, 27),
        reminders: [TomItemReminder(at: tomFormatMoment(_l(2026, 12, 27, 8)))],
        remind: TomTodoRepeat(rule: TomTodoRepeatRule.daily),
        nextRemind: tomFormatMoment(_l(2026, 12, 27)),
      );
      final now = _l(2026, 12, 27, 10);
      final ring = tomRingAt(item, now)!;
      tomRecordRing(item, ring, now);
      final until = _l(2026, 12, 27, 11);
      tomSnooze(item, ring, until);
      expect(item.reminders.first.snoozedUntil, tomFormatMoment(until));
      expect(item.reminders.first.acknowledged, isNull);
      expect(item.reminders.last.at, tomFormatMoment(until));
      expect(item.nextRemind, tomFormatMoment(until));
      expect(tomRingAt(item, _l(2026, 12, 27, 10, 59)), isNull);
      final again = tomRingAt(item, until)!;
      expect(again.entries, [0, 1]);
      expect(again.remind, isTrue);
      expect(again.due, isFalse, reason: 'due_reminded stays');
    });

    test('R4-3: Dismiss acknowledges what rang', () {
      final at = _l(2026, 12, 27, 8);
      final item = _item(reminders: [TomItemReminder(at: tomFormatMoment(at))]);
      final now = _l(2026, 12, 27, 9);
      tomDismiss(item, tomRingAt(item, now)!, now);
      expect(item.reminders.single.acknowledged, isNotNull);
      expect(tomRingAt(item, now), isNull);
    });
  });

  group('R5 repetition on completion', () {
    test('R5-1: a repeated item waits for its next repetition: next_repeat, '
        'repeat_count, due moved, at shifted, entries cleared', () {
      final item = _item(
        due: DateTime.utc(2026, 12, 27),
        repeat: TomTodoRepeat(
          rule: TomTodoRepeatRule.daily,
          every: 2,
          time: '09:00',
        ),
        nextRepeat: tomFormatMoment(_l(2026, 12, 27, 9)),
        repeatCount: 4,
        reminders: [
          TomItemReminder(
            at: tomFormatMoment(_l(2026, 12, 27, 8)),
            acknowledged: '2026-12-27T07:00:00Z',
          ),
          TomItemReminder(
            before: 'PT1H',
            time: '09:00',
            snoozedUntil: tomFormatMoment(_l(2026, 12, 27, 10)),
          ),
        ],
      )..workflow = (TomItemWorkflow()..dueReminded = '2026-12-27T09:00Z');
      final now = _l(2026, 12, 27, 18);
      final outcome = tomComplete(item, now, by: 'ann');
      expect(outcome.repeated, isTrue);
      expect(item.status, TomTodoStatus.waitingForRepeat);
      expect(item.nextRepeat, tomFormatMoment(_l(2026, 12, 29, 9)));
      expect(item.repeatCount, 5);
      expect(item.due, DateTime.utc(2026, 12, 29));
      expect(item.workflow!.dueReminded, isNull);
      expect(item.reminders[0].at, tomFormatMoment(_l(2026, 12, 29, 8)));
      expect(item.reminders[0].acknowledged, isNull);
      expect(item.reminders[1].snoozedUntil, isNull);
      expect(item.reminders[1].before, 'PT1H', reason: 'follows the new due');
      expect(tomRingAt(item, _l(2026, 12, 29, 12)), isNull, reason: 'waiting');
    });

    test('R5-2: without a due the at entries move by the step since last '
        'scheduled', () {
      final item = _item(
        repeat: TomTodoRepeat(rule: TomTodoRepeatRule.daily, time: '07:00'),
        nextRepeat: tomFormatMoment(_l(2026, 12, 26, 7)),
        reminders: [
          TomItemReminder(at: tomFormatMoment(_l(2026, 12, 26, 6, 30))),
        ],
      );
      tomComplete(item, _l(2026, 12, 26, 20));
      expect(item.nextRepeat, tomFormatMoment(_l(2026, 12, 27, 7)));
      expect(
        item.reminders.single.at,
        tomFormatMoment(_l(2026, 12, 27, 6, 30)),
      );
    });

    test('R5-3: the open subtasks are reopened by a repetition', () {
      final sub = TomItem(
        id: 's1',
        headline: 'Fill the can',
        status: TomTodoStatus.completed,
      );
      final item = _item(repeat: TomTodoRepeat(rule: TomTodoRepeatRule.daily))
        ..container = TomItemContainer(children: [TomItemInline(sub)]);
      final outcome = tomComplete(item, _l(2026, 12, 27, 18));
      expect(outcome.reopened, ['s1']);
      expect(sub.status, TomTodoStatus.notStarted);
    });

    test('R5-4: count and until end the series as completed', () {
      final counted = _item(
        repeat: TomTodoRepeat(rule: TomTodoRepeatRule.daily, count: 3),
        repeatCount: 2,
      );
      expect(tomComplete(counted, _l(2026, 12, 27)).repeated, isFalse);
      expect(counted.status, TomTodoStatus.completed);
      expect(counted.repeatCount, 2);

      final until = _item(
        repeat: TomTodoRepeat(
          rule: TomTodoRepeatRule.daily,
          until: '2026-12-27',
        ),
        nextRepeat: tomFormatMoment(_l(2026, 12, 27)),
      );
      tomComplete(until, _l(2026, 12, 27, 18));
      expect(until.status, TomTodoStatus.completed);
    });

    test('R5-5: a manual rule waits to be repeated by hand', () {
      final item = _item(
        due: DateTime.utc(2026, 12, 20),
        repeat: TomTodoRepeat(rule: TomTodoRepeatRule.manual),
      );
      expect(tomComplete(item, _l(2026, 12, 27)).repeated, isTrue);
      expect(item.status, TomTodoStatus.waitingForRepeat);
      expect(item.nextRepeat, isNull);
      expect(tomReturnWhenDue(item, _l(2027, 1, 1)), isFalse);
      tomRepeatByHand(item, _l(2026, 12, 28, 10));
      expect(item.status, TomTodoStatus.notStarted);
      expect(item.due, DateTime.utc(2026, 12, 28));
    });

    test('R5-6: back when due again, its schedule starting anew', () {
      final item = _item(
        status: TomTodoStatus.waitingForRepeat,
        nextRepeat: tomFormatMoment(_l(2026, 12, 29, 9)),
        repeat: TomTodoRepeat(rule: TomTodoRepeatRule.daily),
        remind: TomTodoRepeat(
          rule: TomTodoRepeatRule.after,
          unit: 'days',
          every: 1,
          time: '10:00',
        ),
      );
      expect(tomReturnWhenDue(item, _l(2026, 12, 29, 8)), isFalse);
      expect(tomReturnWhenDue(item, _l(2026, 12, 29, 9)), isTrue);
      expect(item.status, TomTodoStatus.notStarted);
      expect(item.nextRemind, tomFormatMoment(_l(2026, 12, 30, 10)));
    });

    test('R5-7: an item without a rule is completed', () {
      final item = _item();
      expect(tomComplete(item, _l(2026, 12, 27), by: 'ann').repeated, isFalse);
      expect(item.status, TomTodoStatus.completed);
      expect(item.completedBy, 'ann');
    });
  });

  group('R6 subtasks and groups', () {
    test('R6-1: the open subtasks are named, and completed when asked', () {
      final open = TomItem(id: 's1', headline: 'One');
      final done = TomItem(
        id: 's2',
        headline: 'Two',
        status: TomTodoStatus.completed,
      );
      final parent = _item()
        ..container = TomItemContainer(
          children: [TomItemInline(open), TomItemInline(done)],
        );
      expect([for (final s in tomOpenSubtasks(parent)) s.id], ['s1']);
      tomComplete(parent, _l(2026, 12, 27), completeSubtasks: true);
      expect(open.status, TomTodoStatus.completed);
      expect(parent.status, TomTodoStatus.completed);
    });

    test('R6-2: a workspace group todo completes itself once its members '
        'are done', () {
      final group = TomItem(
        id: 'g1',
        headline: 'Garden',
        status: TomTodoStatus.group,
        comprisedOf: const ['a', 'b'],
      );
      final a = TomItem(
        id: 'a',
        headline: 'a',
        status: TomTodoStatus.completed,
      );
      final b = TomItem(id: 'b', headline: 'b');
      expect(tomSettleGroup(group, [a, b], _l(2026, 12, 27)), isFalse);
      b.status = TomTodoStatus.cancelled;
      expect(tomSettleGroup(group, [a, b], _l(2026, 12, 27)), isTrue);
      expect(group.status, TomTodoStatus.completed);
    });
  });

  group('R7 the rules\' moments', () {
    final from = _l(2026, 12, 27, 12); // a Sunday
    test('R7-1: weekly on given weekdays, every other week', () {
      final rule = TomTodoRepeat(
        rule: TomTodoRepeatRule.weekly,
        weekdays: const ['mon', 'thu'],
        time: '09:00',
      );
      expect(rule.nextAfter(from), _l(2026, 12, 28, 9));
      expect(rule.nextAfter(_l(2026, 12, 28, 10)), _l(2026, 12, 31, 9));
    });

    test('R7-2: monthly on the last day, the nth weekday, the first '
        'working day', () {
      expect(
        TomTodoRepeat(
          rule: TomTodoRepeatRule.monthly,
          lastDay: true,
        ).nextAfter(_l(2027, 2, 1)),
        _l(2027, 2, 28),
      );
      expect(
        TomTodoRepeat(
          rule: TomTodoRepeatRule.monthly,
          nth: 2,
          weekday: 'tue',
        ).nextAfter(from),
        _l(2027, 1, 12),
      );
      expect(
        TomTodoRepeat(
          rule: TomTodoRepeatRule.monthly,
          workingDay: 'first',
        ).nextAfter(from),
        _l(2027, 1, 1),
      );
    });

    test('R7-3: yearly in its month; after months clamps the day', () {
      expect(
        TomTodoRepeat(
          rule: TomTodoRepeatRule.yearly,
          month: 3,
          day: 15,
        ).nextAfter(from),
        _l(2027, 3, 15),
      );
      expect(
        TomTodoRepeat(
          rule: TomTodoRepeatRule.after,
          unit: 'months',
        ).nextAfter(_l(2027, 1, 31, 10)),
        _l(2027, 2, 28),
      );
    });
  });

  group('R8 the nearest moments', () {
    test('R8-1: the nearest moments across items, at most the limit', () {
      final items = [
        for (var i = 0; i < 70; i++)
          (
            'item$i',
            _item(
              reminders: [
                TomItemReminder(
                  at: tomFormatMoment(
                    _l(2027, 1, 1).add(Duration(hours: 70 - i)),
                  ),
                ),
              ],
            ),
          ),
      ];
      final nearest = tomNearestRings(items, _l(2026, 12, 31));
      expect(nearest, hasLength(64));
      expect(nearest.first.$1, 'item69');
      expect(nearest.first.$2.isBefore(nearest.last.$2), isTrue);
    });
  });

  group('R9 the file', () {
    test('R9-1: what a ring writes round-trips through a todo file, the '
        'layout kept', () {
      final text = File(
        'test/fixtures/reminder_examples.yaml',
      ).readAsStringSync();
      final file = TomTodoFile.parse(text);
      final entry = file.entries.first;
      final item = entry.item!.copy();
      final now = _l(2026, 12, 27, 10);
      tomRecordRing(item, tomRingAt(item, now)!, now);
      final written = file.withItem(entry.index, item);
      expect(written, contains('shared with the VS Code extension'));
      expect(written, contains('due_reminded: '));
      expect(written, contains('acknowledged: '));
      final reread = TomTodoFile.parse(written).entries.first.item!;
      expect(tomRingAt(reread, now), isNull);
    });
  });
}
