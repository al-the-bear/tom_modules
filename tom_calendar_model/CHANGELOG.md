# Changelog

## 0.4.0

- The pubspec description fits pub.dev's 60–180 characters (webwork pubscore1).
- The example is `example/tom_calendar_model_example.dart` (was `readme_example.dart`), a name pub.dev finds (webwork pubscore1).

### Added

- **An appointment's alerts** (webwork 06_woneb16). `CalendarAppointment.alerts`
  holds up to five `CalendarAlertLead`s, each some minutes, hours or days
  before the start (`CalendarAlertUnit`; written `10m`, `2h`, `1d`), kept
  soonest first and each moment once. Null leaves the alerts to the reader's
  default, an empty list rings none; the map form writes `alerts` only when
  set. `copy`, `occurrenceAt` and every series edit carry them.
- The iCalendar codec writes each alert as an event `VALARM`
  (`TRIGGER:-PT10M`, `ACTION:DISPLAY`) and an event without alerts as
  `<prefix>-ALERTS:NONE`, and reads them back. A foreign event's `VALARM` is
  read as an alert where its trigger is a lead before the start; one that is
  not (an instant, after the start, relative to the end, a placeholder
  `ACTION:NONE`) and the alarms past
  the fifth are reported and dropped. An event's `VALARM` is no longer
  dropped whole.

## 0.3.0

### Changed

- **Breaking:** `ICalendarWarning.message` is an `Object`: this codec's own
  sentence (a `String`) or a text reference of the host application's, which
  the host resolves when it shows the report.
- The package's sentences are its texts (webwork 05d_woneb17):
  `lib/resources/tom_calendar_model_en.json`, read with Tom Core's `TomTexts`
  under the package's top-level scope (`calendarModelScope`,
  `CalendarModelWords`), where an application mounts the file. The time line
  (`calendarDescribeTimes`), the repeat rule (`calendarDescribeRecurrence`,
  one entry with `%{if}`, plural forms, and weekday and month names from the
  date formatter) and every iCalendar import warning are entries; each takes
  an optional `TomTexts` (`decode(..., texts:)` too). Without texts installed
  a sentence shows its id with its values. The rule's ordinal weekdays read
  `third-to-last` where they read `3rd-to-last`; the import warnings that
  were built from pieces are whole sentences. Depends on
  `tom_core_kernel_base` (which links in a browser).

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
