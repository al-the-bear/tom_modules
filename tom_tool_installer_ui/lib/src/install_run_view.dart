// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:flutter/material.dart';
import 'package:tom_tool_installer/tom_tool_installer.dart';

/// A run of a route as the install help shows it: running (with *Stop*), or
/// ended with its result, and the output as it came.
class TomInstallRunView extends StatelessWidget {
  const TomInstallRunView({
    super.key,
    required this.toolName,
    required this.route,
    required this.output,
    required this.result,
    required this.onStop,
  });

  /// The tool's name, e.g. `LibreOffice`.
  final String toolName;
  final TomInstallRoute route;
  final String output;

  /// Its end; null while it runs.
  final TomInstallResult? result;

  /// Stops it; null when it cannot be stopped.
  final VoidCallback? onStop;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = result;
    final String status;
    if (r == null) {
      status = 'Installing with ${route.label}…';
    } else if (r.ok) {
      status =
          'The install with ${route.label} finished. Choose Check again to '
          'use $toolName.';
    } else {
      status =
          'The install with ${route.label} failed (exit ${r.exitCode})'
          '${r.message == null ? '' : ': ${r.message}'}. '
          'Check again, or try another route.';
    }
    return Card(
      key: const ValueKey('tool-install-run'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (r == null) ...[
                  const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 8),
                ] else
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Icon(
                      r.ok ? Icons.check_circle_outline : Icons.error_outline,
                      size: 16,
                      color: r.ok ? null : theme.colorScheme.error,
                    ),
                  ),
                Expanded(
                  child: Text(
                    status,
                    key: const ValueKey('tool-install-status'),
                  ),
                ),
                if (r == null && onStop != null)
                  TextButton(
                    key: const ValueKey('tool-install-stop'),
                    onPressed: onStop,
                    child: const Text('Stop'),
                  ),
              ],
            ),
            if (output.isNotEmpty) ...[
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 240),
                child: SingleChildScrollView(
                  reverse: true,
                  child: SelectableText(
                    output,
                    key: const ValueKey('tool-install-output'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
