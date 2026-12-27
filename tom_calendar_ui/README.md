# tom_calendar_ui

Calendar editing widgets over tom_calendar_model: date and time fields that
read and write UTC storage in the time frame the host gives, the repeat
control for the recurrence subset, the appointment editor, and the calendar
view (month, two weeks, week and the selected day's list) over the occurrences
a host supplies.

License: BSD-3-Clause (see [LICENSE](LICENSE)).

## Components

| Component | Folder | What it does |
| --- | --- | --- |
| Calendar fields | `lib/src/calendar/` | Date and time entry over `tom_calendar_model`'s UTC storage, shown and read in the `CalendarTimeFrame` the host gives — the device's for a screen, UTC for an all-day date, whose day must not move (`TomDateField`, `TomTimeField`); the repeat control, which builds a rule of the interpreted recurrence subset, writes it back with `CalendarRecurrenceRule.format`, and shows a rule outside the subset read-only and kept exactly as written (`TomRecurrenceField`).; the alerts of an appointment, its own up to five leads or the application's default (`TomAlertsField`). |
| Calendar view | `lib/src/calendar/` | A `table_calendar` grid in month, two-week or week format with the selected day's list below it, over a host's `occurrencesOn(day)` returning `TomCalendarOccurrence`s (`TomCalendarView`). An editable occurrence opens the appointment editor; a series offers edit or delete for one occurrence or all; a shared one or one the host does not edit here goes to `onOpen`. Every edit reaches the host as one labelled transform of the appointment list (`TomCalendarEdit`), so the host stores it and keeps the history. A rule outside the recurrence subset is marked with a badge. `TomCalendarController` lets a host start Add from outside the view; `tomCalendarEventKey` keys an occurrence's row; `tomCalendarStyle`, `tomCalendarDaysOfWeekStyle` and `tomCalendarHeaderStyle` draw the grid in the theme. Month and weekday names are in the reader's language and country from Tom Core's `TomResourceContext`, the language the texts are rendered in (`tomCalendarLocale`). |

## Texts and authorization

The calendar view takes its texts from `lib/resources/tom_calendar_ui_en.json` and declares its elements in `lib/resources/tom_calendar_ui_auth.json` (workspace guidelines `i18n.md` and `ui_authorization.md`). An application mounts the package (scope `tom_calendar_ui`) and constructs the view in that scope. The view's grade is `calendar.calendarView`: read shows the calendar and edits nothing, none does not build it. The fields and the appointment editor are not migrated yet; the coverage tests check the migrated files.

## Entry points

| Import | Holds | Platforms |
| --- | --- | --- |
| `package:tom_calendar_ui/tom_calendar_ui.dart` | the date, time and repeat fields, the appointment editor (`showTomAppointmentEditor`) and the calendar view (`TomCalendarView`) | all |

## Dependencies

Flutter, `tom_calendar_model`, `table_calendar`, `intl` (the grid's month and weekday names), `tom_flutter_ui` and `tom_core_kernel_base` (texts and grades), `uuid`.

## Tests

`flutter test` from this folder.

## Day view, agenda and browser

`TomCalendarDayView` lists one day's occurrences, `TomCalendarAgenda` the
days from a date on that have some, and `TomCalendarBrowser` switches a
read-only calendar between the grid (`TomCalendarView`), the day and the
agenda, all over the host's `occurrencesOn`; a host's date picker moves them
(`TomCalendarView.focusedDay`, `TomCalendarBrowser.day`). Opening an
occurrence is the host's (`onOpen`).
