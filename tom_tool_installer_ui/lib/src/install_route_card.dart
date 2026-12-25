// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_tool_installer/tom_tool_installer.dart';

import 'install_texts.dart';
import 'tool_installer_ui_scope.dart';

/// One install route as the install help offers it: its label and the
/// version it delivers, what it installs where, its download and commands,
/// how it gets its rights, its steps, a missing package manager, and its
/// button (*Install with …*, or *Open the download page* for a by-hand
/// route).
///
/// Its words are the install help's (`installHelp.route.*`); it grades its
/// buttons itself: `installHelp.installButton` and
/// `installHelp.downloadPageButton` (tagged `external`) are left out at
/// `none` and shown inactive under the not-permitted text below `full`. The
/// route's label, version, paths, commands and steps are the descriptor's
/// data, shown as they are.
class TomInstallRouteCard extends TomStatelessWidget {
  TomInstallRouteCard({
    super.key,
    required this.route,
    required this.installable,
    required this.available,
    required this.onInstall,
    required this.onOpenDownloadPage,
  });

  final TomInstallRoute route;
  final TomInstallable installable;

  /// Whether its package manager is on this machine.
  final bool available;

  /// Starts the confirmation; null while it cannot run.
  final VoidCallback? onInstall;

  /// Opens the download page of a by-hand route.
  final VoidCallback? onOpenDownloadPage;

  @override
  Widget buildContent(BuildContext context) =>
      tomToolInstallerUiScopeFor(TomScope.current).runInScope(() {
        final texts = TomTexts(TomScope.current);
        return _card(context, texts);
      });

  Widget _card(BuildContext context, TomTexts texts) {
    final theme = Theme.of(context);
    final mono = theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace');
    final manager = route.packageManager;
    final download = route.download;
    final notPermitted = texts.text('common.notPermittedText.label');
    final Widget? button;
    if (route.runnable) {
      final grade = texts.grade('installHelp.installButton');
      button = !grade.isVisible
          ? null
          : tomToolInstallerLockedTip(
              grade.isInteractive ? null : notPermitted,
              TomFilledButton(
                key: ValueKey('tool-install-run-${route.id}'),
                tomId: 'installHelp.installButton',
                params: {'route': route.label},
                tonal: true,
                onPressed: available && grade.isInteractive ? onInstall : null,
              ),
            );
    } else {
      final grade = texts.grade('installHelp.downloadPageButton');
      button = !grade.isVisible
          ? null
          : tomToolInstallerLockedTip(
              grade.isInteractive ? null : notPermitted,
              TomOutlinedButton(
                key: const ValueKey('tool-install-download'),
                tomId: 'installHelp.downloadPageButton',
                onPressed: grade.isInteractive ? onOpenDownloadPage : null,
              ),
            );
    }
    return Card(
      key: ValueKey('tool-install-route-${route.id}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(route.label, style: theme.textTheme.titleSmall),
                ),
                if (route.versionOffered != null)
                  Text(
                    '${installable.name} ${route.versionOffered}',
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
            if (route.installs != null) ...[
              const SizedBox(height: 4),
              TomText(
                tomId: 'installHelp.route.installsText',
                params: {'installs': route.installs},
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (download != null) ...[
              const SizedBox(height: 4),
              SelectableText(download.url(), style: mono),
              TomText(
                tomId: 'installHelp.route.hashText',
                params: {'hashUrl': download.hashUrl()},
                style: theme.textTheme.bodySmall,
              ),
            ],
            for (final line in route.commandLines) ...[
              const SizedBox(height: 4),
              SelectableText(line, style: mono),
            ],
            if (route.runnable) ...[
              const SizedBox(height: 4),
              tomInstallElevationText(
                route.elevation,
                style: theme.textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 4),
            for (final (i, step) in route.steps.indexed)
              Text('${i + 1}. $step'),
            if (!available && manager != null) ...[
              const SizedBox(height: 4),
              TomText(
                key: ValueKey('tool-install-unavailable-${route.id}'),
                tomId: 'installHelp.route.unavailableText',
                params: {'manager': manager.name, 'homepage': manager.homepage},
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
            if (button != null) ...[
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerRight, child: button),
            ],
          ],
        ),
      ),
    );
  }
}
