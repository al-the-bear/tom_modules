/// A repeated task with alarms across the wire (webwork D9 §6.3, amended by
/// 03a_woneb12): `DTSTART`, a floating timed `DUE`, the `RRULE` with its
/// `COUNT` moved forward, the extension properties, and `VALARM`s with RFC
/// 9074 acknowledgement and snooze.
library;

import 'package:test/test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';

const _codec = ICalendarCodec(
  prodId: '-//Test//tom_calendar_model//EN',
  extensionPrefix: 'X-TEST',
);

CalendarTask _repeated() => CalendarTask(
  id: 'water',
  title: 'Water the plants',
  due: DateTime.utc(2026, 12, 18),
  dueTime: '08:00',
  start: DateTime.utc(2026, 12, 17),
  recurrence: 'FREQ=WEEKLY;COUNT=10;BYDAY=MO,FR',
  repeatCount: 3,
  remind: 'rule=daily;time=07:30',
  flagged: true,
  alarms: [
    CalendarTaskAlarm(beforeEnd: const Duration(minutes: -15)),
    CalendarTaskAlarm(
      uid: 'water-at',
      at: DateTime.utc(2026, 12, 18, 6, 30),
      atText: '2026-12-18T07:30+01:00',
      acknowledged: DateTime.utc(2026, 12, 18, 6, 31),
      snoozedUntil: DateTime.utc(2026, 12, 18, 6, 41),
    ),
    CalendarTaskAlarm(afterStart: const Duration(days: 1, hours: 2)),
  ],
);

List<String> _lines(String ics) {
  final out = <String>[];
  for (final line in ics.split('\r\n')) {
    if (line.startsWith(' ') && out.isNotEmpty) {
      out.add(out.removeLast() + line.substring(1));
    } else if (line.isNotEmpty) {
      out.add(line);
    }
  }
  return out;
}

void main() {
  // The package's words, mounted under its name as an application mounts them.
  setUp(() => PackageTexts.load('tom_calendar_model').install());
  group('TASKREP-1 writing', () {
    final lines = _lines(
      _codec.encode(tasks: [ICalendarTask(task: _repeated())]),
    );

    test('TASKREP-1-A: DTSTART and DUE are the floating due moment, the '
        'start travels as <prefix>-START', () {
      expect(
        lines,
        containsAll(['DTSTART:20261218T080000', 'DUE:20261218T080000']),
      );
      expect(lines, contains('X-TEST-START:20261217'));
    });

    test('TASKREP-1-B: COUNT is reduced by the repetitions done, which '
        'travel as <prefix>-REPEAT-COUNT', () {
      expect(lines, contains('RRULE:FREQ=WEEKLY;COUNT=7;BYDAY=MO,FR'));
      expect(lines, contains('X-TEST-REPEAT-COUNT:3'));
    });

    test('TASKREP-1-C: the schedule and the flag', () {
      expect(lines, contains('X-TEST-REMIND:rule=daily\\;time=07:30'));
      expect(lines, contains('X-TEST-FLAG:TRUE'));
    });

    test('TASKREP-1-D: one VALARM per alarm, the snooze a second one', () {
      expect(lines, contains('TRIGGER;RELATED=END:-PT15M'));
      expect(lines, contains('UID:water-alarm-1'));
      expect(lines, contains('TRIGGER;VALUE=DATE-TIME:20261218T063000Z'));
      expect(lines, contains('ACKNOWLEDGED:20261218T063100Z'));
      expect(lines, contains('X-TEST-AT:2026-12-18T07:30+01:00'));
      expect(lines, contains('RELATED-TO;RELTYPE=SNOOZE:water-at'));
      expect(lines, contains('TRIGGER;VALUE=DATE-TIME:20261218T064100Z'));
      expect(lines, contains('TRIGGER:P1DT2H'));
      expect(lines.where((l) => l == 'BEGIN:VALARM'), hasLength(4));
      expect(
        lines.where((l) => l == 'DESCRIPTION:Water the plants'),
        hasLength(4),
      );
    });

    test('TASKREP-1-E: a task that does not repeat has a date DTSTART and '
        'no RRULE', () {
      final plain = _lines(
        _codec.encode(
          tasks: [
            ICalendarTask(
              task: CalendarTask(
                id: 'p',
                title: 'P',
                start: DateTime.utc(2026, 12, 1),
                due: DateTime.utc(2026, 12, 3),
              ),
            ),
          ],
        ),
      );
      expect(
        plain,
        containsAll(['DTSTART;VALUE=DATE:20261201', 'DUE;VALUE=DATE:20261203']),
      );
      expect(plain.where((l) => l.startsWith('RRULE')), isEmpty);
      expect(plain.where((l) => l.startsWith('X-TEST-START')), isEmpty);
    });
  });

  test('TASKREP-2: the producer\'s own file reads back to the same task, '
      'COUNT restored', () {
    final decoded = _codec.decode(
      _codec.encode(tasks: [ICalendarTask(task: _repeated())]),
    );
    final task = decoded.tasks.single.task;
    final expected = _repeated();
    expect(task.recurrence, 'FREQ=WEEKLY;COUNT=10;BYDAY=MO,FR');
    expect(task.alarms[0].uid, 'water-alarm-1');
    expect(task.alarms[2].uid, 'water-alarm-3');
    // The minted alarm ids are the only difference.
    expect(
      task,
      CalendarTask(
        id: expected.id,
        title: expected.title,
        due: expected.due,
        dueTime: expected.dueTime,
        start: expected.start,
        recurrence: expected.recurrence,
        repeatCount: expected.repeatCount,
        remind: expected.remind,
        flagged: true,
        alarms: [
          expected.alarms[0].withUid('water-alarm-1'),
          expected.alarms[1],
          expected.alarms[2].withUid('water-alarm-3'),
        ],
      ),
    );
    expect(decoded.warnings, isEmpty);
  });

  test('TASKREP-3: a foreign VTODO — a UTC DUE kept as its wall clock, an '
      'audio alarm, an alarm REPEAT reported', () {
    final decoded = _codec.decode(
      'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//Other//EN\r\n'
      'BEGIN:VTODO\r\nUID:x\r\nSUMMARY:Call\r\nDUE:20261220T170000Z\r\n'
      'RRULE:FREQ=MONTHLY;BYMONTHDAY=-1\r\n'
      'BEGIN:VALARM\r\nACTION:AUDIO\r\nTRIGGER:-PT1H\r\nREPEAT:2\r\n'
      'DURATION:PT5M\r\nEND:VALARM\r\n'
      'END:VTODO\r\nEND:VCALENDAR\r\n',
    );
    final task = decoded.tasks.single.task;
    expect(task.due, DateTime.utc(2026, 12, 20));
    expect(task.dueTime, '17:00');
    expect(task.recurrence, 'FREQ=MONTHLY;BYMONTHDAY=-1');
    expect(task.alarms.single.afterStart, const Duration(hours: -1));
    expect(
      decoded.warnings.map((w) => w.kind),
      containsAll([
        ICalendarWarningKind.assumedUtc,
        ICalendarWarningKind.droppedProperty,
      ]),
    );
    expect(
      decoded.warnings.map((w) => w.message).join('\n'),
      allOf(contains('REPEAT'), contains('DURATION')),
    );
  });

  test('TASKREP-4: an event\'s VALARM is its alert, not a task alarm', () {
    final decoded = _codec.decode(
      'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//Other//EN\r\n'
      'BEGIN:VEVENT\r\nUID:e\r\nSUMMARY:E\r\nDTSTART:20261220T170000Z\r\n'
      'DTEND:20261220T180000Z\r\n'
      'BEGIN:VALARM\r\nACTION:DISPLAY\r\nTRIGGER:-PT1H\r\nEND:VALARM\r\n'
      'END:VEVENT\r\nEND:VCALENDAR\r\n',
    );
    expect(decoded.events, hasLength(1));
    expect(decoded.events.single.appointment.alerts, [
      CalendarAlertLead(1, CalendarAlertUnit.hours),
    ]);
    expect(decoded.warnings, isEmpty);
  });

  test('TASKREP-5: an alarm needs exactly one trigger, a due time a due '
      'date', () {
    expect(() => CalendarTaskAlarm(), throwsArgumentError);
    expect(
      () => CalendarTaskAlarm(beforeEnd: Duration.zero, at: DateTime.utc(2026)),
      throwsArgumentError,
    );
    expect(
      () => CalendarTask(id: 'a', title: 'A', dueTime: '08:00'),
      throwsArgumentError,
    );
    expect(
      () => CalendarTask(
        id: 'a',
        title: 'A',
        due: DateTime.utc(2026),
        dueTime: '8',
      ),
      throwsArgumentError,
    );
  });
}
