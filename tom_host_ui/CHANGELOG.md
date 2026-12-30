# Changelog

## 0.1.3

- The pubspec description fits pub.dev's 60–180 characters (webwork pubscore1).
- An example, `example/main.dart`: copy with formatting, a self-clearing password copy and printing HTML (webwork pubscore1).

## 0.1.2

- Flutter 3.50 and Dart 3.14: the floors are `sdk: ^3.14.0` and `flutter: ">=3.50.0"`.
- Where a print job went is a text (`lib/resources/tom_host_ui_en.json`), read under the scope the print call starts in (webwork 05d_woneb8). The package draws no interactive element, so it has no authorization file; both coverage tests state it.

## 0.1.1

- `TomDesktopClipboardPort` places a protected value concealed on Windows
  too when the host's runner answers `placeConcealed` / `clearIfUnchanged`
  (the text with the formats that keep it out of the clipboard history and
  the cloud clipboard, cleared by the clipboard sequence number); a runner
  that does not answer keeps the plain-text fallback.

## 0.1.0

First version, from the Webwork application's `tom_reusable_ui` package, which is split into nine Tom UI modules in `tom_modules` (`tom_ui_support`, `tom_ui_testing`, `tom_host_ui`, `tom_credentials_ui`, `tom_sync_ui`, `tom_calendar_ui`, `tom_file_editors`, `tom_todo_ui`, `tom_ai_trail_ui`). Type and function names are unchanged.
