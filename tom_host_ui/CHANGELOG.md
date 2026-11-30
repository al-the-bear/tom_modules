# Changelog

## 0.1.1

- `TomDesktopClipboardPort` places a protected value concealed on Windows
  too when the host's runner answers `placeConcealed` / `clearIfUnchanged`
  (the text with the formats that keep it out of the clipboard history and
  the cloud clipboard, cleared by the clipboard sequence number); a runner
  that does not answer keeps the plain-text fallback.

## 0.1.0

First version, from the Webwork application's `tom_reusable_ui` package, which is split into nine Tom UI modules in `tom_modules` (`tom_ui_support`, `tom_ui_testing`, `tom_host_ui`, `tom_credentials_ui`, `tom_sync_ui`, `tom_calendar_ui`, `tom_file_editors`, `tom_todo_ui`, `tom_ai_trail_ui`). Type and function names are unchanged.
