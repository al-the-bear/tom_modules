/// An appointment's alerts (webwork 06_woneb16): up to five, each some
/// minutes, hours or days before the start; null leaves them to the reader's
/// default, an empty list rings none. The YAML map and the iCalendar codec
/// (`VALARM` before the start, `<prefix>-ALERTS:NONE`) carry both.
library;

import 'package:test/test.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _codec = ICalendarCodec(
  prodId: '-//Test//tom_calendar_model//EN',
  extensionPrefix: 'X-TEST',
);

CalendarAlertLead _m(int n) => CalendarAlertLead(n, CalendarAlertUnit.minutes);
CalendarAlertLead _h(int n) => CalendarAlertLead(n, CalendarAlertUnit.hours);
CalendarAlertLead _d(int n) => CalendarAlertLead(n, CalendarAlertUnit.days);

CalendarAppointment _meeting({List<CalendarAlertLead>? alerts}) =>
    CalendarAppointment(
      id: 'a1',
      title: 'Planning',
      start: DateTime.utc(2026, 12, 28, 9),
      end: DateTime.utc(2026, 12, 28, 10),
      recurrence: 'FREQ=WEEKLY',
      alerts: alerts,
    );

String _ics(String body) =>
    'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//Other//EN\r\n'
    'BEGIN:VEVENT\r\nUID:e1\r\nDTSTAMP:19700101T000000Z\r\n'
    'DTSTART:20261228T090000Z\r\nDTEND:20261228T100000Z\r\nSUMMARY:Call\r\n'
    '$body'
    'END:VEVENT\r\nEND:VCALENDAR\r\n';

String _alarm(String trigger) =>
    'BEGIN:VALARM\r\nACTION:DISPLAY\r\nDESCRIPTION:Call\r\n'
    '$trigger\r\nEND:VALARM\r\n';

void main() {
  setUp(() => PackageTexts.load('tom_calendar_model').install());

  group('a lead', () {
    test('is written <n>m, <n>h or <n>d and read back [1226]', () {
      for (final written in ['0m', '10m', '2h', '1d', '999d']) {
        expect(CalendarAlertLead.parse(written).encode(), written);
      }
      expect(CalendarAlertLead.parse('2h').duration, const Duration(hours: 2));
      for (final wrong in ['', '10', '10s', '-5m', '1000m', '1w', 'm']) {
        expect(CalendarAlertLead.tryParse(wrong), isNull, reason: wrong);
      }
      expect(() => CalendarAlertLead.parse('x'), throwsFormatException);
    });

    test('keeps its unit: 1 day is not 24 hours, though they come together '
        '[1226]', () {
      expect(_d(1), isNot(_h(24)));
      expect(_d(1).duration, _h(24).duration);
    });

    test('is read from a duration in the largest whole unit [1226]', () {
      expect(
        CalendarAlertLead.fromDuration(const Duration(minutes: 90)),
        _m(90),
      );
      expect(CalendarAlertLead.fromDuration(const Duration(hours: 3)), _h(3));
      expect(CalendarAlertLead.fromDuration(const Duration(days: 2)), _d(2));
      expect(CalendarAlertLead.fromDuration(Duration.zero), _d(0));
      expect(
        CalendarAlertLead.fromDuration(const Duration(minutes: 1000)),
        isNull,
        reason: '1000 minutes is no whole hour and too many minutes',
      );
      expect(
        CalendarAlertLead.fromDuration(const Duration(seconds: 30)),
        isNull,
      );
      expect(
        CalendarAlertLead.fromDuration(const Duration(minutes: -5)),
        isNull,
      );
    });
  });

  group('an appointment\'s alerts', () {
    test('are kept soonest first, each moment once, at most five [1226]', () {
      final a = _meeting(alerts: [_d(1), _m(10), _h(24), _m(0)]);
      expect(a.alerts, [_m(0), _m(10), _d(1)]);
      expect(
        () => _meeting(alerts: [_m(1), _m(2), _m(3), _m(4), _m(5), _m(6)]),
        throwsArgumentError,
      );
      expect(
        () => a.alerts = [_m(1), _m(2), _m(3), _m(4), _m(5), _m(6)],
        throwsArgumentError,
      );
      a.alerts = [_h(1)];
      expect(a.alerts, [_h(1)]);
    });

    test('null and empty are told apart in the map, and both round-trip '
        '[1226]', () {
      final unset = _meeting();
      expect(unset.toMap().containsKey('alerts'), isFalse);
      expect(CalendarAppointment.fromMap(unset.toMap()).alerts, isNull);

      final none = _meeting(alerts: const []);
      expect(none.toMap()['alerts'], isEmpty);
      expect(CalendarAppointment.fromMap(none.toMap()).alerts, isEmpty);
      expect(none, isNot(unset));

      final some = _meeting(alerts: [_h(2), _m(10)]);
      expect(some.toMap()['alerts'], ['10m', '2h']);
      expect(CalendarAppointment.fromMap(some.toMap()), some);
    });

    test('a map with a wrong alert is refused [1226]', () {
      final map = _meeting().toMap();
      expect(
        () => CalendarAppointment.fromMap({...map, 'alerts': '10m'}),
        throwsFormatException,
      );
      expect(
        () => CalendarAppointment.fromMap({
          ...map,
          'alerts': ['10s'],
        }),
        throwsFormatException,
      );
      expect(
        () => CalendarAppointment.fromMap({
          ...map,
          'alerts': ['1m', '2m', '3m', '4m', '5m', '6m'],
        }),
        throwsFormatException,
      );
    });

    test('travel with a copy, an occurrence and every series edit [1226]', () {
      final a = _meeting(alerts: [_m(15)]);
      expect(a.copy().alerts, [_m(15)]);
      expect(a.occurrenceAt(DateTime.utc(2027, 1, 4, 9)).alerts, [_m(15)]);
      expect(CalendarAppointmentEditing.setAllDay(a, true).alerts, [_m(15)]);
      final edited = a.copy()..alerts = [_d(1)];
      final replaced = CalendarOccurrenceEdit.replaceSeries(
        [a],
        appointmentId: 'a1',
        edited: edited,
      );
      expect(replaced.single.alerts, [_d(1)]);
      final detached = CalendarOccurrenceEdit.detachOccurrence(
        [a],
        appointmentId: 'a1',
        occurrenceStart: DateTime.utc(2027, 1, 4, 9),
        edited: a.occurrenceAt(DateTime.utc(2027, 1, 4, 9)),
        newId: 'a2',
      );
      expect(detached.last.alerts, [_m(15)]);
    });
  });

  group('the iCalendar codec', () {
    test('writes one VALARM per alert before the start, and reads them back '
        '[1226]', () {
      final a = _meeting(alerts: [_m(10), _h(2), _d(1)]);
      final ics = _codec.encode(events: [ICalendarEvent(appointment: a)]);
      expect(ics, contains('TRIGGER:-PT10M\r\n'));
      expect(ics, contains('TRIGGER:-PT2H\r\n'));
      expect(ics, contains('TRIGGER:-P1D\r\n'));
      expect(ics, contains('UID:a1-alert-3\r\n'));
      expect(ics, isNot(contains('X-TEST-ALERTS')));
      final back = _codec.decode(ics);
      expect(back.warnings, isEmpty);
      expect(back.events.single.appointment.alerts, [_m(10), _h(2), _d(1)]);
    });

    test('an alert at the start is TRIGGER:PT0S [1226]', () {
      final ics = _codec.encode(
        events: [
          ICalendarEvent(appointment: _meeting(alerts: [_m(0)])),
        ],
      );
      expect(ics, contains('TRIGGER:PT0S\r\n'));
      expect(_codec.decode(ics).events.single.appointment.alerts, [_d(0)]);
    });

    test('no alerts and the default are told apart [1226]', () {
      final none = _codec.encode(
        events: [ICalendarEvent(appointment: _meeting(alerts: const []))],
      );
      expect(none, contains('X-TEST-ALERTS:NONE\r\n'));
      expect(none, isNot(contains('VALARM')));
      expect(_codec.decode(none).events.single.appointment.alerts, isEmpty);

      final unset = _codec.encode(
        events: [ICalendarEvent(appointment: _meeting())],
      );
      expect(unset, isNot(contains('X-TEST-ALERTS')));
      expect(unset, isNot(contains('VALARM')));
      expect(_codec.decode(unset).events.single.appointment.alerts, isNull);
    });

    test('a foreign alarm that is no lead is dropped and reported [1226]', () {
      final result = _codec.decode(
        _ics(
          _alarm('TRIGGER:-PT15M') +
              _alarm('TRIGGER;VALUE=DATE-TIME:20261228T080000Z') +
              _alarm('TRIGGER:PT5M') +
              _alarm('TRIGGER;RELATED=END:-PT5M'),
        ),
      );
      expect(result.events.single.appointment.alerts, [_m(15)]);
      final dropped = [
        for (final w in result.warnings)
          if ('${w.message}'.contains('which is no time before the start')) w,
      ];
      expect(dropped, hasLength(3));
      expect(
        result.warnings.where((w) => '${w.message}'.contains('VALARM')),
        isEmpty,
        reason: 'an event\'s VALARM is read, not dropped whole',
      );
    });

    test('a placeholder alarm (ACTION:NONE) is no alert [1226]', () {
      final result = _codec.decode(
        _ics('BEGIN:VALARM\r\nACTION:NONE\r\nTRIGGER:-PT10M\r\nEND:VALARM\r\n'),
      );
      expect(result.events.single.appointment.alerts, isNull);
      expect(
        result.warnings.map((w) => '${w.message}'),
        contains(contains('is a placeholder that rings nothing')),
      );
    });

    test('more than five alarms keep the five soonest, reported [1226]', () {
      final result = _codec.decode(
        _ics(
          [
            for (final t in [
              '-P2D',
              '-PT5M',
              '-PT1H',
              '-P1D',
              '-PT10M',
              '-PT2H',
            ])
              _alarm('TRIGGER:$t'),
          ].join(),
        ),
      );
      expect(result.events.single.appointment.alerts, [
        _m(5),
        _m(10),
        _h(1),
        _h(2),
        _d(1),
      ]);
      expect(
        result.warnings.map((w) => '${w.message}'),
        contains(contains('has 6 alarms; an appointment keeps 5')),
      );
    });
  });
}
