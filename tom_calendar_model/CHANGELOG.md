# Changelog

## Unreleased

### Changed

- **Breaking:** `ICalendarWarning.message` is an `Object`: this codec's own
  sentence (a `String`) or a text reference of the host application's, which
  the host resolves when it shows the report.

## 0.2.0

### Added

- **The rule forms of a repeated item.** `CalendarRecurrenceRule` reads,
  writes and expands the last day of the month (`BYMONTHDAY=-1`), a day 29–31
  that falls back to a shorter month's last (`BYMONTHDAY=28,…,d;BYSETPOS=-1`),
  the first or last working day (`BYDAY=MO,TU,WE,TH,FR;BYSETPOS=1` or `-1`),
  and on `YEARLY` with one `BYMONTH` each of these and an ordinal weekday —
  new fields `byMonth` and `bySetPos`. `calendarDescribeRecurrence` says them;
  `CalendarRecurrenceEditing.isInterpretable` keeps them read-only in the
  editing controls, which do not offer them.
- **Tasks that repeat and ring.** `CalendarTask` gains `start`, `dueTime` (a
  floating wall clock), `recurrence`, `repeatCount`, `repeat`, `remind`,
  `flagged` and `alarms` (`CalendarTaskAlarm`). The codec writes `DTSTART`
  (the due moment for a repeating task, the start then as `<prefix>-START`),
  a timed `DUE`, the `RRULE` with `COUNT` reduced by `repeatCount`, the
  `<prefix>-REPEAT`, `-REPEAT-COUNT`, `-REMIND` and `-FLAG` properties and one
  `VALARM` per alarm (`TRIGGER;RELATED=END`, a relative trigger or an
  instant; RFC 9074 `ACKNOWLEDGED`, a snooze as a second alarm with
  `RELATED-TO;RELTYPE=SNOOZE`, the instant's text as `<prefix>-AT`), and
  reads them back — a task's `VALARM` is no longer dropped. A timed `DUE` in
  UTC or a `TZID` is kept as its wall clock and reported.

## 0.1.0

The package was `tom_core_calendar` in the `tom_core` repository; it is now
`tom_calendar_model` in `tom_modules`, with the barrel
`package:tom_calendar_model/tom_calendar_model.dart`. Type names are unchanged.

### Added

- **Appointments.** `CalendarAppointment`: timed in UTC or all-day by date,
  the creation offset, a verbatim RRULE with its parsed form, exceptions, a
  deterministic map form and on-demand occurrences.
- **Recurrence.** `CalendarRecurrenceRule` — the interpreted subset, its
  parser, its writer (the exact inverse) and its expansion.
- **Editing.** `CalendarOccurrenceEdit`, `CalendarAppointmentEditing` and
  `CalendarRecurrenceEditing`, as pure list transforms.
- **Frames.** `CalendarTimeFrame` and `CalendarClock`.
- **Times in words.** `calendarDescribeTimes` and `calendarDescribeRecurrence`.
- **Tasks.** `CalendarTask` and `CalendarTaskStatus`.
- **iCalendar.** `ICalendarCodec` for events and tasks, with the producer's
  `PRODID` and extension prefix, override detachment and the warnings report.
