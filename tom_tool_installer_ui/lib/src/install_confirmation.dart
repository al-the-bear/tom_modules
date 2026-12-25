// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The confirmation every install needs (legal question L-3): before a route
/// runs, the user sees who publishes the tool, under which terms, what the
/// route installs where and what it runs, and confirms it.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_tool_installer/tom_tool_installer.dart';

import 'install_texts.dart';
import 'tool_installer_ui_scope.dart';

/// Asks the user to confirm installing [installable] with [route]; true only
/// when they accepted. [onOpenTerms] adds a button that opens the terms'
/// link. The dialog is constructed in the scope current at the call (the
/// install help calls it in its own), so it reads its words where its caller
/// does.
Future<bool> showTomInstallConfirmation(
  BuildContext context, {
  required TomInstallable installable,
  required TomInstallRoute route,
  ValueChanged<String>? onOpenTerms,
}) async {
  final scope = TomScope.current;
  // A dialog the user may not see confirms nothing: nothing runs.
  final dialog = TomTexts(
    tomToolInstallerUiScopeFor(scope),
  ).grade('confirm.installDialog');
  if (!dialog.isVisible) return false;
  return await showDialog<bool>(
        context: context,
        builder: (context) => scope.runInScope(
          () => TomInstallConfirmDialog(
            installable: installable,
            route: route,
            onOpenTerms: onOpenTerms,
          ),
        ),
      ) ??
      false;
}

/// The confirmation dialog: the publisher, the terms (name, link, notice),
/// what the route installs where, its download and hash check, its commands
/// and how it gets its rights; *Cancel* or *Accept and install*.
///
/// Its words are `confirm.*`. The dialog (`confirm.installDialog`) and its
/// buttons are graded by themselves: *Accept and install*
/// (`confirm.acceptButton`) and *Read the terms* (`confirm.readTermsButton`)
/// are tagged `external`, shown inactive under the not-permitted text below
/// `full` and left out at `none`; *Cancel* always closes it. The tool's name,
/// version, publisher, terms, paths and commands are the descriptor's data.
class TomInstallConfirmDialog extends TomStatelessWidget {
  TomInstallConfirmDialog({
    super.key,
    required this.installable,
    required this.route,
    this.onOpenTerms,
  });

  final TomInstallable installable;
  final TomInstallRoute route;

  /// Opens the terms' link; without it the link is shown as text.
  final ValueChanged<String>? onOpenTerms;

  @override
  Widget buildContent(BuildContext context) => tomToolInstallerUiScopeFor(
    TomScope.current,
  ).runInScope(() => _dialog(context, TomTexts(TomScope.current)));

  Widget _dialog(BuildContext context, TomTexts texts) {
    final theme = Theme.of(context);
    final mono = theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace');
    final download = route.download;
    final terms = installable.terms;
    final notPermitted = texts.text('common.notPermittedText.label');
    final readTerms = texts.grade('confirm.readTermsButton');
    final accept = texts.grade('confirm.acceptButton');
    return TomAlertDialog(
      key: const ValueKey('tool-install-confirm-dialog'),
      tomId: 'confirm.installDialog',
      params: {'tool': installable.name, 'route': route.label},
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TomText(
              key: const ValueKey('tool-install-confirm-publisher'),
              tomId: 'confirm.publisherText',
              params: {
                'tool': installable.name,
                'version': route.versionOffered ?? installable.version,
                'publisher': installable.publisher,
              },
            ),
            const SizedBox(height: 8),
            TomText(
              key: const ValueKey('tool-install-confirm-terms'),
              tomId: 'confirm.termsText',
              params: {'terms': terms.name, 'notice': terms.notice},
            ),
            Row(
              children: [
                Expanded(child: SelectableText(terms.url, style: mono)),
                if (onOpenTerms != null && readTerms.isVisible)
                  tomToolInstallerLockedTip(
                    readTerms.isInteractive ? null : notPermitted,
                    TomTextButton(
                      key: const ValueKey('tool-install-confirm-open-terms'),
                      tomId: 'confirm.readTermsButton',
                      onPressed: readTerms.isInteractive
                          ? () => onOpenTerms!(terms.url)
                          : null,
                    ),
                  ),
              ],
            ),
            if (route.installs != null) ...[
              const SizedBox(height: 8),
              TomText(
                key: const ValueKey('tool-install-confirm-installs'),
                tomId: 'confirm.installsText',
                params: {'installs': route.installs},
              ),
            ],
            const SizedBox(height: 8),
            if (download != null)
              TomText(
                tomId: 'confirm.downloadText',
                params: {
                  'file': download.fileName(),
                  'hashUrl': download.hashUrl(),
                },
              )
            else
              TomText(tomId: 'confirm.runsText'),
            const SizedBox(height: 4),
            for (final line in route.commandLines)
              SelectableText(line, style: mono),
            const SizedBox(height: 8),
            tomInstallElevationText(
              route.elevation,
              key: const ValueKey('tool-install-confirm-elevation'),
            ),
          ],
        ),
      ),
      actions: [
        TomTextButton(
          key: const ValueKey('tool-install-cancel'),
          tomId: 'confirm.cancelButton',
          onPressed: () => Navigator.of(context).pop(false),
        ),
        if (accept.isVisible)
          tomToolInstallerLockedTip(
            accept.isInteractive ? null : notPermitted,
            TomFilledButton(
              key: const ValueKey('tool-install-confirm'),
              tomId: 'confirm.acceptButton',
              onPressed: accept.isInteractive
                  ? () => Navigator.of(context).pop(true)
                  : null,
            ),
          ),
      ],
    );
  }
}
