# Changelog

## 0.2.1

- The pubspec description fits pub.dev's 60–180 characters (webwork pubscore1).
- An example, `example/main.dart`: the three-way merge view over an application's own conflict rows (webwork pubscore1).

## 0.2.0

- Flutter 3.50 and Dart 3.14: the widgets are built on `package:material_ui` instead of the Material library inside the Flutter SDK; the floors are `sdk: ^3.14.0` and `flutter: ">=3.50.0"`.
- Texts and authorization (webwork 05d_woneb8): the sync presentation's lines and the merge view read their texts from `lib/resources/tom_sync_ui_en.json` — `TomSyncPresentation.of` (and `TomSyncSummary.count`) through an optional `TomTexts`, by default under the scope of the call; counts in plural forms, times passed as times and formatted by the text in the reader's zone. The merge view's buttons are declared in `tom_sync_ui_auth.json` (taking a side and confirming tagged `edit`, deleting `destructive`).
- `TomMergeView` is no longer `const` and its `title` is nullable; `TomSyncSummary.noun`, `nounPlural` and `applicationName` are nullable, the package's words when null. `tomMergeResultLabel` names the result pane's identifier.

## 0.1.0

First version, from the Webwork application's `tom_reusable_ui` package, which is split into nine Tom UI modules in `tom_modules` (`tom_ui_support`, `tom_ui_testing`, `tom_host_ui`, `tom_credentials_ui`, `tom_sync_ui`, `tom_calendar_ui`, `tom_file_editors`, `tom_todo_ui`, `tom_ai_trail_ui`). Type and function names are unchanged.
