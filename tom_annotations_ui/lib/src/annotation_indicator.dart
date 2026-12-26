/// The indicator of annotation changes not yet delivered (D11 §7.3), and the
/// report of folders whose annotations could not be opened.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_annotations/tom_annotations.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

import 'annotation_controller.dart';
import 'backend_prose.dart';

/// What the indicator says: its label, its tooltip, whether it is waiting on
/// GitHub, and whether selecting it retries.
typedef TomAnnotationIndicatorText = ({
  String label,
  String tooltip,
  bool waiting,
  bool canRetry,
});

/// The indicator's words for [count] undelivered changes, waiting on [pause]
/// when GitHub asked to wait.
TomAnnotationIndicatorText tomAnnotationIndicatorText(
  TomTexts texts, {
  required int count,
  required TomAnnotationPause? pause,
}) {
  if (pause == null) {
    return (
      label: texts.count(
        'indicator.undeliveredMessage',
        count,
        params: {'count': count},
      ),
      tooltip: texts.text('indicator.undeliveredText.label'),
      waiting: false,
      canRetry: true,
    );
  }
  final at = _clock(pause.until);
  return switch (pause.kind) {
    TomRateLimitKind.throttle => (
      label: texts.count(
        'indicator.retryingMessage',
        count,
        params: {'count': count},
      ),
      tooltip: texts.text('indicator.throttledText.label'),
      waiting: true,
      canRetry: true,
    ),
    TomRateLimitKind.blocked => (
      label: texts.count(
        'indicator.waitingAboutMessage',
        count,
        params: {'count': count, 'at': at},
      ),
      tooltip: texts.text('indicator.blockedText.label', params: {'at': at}),
      waiting: true,
      canRetry: false,
    ),
    TomRateLimitKind.quota => (
      label: texts.count(
        'indicator.waitingUntilMessage',
        count,
        params: {'count': count, 'at': at},
      ),
      tooltip: texts.text('indicator.quotaText.label', params: {'at': at}),
      waiting: true,
      canRetry: false,
    ),
  };
}

String _clock(DateTime at) {
  final local = at.toLocal();
  return '${local.hour.toString().padLeft(2, '0')}:'
      '${local.minute.toString().padLeft(2, '0')}';
}

/// The undelivered-annotations indicator of a host's status line: absent
/// while everything is delivered; selecting it retries the queue when that
/// can help.
class TomAnnotationIndicator extends TomStatelessWidget {
  final TomAnnotationController controller;

  /// Only the icon, for a narrow status line.
  final bool iconOnly;

  TomAnnotationIndicator({
    super.key,
    required this.controller,
    this.iconOnly = false,
  });

  @override
  Widget buildContent(BuildContext context) {
    // Read now, in the scope this is built in: the builder below runs later.
    final texts = TomTexts(TomScope.current);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final count = controller.offlineFailureCount;
        if (count == 0) return const SizedBox.shrink();

        final color = Theme.of(context).colorScheme.tertiary;
        final folders =
            controller.offlineFailures.keys
                .map((scope) => scope.folder)
                .toList()
              ..sort();
        final text = tomAnnotationIndicatorText(
          texts,
          count: count,
          pause: controller.pause,
        );

        return Tooltip(
          message: '${text.tooltip}\n${folders.join('\n')}',
          child: InkWell(
            key: const Key('tom-annotation-indicator'),
            onTap: text.canRetry ? controller.retryUndelivered : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    text.waiting
                        ? Icons.hourglass_bottom
                        : Icons.cloud_off_outlined,
                    size: 14,
                    color: color,
                  ),
                  if (!iconOnly) ...[
                    const SizedBox(width: 4),
                    // Flexible: in a status bar slot narrower than the
                    // label, the label ellipsizes instead of overflowing.
                    Flexible(
                      child: Text(
                        text.label,
                        style: Theme.of(context).textTheme.labelSmall
                            ?.copyWith(color: color),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Shows, one dialog each, the folders whose annotations could not be
/// opened, and dismisses them. Texts are read under the scope this is called
/// in.
Future<void> reportTomAnnotationErrors(
  BuildContext context,
  TomAnnotationController controller,
) async {
  final scope = TomScope.current;
  for (final error in controller.errors) {
    if (!context.mounted) return;
    controller.dismiss(error);
    await TomDialogs.showDialog<void>(
      context: context,
      builder: (context) =>
          scope.runInScope(() => _OpenFailureDialog(error: error)),
    );
  }
}

class _OpenFailureDialog extends TomStatelessWidget {
  _OpenFailureDialog({required this.error});

  final TomAnnotationError error;

  @override
  Widget buildContent(BuildContext context) {
    final texts = TomTexts(TomScope.current);
    return TomAlertDialog(
      key: const Key('tom-annotation-error'),
      tomId: 'openFailure.unavailableDialog',
      content: Text(
        texts.text(
          'openFailure.explanationText.label',
          params: {
            'folder': error.scope.folder,
            'reason': tomAnnotationOpenFailureMessage(texts, error.error),
          },
        ),
      ),
      actions: [
        TomTextButton(
          tomId: 'openFailure.okButton',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
