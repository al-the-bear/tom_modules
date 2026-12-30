# Changelog

## 0.3.2

- The pubspec description fits pub.dev's 60–180 characters (webwork pubscore1).
- An example, `example/main.dart`: the trail panel over tom_llm's trails (webwork pubscore1).
- In a short view (a host's low bottom panel) a docked run's actions scroll with the run instead of being pinned below it, so nothing overflows (webwork 06_woneb9).

## 0.3.1

- Flutter 3.50 and Dart 3.14: the widgets are built on `package:material_ui` instead of the Material library inside the Flutter SDK; the floors are `sdk: ^3.14.0` and `flutter: ">=3.50.0"`.
- A run error's line is worded from its cause (webwork agentsdkreasons3):
  `tomAiTrailNoticeLine` (and *Copy*) words `LlmRunError.cause` through
  `tom_tool_installer_ui`'s `agentSdkRunCauseText`; a run error without a
  cause, or with one of a vocabulary nobody words, shows its message as it
  came (the far end's own text). Depends on `tom_tool_installer_ui`, whose
  texts an application mounts beside this package's.

## 0.3.0

- The trail's words that `tom_llm` 0.2.0 no longer says (webwork 05d_woneb17): `tomAiTrailCopyText` (what *Copy* and *Copy all* put on the clipboard, per entry, from `entry.copyRunText`, `copyThinkingText`, `copyToolText` and the summary's and notices' texts), `tomAiTrailNoticeLine` (the notice line the view shows) and `tomAiTrailSessionErrorText` (a busy session, the session registry's refusals — `session.nameMissingMessage`, `questFolderTakenMessage`, `unknownSessionMessage` — or a caller's own sentence). A tool result whose call was trimmed away is named `entry.unknownToolText`.

## 0.2.1

- The trail's Markdown (`tom_file_editors`' `TomMarkdownBody`) is made in `tom_file_editors`' scope at the root (`TomFileEditorTexts.atRoot`), where the hosts mount its words.

## 0.2.0

- Texts and authorization through Tom Core's text resources (`tom_ai_trail_ui_en.json`, `tom_ai_trail_ui_auth.json`): the view, its tabs, header, entries, panel, chip, sheet, session menu and dialogs, and the session picker read their words by id under the scope they are constructed in, and their controls are graded by the elements the authorization file declares. The view, the panel and the chip are constructed under the package's scope; `TomAiTrailView`, `TomAiTrailPanel`, `TomAiTrailChip` and `TomAiSessionPicker` are no longer `const`.
- The run header's time is the reader's (`TomResourceContext`'s time zone); the context line, the tool card's counts and the run summary are one entry each, their numbers formatted for the reader and counted with the language's plural forms. The summary's cost is shown in USD with four decimals.
- Notices of a session opening or closing, a retry and a stall are worded from the event (`tom_llm` 0.1.3's `LlmTrailNoticeEntry.event`); a notice or an error the far end sent is shown as it came.
- `tomTrailKindLabel` answers a widget (the entry `filter.*`) instead of a string.
- `tomAiTrailUiScope`: the package's root scope, where the controller's refusals and `tomAiSessionLine` read their words.
- Takes `tom_flutter_ui` and `tom_core_kernel_base`.

## 0.1.0

First version, from the Webwork application's `tom_reusable_ui` package, which is split into nine Tom UI modules in `tom_modules` (`tom_ui_support`, `tom_ui_testing`, `tom_host_ui`, `tom_credentials_ui`, `tom_sync_ui`, `tom_calendar_ui`, `tom_file_editors`, `tom_todo_ui`, `tom_ai_trail_ui`). Type and function names are unchanged.
