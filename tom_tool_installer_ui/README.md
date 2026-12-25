# Tom Tool Installer UI

The Flutter side of `tom_tool_installer`: the install help a user gets when a
tool is missing, too old or unusable, the confirmation every install needs, and
the run's progress and result.

| Widget | What |
| --- | --- |
| `TomLibreOfficeInstallHelp` | LibreOffice's help (`TomLibreOfficeProblem`: not found, too old, the path set unusable, damaged, not yet confirmed by macOS, or ready, with the *untested version* notice for a newer one): what is missing and why, the platform's warnings and routes, the download page, *Check again*. The host runs a confirmed route (`onInstall`, e.g. `TomRouteInstaller.run`) and opens links (`onOpenDownloadPage`, `onOpenTerms`). |
| `TomInstallConfirmDialog`, `showTomInstallConfirmation` | Before any route runs: who publishes the tool, under which terms (with their link and notice), what the route installs where, its download and hash check, its commands and how it gets its rights; *Cancel* or *Accept and install*. |
| `TomInstallRouteCard` | One route: its label and version, what it installs where, its download and commands, its elevation and steps, a missing package manager, its button. |
| `TomInstallRunView` | A run: running with *Stop*, or its end, and the output as it came. |

`kToolInstallerDebug` switches the trail (prefix `[TI`); errors are reported
through `FlutterError.reportError` either way.

```dart
TomLibreOfficeInstallHelp(
  installation: installation,
  routeAvailability: installer.routeAvailability,
  onInstall: (route) => installer.run(route, onExit: detectAgain),
  onOpenDownloadPage: openInBrowser,
  onOpenTerms: openInBrowser,
  onCheckAgain: detectAgain,
);
```

## Words and grades

The widgets' words are `lib/resources/tom_tool_installer_ui_en.json` and their
protectable elements `lib/resources/tom_tool_installer_ui_auth.json` (the
workspace guidelines `i18n.md` and `ui_authorization.md`). A widget reads them
under the scope it is constructed in when that scope's id is
`tom_tool_installer_ui` (an application mounts the package there, at the root
or below its own scope), else under `tom_tool_installer_ui` at the root: a help
embedded in another package's widget reads the package's own words.

The help grades its buttons itself, so a host passes every callback:
`installHelp.installButton` and `installHelp.downloadPageButton` (tagged
`external`) and `installHelp.checkAgainButton` are left out at `none` and shown
inactive under `common.notPermittedText` below `full`; the confirmation's
`confirm.installDialog`, `confirm.readTermsButton` and `confirm.acceptButton`
(`external`) and the run view's `run.stopButton` likewise. The reason line is
worded from the detector's `LibreOfficeInstallation.reasonCode` and
`reasonParams` (`reasons.<code>Message`; `libreOfficeReasonText` for other
widgets), the developer's `reason` only when there is no code.

The Agent SDK server's installer says what it says as values
(`AgentSdkMessage`, `tom_tool_installer`), and this package words them for
whoever shows them: `agentSdkMessageText` (one entry per code,
`agentSdk.<code>Message`), `agentSdkNodeFindingsText` (where a Node search
looked and what it found, `agentSdk.nodeFindings.*`) and
`agentSdkUnavailabilityText` (why the AI provider's gate is shut, from
`LlmProvider.unavailability`, `agentSdk.unavailable.*`), and
`agentSdkRunCauseText` (why a run failed, from `LlmRunError.cause`: either of
the two, or null for a cause of another vocabulary). They read under the
scope given (default the current one) by the same rule as the widgets.

## Tests

```sh
testkit :test
```

## License

BSD-3-Clause; see [LICENSE](LICENSE).
