# Changelog

## 0.3.1

- The pubspec description fits pub.dev's 60–180 characters (webwork pubscore1).
- An example, `example/main.dart`: a text editor bound to a session inside the file-state frame (webwork pubscore1).

## 0.3.0

- Flutter 3.50 and Dart 3.14: the widgets are built on `package:material_ui` instead of the Material library inside the Flutter SDK; the floors are `sdk: ^3.14.0` and `flutter: ">=3.50.0"`.

## 0.2.0

- The frame reads its words from `lib/resources/tom_file_session_ui_en.json` at the root under the package's name, whatever scope the editor that shows it was constructed in; the history label of a save is the package's word too. The session's own refusal and read-only notice are shown as they come.
- The changed-on-disk banner's Keep mine and Take theirs are elements with their own grades (`frame.keepMineButton`, `frame.takeTheirsButton`): left out for `none`, inactive under the not-permitted text below `full`.
- New dependency on `tom_core_kernel_base` (Tom Core's text resources).

## 0.1.1

- A save of a CRLF file no longer doubles the CR when the editor's text already
  holds CRLF (an editor whose `textOf` hands back the session's own text, as
  Tom Forge's `.env` editor does): the text is normalised to LF before CRLF is
  written (test FSF-4-B).
- Published on pub.dev.

## 0.1.0

- `ForgeSessionFile` and `ForgeSessionFileFrame`, moved here from
  `tom_file_editors` (which re-exports them) so that packages that must not
  take `tom_file_editors`' dependencies (Tom Forge's kit and its Markdown and
  YAML adapters) use the same implementation instead of a copy.
- Published on pub.dev; `tom_file_editors` takes it as a version from its
  staged copy.
