// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The confirmation every install needs (legal question L-3): before a route
/// runs, the user sees who publishes the tool, under which terms, what the
/// route installs where and what it runs, and confirms it.
library;

import 'package:flutter/material.dart';
import 'package:tom_tool_installer/tom_tool_installer.dart';

/// Asks the user to confirm installing [installable] with [route]; true only
/// when they accepted. [onOpenTerms] adds a button that opens the terms'
/// link.
Future<bool> showTomInstallConfirmation(
  BuildContext context, {
  required TomInstallable installable,
  required TomInstallRoute route,
  ValueChanged<String>? onOpenTerms,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => TomInstallConfirmDialog(
        installable: installable,
        route: route,
        onOpenTerms: onOpenTerms,
      ),
    ) ??
    false;

/// The confirmation dialog: the publisher, the terms (name, link, notice),
/// what the route installs where, its download and hash check, its commands
/// and how it gets its rights; *Cancel* or *Accept and install*.
class TomInstallConfirmDialog extends StatelessWidget {
  const TomInstallConfirmDialog({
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
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mono = theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace');
    final download = route.download;
    final terms = installable.terms;
    return AlertDialog(
      key: const ValueKey('tool-install-confirm-dialog'),
      title: Text('Install ${installable.name} with ${route.label}?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${installable.name} ${route.versionOffered ?? installable.version} '
              'is published by ${installable.publisher}.',
              key: const ValueKey('tool-install-confirm-publisher'),
            ),
            const SizedBox(height: 8),
            Text(
              'It is used under ${terms.name}: ${terms.notice}',
              key: const ValueKey('tool-install-confirm-terms'),
            ),
            Row(
              children: [
                Expanded(child: SelectableText(terms.url, style: mono)),
                if (onOpenTerms != null)
                  TextButton(
                    key: const ValueKey('tool-install-confirm-open-terms'),
                    onPressed: () => onOpenTerms!(terms.url),
                    child: const Text('Read the terms'),
                  ),
              ],
            ),
            if (route.installs != null) ...[
              const SizedBox(height: 8),
              Text(
                'It installs: ${route.installs}.',
                key: const ValueKey('tool-install-confirm-installs'),
              ),
            ],
            const SizedBox(height: 8),
            if (download != null)
              Text(
                'This downloads ${download.fileName()}, checks its SHA-256 '
                'against ${download.hashUrl()}, unpacks it and runs:',
              )
            else
              const Text('This runs:'),
            const SizedBox(height: 4),
            for (final line in route.commandLines)
              SelectableText(line, style: mono),
            const SizedBox(height: 8),
            Text(
              route.elevation.description,
              key: const ValueKey('tool-install-confirm-elevation'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('tool-install-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('tool-install-confirm'),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Accept and install'),
        ),
      ],
    );
  }
}
