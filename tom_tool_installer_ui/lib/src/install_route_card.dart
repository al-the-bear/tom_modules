// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:flutter/material.dart';
import 'package:tom_tool_installer/tom_tool_installer.dart';

/// One install route as the install help offers it: its label and the
/// version it delivers, what it installs where, its download and commands,
/// how it gets its rights, its steps, a missing package manager, and its
/// button (*Install with …*, or *Open the download page* for a by-hand
/// route).
class TomInstallRouteCard extends StatelessWidget {
  const TomInstallRouteCard({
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
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mono = theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace');
    final manager = route.packageManager;
    final download = route.download;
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
              Text(
                'Installs ${route.installs}.',
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (download != null) ...[
              const SizedBox(height: 4),
              SelectableText(download.url(), style: mono),
              Text(
                'Checked against its SHA-256: ${download.hashUrl()}',
                style: theme.textTheme.bodySmall,
              ),
            ],
            for (final line in route.commandLines) ...[
              const SizedBox(height: 4),
              SelectableText(line, style: mono),
            ],
            if (route.runnable) ...[
              const SizedBox(height: 4),
              Text(
                route.elevation.description,
                style: theme.textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 4),
            for (final (i, step) in route.steps.indexed)
              Text('${i + 1}. $step'),
            if (!available && manager != null) ...[
              const SizedBox(height: 4),
              Text(
                'Needs ${manager.name}, which was not found on this '
                'computer${manager.homepage == null ? '' : ' (${manager.homepage})'}.',
                key: ValueKey('tool-install-unavailable-${route.id}'),
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: route.runnable
                  ? FilledButton.tonal(
                      key: ValueKey('tool-install-run-${route.id}'),
                      onPressed: available ? onInstall : null,
                      child: Text('Install with ${route.label}'),
                    )
                  : OutlinedButton(
                      key: const ValueKey('tool-install-download'),
                      onPressed: onOpenDownloadPage,
                      child: const Text('Open the download page'),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
