/// webwork 05d_woneb17 — the package says its sentences through its texts
/// (`lib/resources/tom_calendar_model_en.json`): the repeat rule as one entry
/// with weekday and month names from the date formatter, explicit texts when
/// a caller passes them, and the id with its values when no texts are
/// installed.
library;

import 'package:test/test.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomTextResourceProvider, TomTexts;
import 'package:tom_resource_testing/tom_resource_testing.dart';

CalendarAppointment _series(
  String? rrule, {
  List<DateTime> except = const [],
}) => CalendarAppointment(
  id: 'a',
  title: 'A',
  start: DateTime.utc(2026, 7, 6, 9),
  end: DateTime.utc(2026, 7, 6, 10),
  recurrence: rrule,
  exceptions: except,
);

void main() {
  setUp(() => PackageTexts.load('tom_calendar_model').install());
  tearDown(TomTextResourceProvider.clearAppResourceProvider);

  group('WONEB17 the repeat rule in one sentence', () {
    test('WONEB17-1: weekdays joined, a count, exceptions joined', () {
      expect(
        calendarDescribeRecurrence(
          _series(
            'FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,WE,TH;COUNT=5',
            except: [
              DateTime.utc(2026, 7, 13, 9),
              DateTime.utc(2026, 7, 20, 9),
            ],
          ),
        ),
        'Repeats every 2 weeks on Monday, Wednesday and Thursday, 5 times; '
        'except 2026-07-13 09:00 UTC and 2026-07-20 09:00 UTC',
      );
    });

    test('WONEB17-2: once, until, an ordinal weekday, a month', () {
      expect(
        calendarDescribeRecurrence(_series('FREQ=DAILY;COUNT=1')),
        'Repeats every day, once',
      );
      expect(
        calendarDescribeRecurrence(
          _series('FREQ=DAILY;INTERVAL=3;UNTIL=20260801T090000Z'),
        ),
        'Repeats every 3 days, until 2026-08-01 09:00 UTC',
      );
      expect(
        calendarDescribeRecurrence(_series('FREQ=MONTHLY;BYDAY=-1FR')),
        'Repeats every month on the last Friday',
      );
      expect(
        calendarDescribeRecurrence(_series('FREQ=MONTHLY;BYMONTHDAY=15')),
        'Repeats every month on day 15',
      );
      expect(
        calendarDescribeRecurrence(_series('FREQ=YEARLY;BYMONTH=3;BYDAY=2TU')),
        'Repeats every year in March on the second Tuesday',
      );
      expect(calendarDescribeRecurrence(_series(null)), '');
    });

    test('WONEB17-3: a rule outside the subset is quoted', () {
      expect(
        calendarDescribeRecurrence(_series('FREQ=HOURLY')),
        'Repeats by a custom rule: FREQ=HOURLY',
      );
    });
  });

  test('WONEB17-4: a caller\'s own texts are read instead', () {
    final texts = TomTexts(
      null,
      TomTextResourceProvider.from({
        'times': {
          'allDayText': {'label': 'ganztags'},
        },
      }),
    );
    final holiday = CalendarAppointment(
      id: 'h',
      title: 'H',
      allDay: true,
      start: DateTime.utc(2026, 8, 1),
      end: DateTime.utc(2026, 8, 1),
    );
    expect(calendarDescribeTimes(holiday, texts: texts), 'ganztags');
  });

  test('WONEB17-5: without texts installed, the id is shown with its '
      'values', () {
    TomTextResourceProvider.clearAppResourceProvider();
    expect(
      calendarDescribeRecurrence(_series('FREQ=HOURLY')),
      'tom_calendar_model.recurrence.customText.label (rule: FREQ=HOURLY)',
    );
    final decoded =
        const ICalendarCodec(prodId: 'test', extensionPrefix: 'X-TEST').decode(
          'BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:x\r\nSUMMARY:S\r\n'
          'END:VEVENT\r\nEND:VCALENDAR\r\n',
        );
    expect(
      decoded.warnings.single.message,
      'tom_calendar_model.import.eventMissingText.label '
      '(uid: x, property: DTSTART)',
    );
  });
}
