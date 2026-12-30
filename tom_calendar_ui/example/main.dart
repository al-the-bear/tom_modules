// tom_calendar_ui's read-only calendar browser over a host's appointments:
// the month and week grid, the day and the agenda, with a weekly standup
// expanded on demand by tom_calendar_model.
import 'package:material_ui/material_ui.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_calendar_ui/tom_calendar_ui.dart';

final standup = CalendarAppointment(
  id: 'standup',
  title: 'Standup',
  start: DateTime.utc(2026, 7, 6, 7),
  end: DateTime.utc(2026, 7, 6, 7, 15),
  recurrence: 'FREQ=WEEKLY;BYDAY=MO,WE',
);

/// The occurrences the browser shows on [day]: each one a single appointment
/// of its own, with that day's start and end.
List<TomCalendarOccurrence> occurrencesOn(DateTime day) => [
  for (final occurrence in standup.occurrencesOn(day))
    TomCalendarOccurrence(appointment: occurrence, series: standup),
];

void main() => runApp(
  MaterialApp(
    home: Scaffold(
      body: TomCalendarBrowser(
        occurrencesOn: occurrencesOn,
        day: DateTime(2026, 7, 6),
        onOpen: (occurrence) {
          // Open the appointment in the host's editor.
        },
      ),
    ),
  ),
);
