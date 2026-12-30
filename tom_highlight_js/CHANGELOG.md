# Changelog

## 0.2.1

- The pubspec description fits pub.dev's 60–180 characters (webwork pubscore1).
- An example, `example/main.dart`: the highlight.js languages registered and a Dart snippet highlighted (webwork pubscore1).

## 0.2.0

- Flutter 3.50 and Dart 3.14: the floors are `sdk: ^3.14.0` and `flutter: ">=3.50.0"`.

## 0.1.0

- `HighlightJsHighlighter`: one highlight.js language (through the
  `highlight` package) as a `tom_text_highlight` `TokenHighlighter`, with
  the highlight.js class names the themes already style.
- `registerHighlightJsLanguages()` registers it as a fallback of
  `highlighterForLanguage` for every name and alias highlight.js knows;
  `tom_text_highlight`'s own highlighters stay first.
- Published on pub.dev (with `tom_text_highlight` 0.2.0).
