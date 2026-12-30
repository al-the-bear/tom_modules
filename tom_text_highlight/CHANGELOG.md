# Changelog

## 0.3.1

- The pubspec description fits pub.dev's 60–180 characters (webwork pubscore1).
- An example, `example/main.dart`: a YAML snippet highlighted and styled by a theme (webwork pubscore1).

## 0.3.0

- Flutter 3.50 and Dart 3.14: the floors are `sdk: ^3.14.0` and `flutter: ">=3.50.0"`.

## 0.2.0

- `registerHighlighterFallback` / `unregisterHighlighterFallback` and the
  `HighlighterFallback` type: `highlighterForLanguage` asks the registered
  fallbacks for a language this package does not highlight (our own come
  first). Nothing is registered by default; `tom_highlight_js` registers
  the highlight.js languages for an application that wants them all.
- Published on pub.dev.

## 0.1.0

- `SyntaxHighlighter` and `HighlightSpan`, moved here from Tom Forge's
  `tom_editors_shared` (which re-exports them for one release), so that the
  Forge editors and `tom_file_editors` highlight through one interface.
- `HighlightTheme` (token class to style, with dotted fallback),
  `TokenHighlighter` (a tokenizer styled by a theme) and
  `highlightedInlineSpans` (spans to `InlineSpan`s for a text field or
  `Text.rich`).
- Highlighters for YAML (`YamlHighlighter`, the merge of the YAML editor's
  and `tom_file_editors`' two), Markdown, JSON, shell and `.env`, and
  `highlighterForLanguage` for a fenced code block's language name.
- Published on pub.dev; `tom_file_editors` takes it as a version from its
  staged copy.
