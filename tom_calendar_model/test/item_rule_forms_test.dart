/// The rule forms a repeated item needs, read outside the original subset:
/// the last day, a day 29–31 falling back in a shorter month, the first or
/// last working day, and the yearly forms with one `BYMONTH` (webwork D9
/// §4.1, amended by 03a_woneb12). Each is read, written back byte for byte
/// and expanded.
library;

import 'package:test/test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';

List<DateTime> _expand(String rrule, DateTime start, DateTime to) =>
    CalendarRecurrenceRule.tryParse(rrule, start: start)!.expandUpTo(start, to);

void main() {
  // The package's words, mounted under its name as an application mounts them.
  setUp(() => PackageTexts.load('tom_calendar_model').install());
  group('ITEMRULE-1 every form round-trips byte for byte', () {
    for (final rrule in [
      'FREQ=MONTHLY;BYMONTHDAY=-1',
      'FREQ=MONTHLY;INTERVAL=2;BYMONTHDAY=28,29,30,31;BYSETPOS=-1',
      'FREQ=MONTHLY;BYMONTHDAY=28,29;BYSETPOS=-1',
      'FREQ=MONTHLY;COUNT=6;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=1',
      'FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1',
      'FREQ=YEARLY;BYMONTH=11;BYDAY=4TH',
      'FREQ=YEARLY;BYMONTH=2;BYMONTHDAY=-1',
      'FREQ=YEARLY;BYMONTH=4;BYMONTHDAY=28,29,30;BYSETPOS=-1',
      'FREQ=YEARLY;BYMONTH=1;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=1',
    ]) {
      test('ITEMRULE-1: $rrule', () {
        final rule = CalendarRecurrenceRule.tryParse(rrule);
        expect(rule, isNotNull);
        expect(rule!.format(), rrule);
      });
    }
  });

  group('ITEMRULE-2 expansion', () {
    test('ITEMRULE-2-A: day 31 takes a shorter month\'s last day', () {
      expect(
        _expand(
          'FREQ=MONTHLY;BYMONTHDAY=28,29,30,31;BYSETPOS=-1',
          DateTime.utc(2027, 1, 31, 9),
          DateTime.utc(2027, 4, 30, 23),
        ),
        [
          DateTime.utc(2027, 1, 31, 9),
          DateTime.utc(2027, 2, 28, 9),
          DateTime.utc(2027, 3, 31, 9),
          DateTime.utc(2027, 4, 30, 9),
        ],
      );
    });

    test('ITEMRULE-2-B: the last day of each month', () {
      expect(
        _expand(
          'FREQ=MONTHLY;BYMONTHDAY=-1',
          DateTime.utc(2028, 1, 31),
          DateTime.utc(2028, 3, 31),
        ),
        [
          DateTime.utc(2028, 1, 31),
          DateTime.utc(2028, 2, 29),
          DateTime.utc(2028, 3, 31),
        ],
      );
    });

    test('ITEMRULE-2-C: the first and the last working day', () {
      expect(
        _expand(
          'FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=1',
          DateTime.utc(2026, 8, 3),
          DateTime.utc(2026, 11, 30),
        ),
        [
          DateTime.utc(2026, 8, 3),
          DateTime.utc(2026, 9, 1),
          DateTime.utc(2026, 10, 1),
          DateTime.utc(2026, 11, 2),
        ],
      );
      expect(
        _expand(
          'FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1',
          DateTime.utc(2026, 1, 30),
          DateTime.utc(2026, 3, 31),
        ),
        [
          DateTime.utc(2026, 1, 30),
          DateTime.utc(2026, 2, 27),
          DateTime.utc(2026, 3, 31),
        ],
      );
    });

    test('ITEMRULE-2-D: a yearly nth weekday in its month, and the last day '
        'of February', () {
      expect(
        _expand(
          'FREQ=YEARLY;BYMONTH=11;BYDAY=4TH',
          DateTime.utc(2026, 11, 26),
          DateTime.utc(2028, 12, 31),
        ),
        [
          DateTime.utc(2026, 11, 26),
          DateTime.utc(2027, 11, 25),
          DateTime.utc(2028, 11, 23),
        ],
      );
      expect(
        _expand(
          'FREQ=YEARLY;BYMONTH=2;BYMONTHDAY=-1',
          DateTime.utc(2027, 2, 28),
          DateTime.utc(2028, 12, 31),
        ),
        [DateTime.utc(2027, 2, 28), DateTime.utc(2028, 2, 29)],
      );
    });
  });

  test('ITEMRULE-3: shapes outside the forms stay outside the subset', () {
    for (final rrule in [
      'FREQ=MONTHLY;BYMONTHDAY=-2',
      'FREQ=MONTHLY;BYMONTHDAY=-1,15',
      'FREQ=MONTHLY;BYMONTHDAY=27,28;BYSETPOS=-1',
      'FREQ=MONTHLY;BYMONTHDAY=28,30;BYSETPOS=-1',
      'FREQ=MONTHLY;BYMONTHDAY=28,29;BYSETPOS=1',
      'FREQ=MONTHLY;BYDAY=MO,TU;BYSETPOS=1',
      'FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=2',
      'FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR',
      'FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=1',
      'FREQ=YEARLY;BYDAY=4TH',
      'FREQ=YEARLY;BYMONTH=11,12;BYDAY=4TH',
      'FREQ=MONTHLY;BYMONTH=11;BYDAY=4TH',
      'FREQ=YEARLY;BYMONTH=11;BYDAY=TH',
    ]) {
      expect(CalendarRecurrenceRule.tryParse(rrule), isNull, reason: rrule);
    }
  });

  group('ITEMRULE-4 sentences and the editor', () {
    String says(String rrule, DateTime start) => calendarDescribeRecurrence(
      CalendarAppointment(
        id: 'a',
        title: 'A',
        start: start,
        end: start.add(const Duration(hours: 1)),
        recurrence: rrule,
      ),
    );

    test('ITEMRULE-4-A: each form is said in words', () {
      final start = DateTime.utc(2027, 1, 31, 9);
      expect(
        says('FREQ=MONTHLY;BYMONTHDAY=28,29,30,31;BYSETPOS=-1', start),
        'Repeats every month on day 31, or the last day of a shorter month',
      );
      expect(
        says('FREQ=MONTHLY;BYMONTHDAY=-1', start),
        'Repeats every month on the last day',
      );
      expect(
        says(
          'FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=1',
          DateTime.utc(2026, 8, 3),
        ),
        'Repeats every month on the first working day',
      );
      expect(
        says('FREQ=YEARLY;BYMONTH=11;BYDAY=4TH', DateTime.utc(2026, 11, 26)),
        'Repeats every year in November on the fourth Thursday',
      );
    });

    test('ITEMRULE-4-B: the editor\'s controls leave the forms read-only', () {
      for (final rrule in [
        'FREQ=MONTHLY;BYMONTHDAY=-1',
        'FREQ=MONTHLY;BYMONTHDAY=28,29;BYSETPOS=-1',
        'FREQ=YEARLY;BYMONTH=11;BYDAY=4TH',
      ]) {
        expect(
          CalendarRecurrenceEditing.isInterpretable(rrule),
          isFalse,
          reason: rrule,
        );
      }
      expect(
        CalendarRecurrenceEditing.isInterpretable('FREQ=MONTHLY;BYMONTHDAY=15'),
        isTrue,
      );
    });

    test('ITEMRULE-4-C: shifting days keeps the last day and the form', () {
      final rule = CalendarRecurrenceRule.tryParse(
        'FREQ=YEARLY;BYMONTH=2;BYMONTHDAY=-1',
      )!;
      expect(CalendarRecurrenceEditing.shiftDays(rule, 1), rule);
    });
  });
}
