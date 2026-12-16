# Changelog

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
