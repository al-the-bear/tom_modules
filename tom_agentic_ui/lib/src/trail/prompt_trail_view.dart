// Section references: TomSpecs Editor specification

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_agentic/tom_core_agentic.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show ScopeCapture, TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

import '../agentic_ui_scope.dart';

import 'prompt_trail_controller.dart';

/// The prompt trail column (§11.3, Col 3): the request/answer pairs of past
/// SDK exchanges, newest-first. Each row previews the request and answer;
/// tapping it opens the full request/answer body in a dialog.
///
/// Renders over a [PromptTrailController]; a pair whose answer is still
/// streaming shows a "waiting" placeholder until [PromptTrailController]
/// closes it.
///
/// Its words are `tom_agentic_ui`'s texts (section `trail`), read under the
/// scope the view is constructed in; its grade is the element
/// `trail.promptTrailView` there: `none` draws nothing. The trail changes
/// nothing, so below `full` it reads as it does at `full`; the exchange
/// dialog is the element `trail.exchangeDialog` (graded `none`, a row opens
/// nothing).
class PromptTrailView extends TomStatelessWidget {
  PromptTrailView({super.key, required this.controller});

  /// The trail controller this column renders.
  final PromptTrailController controller;

  /// The scope the view reads its texts and grades under.
  final TomScope _scope = tomAgenticUiScopeFor(TomScope.current);

  late final TomTexts _texts = TomTexts(_scope);

  @override
  Widget buildContent(BuildContext context) {
    if (!_texts.grade('trail.promptTrailView').isVisible) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => _scope.runInScope(() {
        // Newest-first.
        final pairs = controller.pairs.reversed.toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: TomText(
                tomId: 'trail.titleText',
                params: {'count': pairs.length},
                style: theme.textTheme.titleSmall,
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: pairs.isEmpty
                  ? _empty(theme)
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      itemCount: pairs.length,
                      itemBuilder: (context, i) => _scope.runInScope(
                        () => _item(context, theme, pairs[i]),
                      ),
                      separatorBuilder: (context, index) =>
                          const Divider(height: 1),
                    ),
            ),
          ],
        );
      }),
    );
  }

  Widget _empty(ThemeData theme) => Center(
    child: TomText(
      tomId: 'trail.emptyText',
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    ),
  );

  Widget _item(BuildContext context, ThemeData theme, TrailPair pair) {
    final answer = pair.answer;
    final waitingStyle = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      fontStyle: FontStyle.italic,
    );
    return ListTile(
      dense: true,
      title: Text(
        pair.request.text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyMedium,
      ),
      subtitle: answer == null
          ? TomText(
              tomId: 'trail.waitingText',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: waitingStyle,
            )
          : Text(
              answer.text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
      onTap: _texts.grade('trail.exchangeDialog').isVisible
          ? () => _showBody(context, pair)
          : null,
    );
  }

  void _showBody(BuildContext context, TrailPair pair) {
    final capture = ScopeCapture(scope: _scope);
    unawaited(
      showDialog<void>(
        context: context,
        builder: (context) => capture.run(() {
          final theme = Theme.of(context);
          final answer = pair.answer;
          return TomAlertDialog(
            tomId: 'trail.exchangeDialog',
            content: SizedBox(
              width: 560,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TomText(
                      tomId: 'trail.requestText',
                      style: theme.textTheme.labelLarge,
                    ),
                    const SizedBox(height: 4),
                    SelectableText(pair.request.text),
                    const SizedBox(height: 16),
                    TomText(
                      tomId: 'trail.answerText',
                      style: theme.textTheme.labelLarge,
                    ),
                    const SizedBox(height: 4),
                    answer == null
                        ? TomSelectableText(tomId: 'trail.streamingText')
                        : SelectableText(answer.text),
                  ],
                ),
              ),
            ),
            actions: [
              TomTextButton(
                tomId: 'trail.closeButton',
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          );
        }),
      ),
    );
  }
}
