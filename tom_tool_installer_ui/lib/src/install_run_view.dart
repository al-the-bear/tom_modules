// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_tool_installer/tom_tool_installer.dart';

import 'tool_installer_ui_scope.dart';

/// A run of a route as the install help shows it: running (with *Stop*), or
/// ended with its result, and the output as it came.
///
/// Its words are `run.*`; *Stop* (`run.stopButton`) is graded by itself. The
/// route's label, the tool's name, the exit code, the run's message and its
/// output are runtime values.
class TomInstallRunView extends TomStatelessWidget {
  TomInstallRunView({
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
  Widget buildContent(BuildContext context) => tomToolInstallerUiScopeFor(
    TomScope.current,
  ).runInScope(() => _view(context, TomTexts(TomScope.current)));

  Widget _view(BuildContext context, TomTexts texts) {
    final theme = Theme.of(context);
    final r = result;
    const statusKey = ValueKey('tool-install-status');
    final Widget status;
    if (r == null) {
      status = TomText(
        key: statusKey,
        tomId: 'run.runningText',
        params: {'route': route.label},
      );
    } else if (r.ok) {
      status = TomText(
        key: statusKey,
        tomId: 'run.finishedText',
        params: {'route': route.label, 'tool': toolName},
      );
    } else {
      status = TomText(
        key: statusKey,
        tomId: 'run.failedText',
        params: {
          'route': route.label,
          'exitCode': r.exitCode,
          'message': r.message,
        },
      );
    }
    final stop = texts.grade('run.stopButton');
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
                Expanded(child: status),
                if (r == null && onStop != null && stop.isVisible)
                  tomToolInstallerLockedTip(
                    stop.isInteractive
                        ? null
                        : texts.text('common.notPermittedText.label'),
                    TomTextButton(
                      key: const ValueKey('tool-install-stop'),
                      tomId: 'run.stopButton',
                      onPressed: stop.isInteractive ? onStop : null,
                    ),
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
