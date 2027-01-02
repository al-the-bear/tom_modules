// Section references: TomSpecs Editor specification

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_agentic/tom_core_agentic.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

import '../agentic_ui_scope.dart';

import 'prompt_queue_controller.dart';

/// The prompt queue column (§11.2, Col 2): the staged/pending prompts with
/// per-item status, reorder (up/down), remove and retry, plus a "Send next"
/// action that dispatches the first pending item.
///
/// Renders over a [PromptQueueController]; every control routes back through
/// the controller (which persists + notifies), so the column repaints as
/// dispatch transitions each item's status.
///
/// Its words are `tom_agentic_ui`'s texts (section `queue`), read under the
/// scope the view is constructed in; its grade is the element
/// `queue.promptQueueView` there: `none` draws nothing, below `full` sending,
/// retrying, reordering and removing are disabled with the not-permitted
/// text, while the items stay shown and the list scrolls. Each control has
/// an element of its own too (`queue.sendNextButton`,
/// `queue.retryIconButton`, `queue.moveUpIconButton`,
/// `queue.moveDownIconButton`, `queue.removeIconButton`).
///
/// A host that lets the user only read the queue for a reason of its own
/// passes [readOnly], which disables the same controls; [readOnlyTooltip]
/// replaces the not-permitted text on them.
class PromptQueueView extends TomStatelessWidget {
  PromptQueueView({
    super.key,
    required this.controller,
    this.readOnly = false,
    this.readOnlyTooltip,
  });

  /// The queue controller this column renders and drives.
  final PromptQueueController controller;

  /// Whether the user may only read the queue: nothing that changes it or
  /// sends one of its prompts runs.
  final bool readOnly;

  /// The tooltip of the controls a grade below `full` or [readOnly]
  /// disables. Null: the package's not-permitted text.
  final String? readOnlyTooltip;

  /// The scope the view reads its texts and grades under.
  final TomScope _scope = tomAgenticUiScopeFor(TomScope.current);

  late final TomTexts _texts = TomTexts(_scope);

  /// The grade of [id], narrowed by the view's and by [readOnly].
  TomAuthState _grade(String id) {
    final grade = _texts
        .grade(id)
        .narrow(_texts.grade('queue.promptQueueView'));
    return readOnly ? grade.narrow(TomAuthState.read) : grade;
  }

  /// The tooltip of a control graded [grade]: null when it may act, else the
  /// not-permitted text.
  String? _locked(TomAuthState grade) => grade.isInteractive
      ? null
      : readOnlyTooltip ?? _texts.text('common.notPermittedText.label');

  @override
  Widget buildContent(BuildContext context) {
    if (!_texts.grade('queue.promptQueueView').isVisible) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => _scope.runInScope(() {
        final items = controller.items;
        final hasPending = items.any(
          (p) => p.status == QueuedPromptStatus.pending,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(theme, items.length, hasPending),
            const Divider(height: 1),
            Expanded(
              child: items.isEmpty
                  ? _empty(theme)
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      itemCount: items.length,
                      itemBuilder: (context, i) =>
                          _scope.runInScope(() => _item(theme, items[i], i)),
                    ),
            ),
          ],
        );
      }),
    );
  }

  Widget _header(ThemeData theme, int count, bool hasPending) {
    final sendNext = _grade('queue.sendNextButton');
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: TomText(
              tomId: 'queue.titleText',
              params: {'count': count},
              style: theme.textTheme.titleSmall,
            ),
          ),
          tomAgenticLockedTip(
            _locked(sendNext),
            TomTextButton(
              key: const Key('prompt-queue-send-next'),
              tomId: 'queue.sendNextButton',
              onPressed:
                  sendNext.isInteractive &&
                      hasPending &&
                      !controller.isDispatching
                  ? controller.sendNext
                  : null,
              icon: const Icon(Icons.play_arrow, size: 18),
            ),
          ),
        ],
      ),
    );
  }

  Widget _empty(ThemeData theme) => Center(
    child: TomText(
      tomId: 'queue.emptyText',
      textAlign: TextAlign.center,
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    ),
  );

  Widget _item(ThemeData theme, QueuedPrompt item, int index) {
    final isLast = index == controller.items.length - 1;
    final retry = _grade('queue.retryIconButton');
    final up = _grade('queue.moveUpIconButton');
    final down = _grade('queue.moveDownIconButton');
    final remove = _grade('queue.removeIconButton');
    return ListTile(
      dense: true,
      leading: _statusChip(theme, item.status),
      title: Text(
        item.originalText,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyMedium,
      ),
      subtitle: item.error == null
          ? null
          : Text(
              item.error!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (item.status == QueuedPromptStatus.error)
            TomIconButton(
              key: Key('prompt-queue-retry-${item.id}'),
              tomId: 'queue.retryIconButton',
              tooltip: _locked(retry),
              icon: const Icon(Icons.refresh, size: 18),
              onPressed: !retry.isInteractive || controller.isDispatching
                  ? null
                  : () => controller.retry(item.id),
            ),
          TomIconButton(
            key: Key('prompt-queue-up-${item.id}'),
            tomId: 'queue.moveUpIconButton',
            tooltip: _locked(up),
            icon: const Icon(Icons.arrow_upward, size: 18),
            onPressed: !up.isInteractive || index == 0
                ? null
                : () => controller.moveUp(index),
          ),
          TomIconButton(
            key: Key('prompt-queue-down-${item.id}'),
            tomId: 'queue.moveDownIconButton',
            tooltip: _locked(down),
            icon: const Icon(Icons.arrow_downward, size: 18),
            onPressed: !down.isInteractive || isLast
                ? null
                : () => controller.moveDown(index),
          ),
          TomIconButton(
            key: Key('prompt-queue-remove-${item.id}'),
            tomId: 'queue.removeIconButton',
            tooltip: _locked(remove),
            icon: const Icon(Icons.close, size: 18),
            onPressed: remove.isInteractive
                ? () => controller.removeById(item.id)
                : null,
          ),
        ],
      ),
    );
  }

  Widget _statusChip(ThemeData theme, QueuedPromptStatus status) {
    final scheme = theme.colorScheme;
    final (color, icon, label) = switch (status) {
      QueuedPromptStatus.staged => (
        scheme.outline,
        Icons.drafts_outlined,
        _texts.text('queue.stagedTooltip.tooltip'),
      ),
      QueuedPromptStatus.pending => (
        scheme.primary,
        Icons.schedule,
        _texts.text('queue.pendingTooltip.tooltip'),
      ),
      QueuedPromptStatus.sending => (
        scheme.tertiary,
        Icons.send,
        _texts.text('queue.sendingTooltip.tooltip'),
      ),
      QueuedPromptStatus.sent => (
        scheme.secondary,
        Icons.check_circle_outline,
        _texts.text('queue.sentTooltip.tooltip'),
      ),
      QueuedPromptStatus.error => (
        scheme.error,
        Icons.error_outline,
        _texts.text('queue.errorTooltip.tooltip'),
      ),
    };
    return Tooltip(
      message: label,
      child: Icon(icon, size: 18, color: color),
    );
  }
}
