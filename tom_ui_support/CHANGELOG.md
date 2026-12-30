# Changelog

## 0.2.1

- The pubspec description fits pub.dev's 60–180 characters (webwork pubscore1).
- An example, `example/main.dart`: a readable colour, a notice and an editing surface (webwork pubscore1).

## 0.2.0

- Flutter 3.50 and Dart 3.14: the widgets are built on `package:material_ui` instead of the Material library inside the Flutter SDK; the floors are `sdk: ^3.14.0` and `flutter: ">=3.50.0"`.
- `TomLegacyMaterialHost` and `tomLegacyMaterialBuilder` host a widget of a package still built on the SDK's Material library inside a `material_ui` application: they give it the application's theme, the Material localizations and a surface for its ink. Set `tomLegacyMaterialBuilder` as `MaterialApp.builder` when such a widget shows menus or dialogs.

## 0.1.1

- Both coverage tests (webwork 05d_woneb8): the package has no text of its own (its notices show what the caller passes) and no interactive element, so it has neither resource file.

## 0.1.0

First version, from the Webwork application's `tom_reusable_ui` package, which is split into nine Tom UI modules in `tom_modules` (`tom_ui_support`, `tom_ui_testing`, `tom_host_ui`, `tom_credentials_ui`, `tom_sync_ui`, `tom_calendar_ui`, `tom_file_editors`, `tom_todo_ui`, `tom_ai_trail_ui`). Type and function names are unchanged.
