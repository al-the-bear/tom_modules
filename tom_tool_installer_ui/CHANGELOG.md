# Changelog

## 0.3.2

- The pubspec description fits pub.dev's 60–180 characters (webwork pubscore1).
- An example, `example/main.dart`: the LibreOffice install help over detection and the routes available here (webwork pubscore1).

## 0.3.1

- First version on pub.dev, for `tom_ai_trail_ui`, which words a run error's cause through it.
- Flutter 3.50 and Dart 3.14: the widgets are built on `package:material_ui` instead of the Material library inside the Flutter SDK; the floors are `sdk: ^3.14.0` and `flutter: ">=3.50.0"`.
- A run error's cause in the user's words (webwork agentsdkreasons3):
  `agentSdkRunCauseText` words an `LlmCause` made by `agentSdkRunCause` — an
  `AgentSdkMessage` through `agentSdkMessageText`, the gate's account through
  `agentSdkUnavailabilityText` — and answers null for any other. Entries for
  `tom_tool_installer` 0.4.1's run and session codes (`credentialRejected`,
  `runFailed`, `messageUnreadable`, `transportFailed`, `runStalled`,
  `sessionStartFailed`, `sessionStopped`, `sessionFailed`, `sessionClosed`).

## 0.3.0

- The Agent SDK side's values in the user's words (webwork
  agentsdkreasons1), `lib/src/agent_sdk_texts.dart`:
  `agentSdkMessageText` words an `AgentSdkMessage` of `tom_tool_installer`
  0.3.0 (one entry per `AgentSdkMessageCode`, `agentSdk.<code>Message`: the
  Node probe, the CLI choice, staging, the release gate, the post-install
  check, the install's failures and progress, the install state);
  `agentSdkNodeFindingsText` words a Node search's `LlmNodeFinding` values
  (`agentSdk.nodeFindings.*`); `agentSdkUnavailabilityText` words
  `LlmProvider.unavailability` (`agentSdk.unavailable.*`): each transport's
  message, else its own sentence, else "not reachable". New dependency:
  `tom_llm`.
- Words for the transports' own reasons (`tom_tool_installer`'s new codes:
  the standalone server's start, the hosted VS Code CLI server,
  `noServerReachable`), so the gate's whole account and its notice reach the
  user in the reader's words (webwork agentsdkreasons2).

## 0.2.0

- The words are `lib/resources/tom_tool_installer_ui_en.json` and the
  protectable elements `lib/resources/tom_tool_installer_ui_auth.json`; the
  widgets are Tom widgets (`TomStatefulWidget` / `TomStatelessWidget`, no
  longer `const`) built from `tom_flutter_ui` components with ids relative to
  the package. They read under the scope they are constructed in when its id
  is `tom_tool_installer_ui`, else under the package's scope at the root
  (`tomToolInstallerUiScope`, `tomToolInstallerUiScopeFor`).
- The help grades its own buttons: `installHelp.installButton`,
  `installHelp.downloadPageButton` (both `external`) and
  `installHelp.checkAgainButton` are left out at `none` and shown inactive
  under `common.notPermittedText` below `full`; the confirmation grades
  `confirm.installDialog` (hidden: nothing is confirmed, nothing runs),
  `confirm.readTermsButton` and `confirm.acceptButton`, the run view
  `run.stopButton`. A host passes every callback.
- The reason line is worded from `LibreOfficeInstallation.reasonCode` and
  `reasonParams` (`tom_tool_installer` 0.2.0), one entry per code
  (`reasons.<code>Message`); `libreOfficeReasonText` words it for other
  widgets. The elevation and the untested-version notice are worded here too
  (`common.elevation.*`, `installHelp.ready.untestedText`).
- Tests: the text and authorization coverage checks, and the words and grades
  under the package's scope, a nested scope and another package's.

## 0.1.0

- First version: `TomLibreOfficeInstallHelp` (from `tom_office_editor`), the
  confirmation that names the publisher, the terms and what goes where
  (`TomInstallConfirmDialog`, `showTomInstallConfirmation`), the route card
  and the run view; the widget keys are `tool-install-*`.
