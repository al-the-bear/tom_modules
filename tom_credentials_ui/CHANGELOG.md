# Changelog

## 0.2.1

- `flutter_secure_storage` ^11.0.0 (was ^10.0.0). Secrets written by 10.x read as before: 11.0 removes only Android options this package never used (webwork pubscore1).
- The pubspec description fits pub.dev's 60–180 characters (webwork pubscore1).
- An example, `example/main.dart`: asking for a document's key and for a GitHub token (webwork pubscore1).

## 0.2.0

- Flutter 3.50 and Dart 3.14: the widgets are built on `package:material_ui` instead of the Material library inside the Flutter SDK; the floors are `sdk: ^3.14.0` and `flutter: ">=3.50.0"`.
- Texts and authorization (webwork 05d_woneb8): the key prompt, the key fields and key step, the token dialog and the sign-in item read their texts from `lib/resources/tom_credentials_ui_en.json` as `tom_flutter_ui` components under the scope they are constructed in, and declare their elements in `tom_credentials_ui_auth.json` (the key, token and sign-in elements tagged `secret`, sign out `destructive`). The key step's choices are tiles graded by their ids (`step.defaultKeyTile`, `step.ownKeyTile`).
- `TomKeyFields`, `TomKeyStep` and `TomSignInIndicator` are no longer `const` (they capture their scope); `TomKeyStep.defaultKeyLabel` and `noDefaultKeyLabel` are nullable, the package's words when null. The sign-in item opens the token dialog in its own scope.

## 0.1.0

First version, from the Webwork application's `tom_reusable_ui` package, which is split into nine Tom UI modules in `tom_modules` (`tom_ui_support`, `tom_ui_testing`, `tom_host_ui`, `tom_credentials_ui`, `tom_sync_ui`, `tom_calendar_ui`, `tom_file_editors`, `tom_todo_ui`, `tom_ai_trail_ui`). Type and function names are unchanged.
