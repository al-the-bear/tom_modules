/// webwork 07_woneb9 — the day view, the agenda, and a calendar grid moved
/// by its host's date picker.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_calendar_ui/tom_calendar_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

final _clock = CalendarClock.fixed(DateTime.utc(2026, 12, 27, 10));

CalendarAppointment _a(String id, DateTime start, {bool allDay = false}) =>
    CalendarAppointment(
      id: id,
      title: 'Event $id',
      start: start,
      end: allDay ? start : start.add(const Duration(hours: 1)),
      allDay: allDay,
    );

final _appointments = [
  _a('late', DateTime.utc(2026, 12, 27, 15)),
  _a('early', DateTime.utc(2026, 12, 27, 8)),
  _a('allday', DateTime.utc(2026, 12, 27), allDay: true),
  _a('next', DateTime.utc(2026, 12, 29, 9)),
];

List<TomCalendarOccurrence> _on(DateTime day) => [
  for (final a in _appointments)
    for (final o in a.occurrencesOn(DateTime.utc(day.year, day.month, day.day)))
      TomCalendarOccurrence(appointment: o, series: a),
];

Future<void> _pump(WidgetTester tester, Widget Function() build) async {
  await tester.pumpWidget(
    MaterialApp(home: Scaffold(body: runInScopePath('tom_calendar_ui', build))),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('CA-1: the day view lists a day\'s occurrences, all-day first, '
      'then by start; a tap opens one [1227]', (tester) async {
    final opened = <String>[];
    await _pump(
      tester,
      () => TomCalendarDayView(
        day: DateTime(2026, 12, 27),
        occurrencesOn: _on,
        clock: _clock,
        onOpen: (o) => opened.add(o.appointment.id),
      ),
    );
    final y = [
      for (final t in ['Event allday', 'Event early', 'Event late'])
        tester.getTopLeft(find.text(t)).dy,
    ];
    expect(y, orderedEquals([...y]..sort()));
    await tester.tap(find.text('Event early'));
    expect(opened, ['early']);
  });

  testWidgets('CA-2: an empty day says so [1227]', (tester) async {
    await _pump(
      tester,
      () => TomCalendarDayView(
        day: DateTime(2026, 12, 28),
        occurrencesOn: _on,
        clock: _clock,
      ),
    );
    expect(find.text('Nothing on this day.'), findsOneWidget);
  });

  testWidgets('CA-3: the agenda groups the days that have occurrences '
      '[1227]', (tester) async {
    await _pump(
      tester,
      () => TomCalendarAgenda(
        from: DateTime(2026, 12, 27),
        days: 7,
        occurrencesOn: _on,
        clock: _clock,
      ),
    );
    expect(
      find.text(tomCalendarDayHeading(DateTime(2026, 12, 27))),
      findsOneWidget,
    );
    expect(
      find.text(tomCalendarDayHeading(DateTime(2026, 12, 29))),
      findsOneWidget,
    );
    expect(
      find.text(tomCalendarDayHeading(DateTime(2026, 12, 28))),
      findsNothing,
    );
    expect(find.text('Event next'), findsOneWidget);
    await _pump(
      tester,
      () => TomCalendarAgenda(
        from: DateTime(2027, 1, 1),
        days: 3,
        occurrencesOn: _on,
        clock: _clock,
      ),
    );
    expect(find.text('Nothing in the next 3 days.'), findsOneWidget);
  });

  testWidgets('CA-4: the grid follows its host\'s date [1227]', (tester) async {
    final key = GlobalKey<TomCalendarViewState>();
    var day = DateTime(2027, 3, 10);
    late StateSetter set;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              set = setState;
              return runInScopePath(
                'tom_calendar_ui',
                () => TomCalendarView(
                  key: key,
                  occurrencesOn: _on,
                  clock: _clock,
                  readOnly: true,
                  focusedDay: day,
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(key.currentState!.focusedDay, DateTime(2027, 3, 10));
    set(() => day = DateTime(2027, 5, 2));
    await tester.pumpAndSettle();
    expect(
      DateUtils.isSameDay(key.currentState!.focusedDay, DateTime(2027, 5, 2)),
      isTrue,
    );
    expect(
      DateUtils.isSameDay(key.currentState!.selectedDay, DateTime(2027, 5, 2)),
      isTrue,
    );
  });

  testWidgets('CA-5: graded none, the empty day\'s text is not shown '
      '[1227]', (tester) async {
    await withAuthGrades(
      {'tom_calendar_ui.calendar.noAppointmentsText': TomAuthState.none},
      () async {
        await _pump(
          tester,
          () => TomCalendarDayView(
            day: DateTime(2026, 12, 28),
            occurrencesOn: _on,
            clock: _clock,
          ),
        );
        expect(find.text('Nothing on this day.'), findsNothing);
      },
    );
  });

  testWidgets('CA-6: the browser switches between the grid, the day and the '
      'agenda; graded none, a mode is not offered [1227]', (tester) async {
    final opened = <String>[];
    await _pump(
      tester,
      () => TomCalendarBrowser(
        occurrencesOn: _on,
        day: DateTime(2026, 12, 27),
        clock: _clock,
        onOpen: (o) => opened.add(o.appointment.id),
      ),
    );
    expect(find.byType(TomCalendarView), findsOneWidget);
    await tester.tap(find.byKey(const Key('tom-calendar-mode-day')));
    await tester.pumpAndSettle();
    expect(find.byType(TomCalendarDayView), findsOneWidget);
    await tester.tap(find.text('Event late'));
    expect(opened, ['late']);
    await tester.tap(find.byKey(const Key('tom-calendar-mode-agenda')));
    await tester.pumpAndSettle();
    expect(find.byType(TomCalendarAgenda), findsOneWidget);
    expect(find.text('Event next'), findsOneWidget);

    await withAuthGrades(
      {'tom_calendar_ui.calendar.agendaModeButton': TomAuthState.none},
      () async {
        await _pump(
          tester,
          () => TomCalendarBrowser(
            key: const ValueKey('graded'),
            occurrencesOn: _on,
            day: DateTime(2026, 12, 27),
            clock: _clock,
          ),
        );
        expect(find.text('Agenda'), findsNothing);
        expect(find.text('Day'), findsOneWidget);
      },
    );
  });
}
