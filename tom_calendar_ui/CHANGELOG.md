# Changelog

## 0.5.0

- The pubspec description fits pub.dev's 60–180 characters (webwork pubscore1).
- An example, `example/main.dart`: the calendar browser over a weekly series (webwork pubscore1).
- **The day view, the agenda and the browser** (webwork 07_woneb9, D9 §5):
  `TomCalendarDayView` (a day's occurrences, all-day first, then by start),
  `TomCalendarAgenda` (the days from a date on that have occurrences, under
  their headings), and `TomCalendarBrowser`, a read-only calendar switching
  between the month and week grid, the day and the agenda. Opening an
  occurrence is the host's. `tomSortedOccurrences`, `tomCalendarDayHeading`.
- `TomCalendarView.focusedDay`: a host's date picker moves the grid and its
  selected day.

## 0.4.0

- `TomAlertsField` edits an appointment's alerts (webwork 06_woneb16): a
  switch for alerts of its own (off: the application's default), up to five
  rows of a number and a unit (minutes, hours, days), added and removed. The
  appointment editor shows it for a timed appointment and keeps the alerts
  of an all-day one. Its words are the entries `alerts.*`, its elements the
  `alerts.*` of the authorization file.
- Takes `tom_calendar_model` 0.4.0.

## 0.3.0

- Flutter 3.50 and Dart 3.14: the widgets are built on `package:material_ui` instead of the Material library inside the Flutter SDK; the floors are `sdk: ^3.14.0` and `flutter: ">=3.50.0"`.
- The calendar grid (`table_calendar`, still on the SDK's Material library) is hosted in `TomLegacyMaterialHost`.
- The date, time and repeat fields and the appointment editor read their words from `tom_calendar_ui_en.json` and are graded by `tom_calendar_ui_auth.json` (the entries `fields.*`, `appointment.*` and `recurrence.*`), like the calendar view. They are constructed under the package's scope.
- `TomDateField` and `TomTimeField` take the element `tomId` (a `…Field` of the package) instead of a `label`.
- The weekday names of the repeat control come from the date formatter for the reader's language; the unit after the interval ("2 weeks") is counted; the count of occurrences has its own labelled field.
- `TomAppointmentEditor` and `showTomAppointmentEditor`: `heading` and `submitLabel` are optional, null showing the editor's own words ("Appointment", "Save"). `showTomAppointmentEditor` reads them under the scope it is called from.
- The coverage tests cover the whole package.

## 0.2.1

- Takes `tom_calendar_model` 0.2.0. Its new rule forms (the last day, a day
  29–31 falling back to a shorter month, the first or last working day, and
  the yearly forms with a month) are shown read-only by the repeat control,
  which does not offer them, so it never rewrites one.

## 0.2.0

- The calendar view `TomCalendarView`: month, two-week and week grids with the selected day's list, over a host's occurrences (`TomCalendarOccurrence`), each edit one labelled transform (`TomCalendarEdit`), the occurrence actions, the custom-recurrence badge, `TomCalendarController`, `tomCalendarEventKey` and the grid styles. Moved from Webwork's `tom_webwork_calendars`. Month and weekday names follow the reader's language and country in `TomResourceContext` (`tomCalendarLocale`).
- Texts and authorization for the view through Tom Core's text resources (`tom_calendar_ui_en.json`, `tom_calendar_ui_auth.json`).

## 0.1.0

First version, from the Webwork application's `tom_reusable_ui` package, which is split into nine Tom UI modules in `tom_modules` (`tom_ui_support`, `tom_ui_testing`, `tom_host_ui`, `tom_credentials_ui`, `tom_sync_ui`, `tom_calendar_ui`, `tom_file_editors`, `tom_todo_ui`, `tom_ai_trail_ui`). Type and function names are unchanged.
