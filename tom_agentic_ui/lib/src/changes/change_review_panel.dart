// Section references: TomSpecs Editor specification

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

import '../agentic_ui_scope.dart';
import 'change_entry.dart';

/// The three-pane **pick-a-pane** review (§9, M1) for a single [ChangeEntry].
///
/// Three read-only panes are shown side by side:
///   1. **Base** — the section value at the last save (`baseAtLastSave`).
///   2. **This edit** — the value this change produced (`afterThisEdit`).
///   3. **Current** — the live value (supplied via [currentValue], since later
///      edits may have changed it).
///
/// This is an inspection/merge view, *not* a blocking gate — the agent's edit
/// already landed. Choosing a pane raises [onPick]; applying that pick is an
/// ordinary, fully-undoable edit that creates a new undo entry (the host wires
/// that through the document controller).
///
/// Its words are `tom_agentic_ui`'s texts (section `changes`), read under the
/// scope the panel is constructed in; its grade is the element
/// `changes.changeReviewPanel` there: `none` draws nothing, below `full` the
/// panes stay readable and *Use this pane* (`changes.usePaneButton`) is
/// disabled with the not-permitted text.
class ChangeReviewPanel extends TomStatelessWidget {
  /// The entry under review.
  final ChangeEntry entry;

  /// The live current value at [ChangeEntry.sectionId] (review pane 3).
  final String? currentValue;

  /// Raised with the chosen pane when the user applies a pick.
  final ValueChanged<ReviewPane> onPick;

  ChangeReviewPanel({
    super.key,
    required this.entry,
    required this.onPick,
    this.currentValue,
  });

  /// The scope the panel reads its texts and grades under.
  final TomScope _scope = tomAgenticUiScopeFor(TomScope.current);

  late final TomTexts _texts = TomTexts(_scope);

  @override
  Widget buildContent(BuildContext context) =>
      _scope.runInScope(() => _build(context));

  Widget _build(BuildContext context) {
    final panel = _texts.grade('changes.changeReviewPanel');
    if (!panel.isVisible) return const SizedBox.shrink();
    final pick = _texts.grade('changes.usePaneButton').narrow(panel);
    final labelStyle = Theme.of(context).textTheme.labelMedium;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(
            entry.sectionId,
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _pane(
                context,
                TomText(tomId: 'changes.basePaneText', style: labelStyle),
                ReviewPane.base,
                entry.baseAtLastSave,
                pick,
              ),
              _pane(
                context,
                TomText(tomId: 'changes.thisEditPaneText', style: labelStyle),
                ReviewPane.thisEdit,
                entry.afterThisEdit,
                pick,
              ),
              _pane(
                context,
                TomText(tomId: 'changes.currentPaneText', style: labelStyle),
                ReviewPane.current,
                currentValue,
                pick,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _pane(
    BuildContext context,
    Widget title,
    ReviewPane pane,
    String? value,
    TomAuthState pick,
  ) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            title,
            const SizedBox(height: 4),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  border: Border.all(color: Theme.of(context).dividerColor),
                ),
                child: SingleChildScrollView(
                  child: value == null
                      ? TomText(tomId: 'changes.emptyValueText')
                      : Text(value),
                ),
              ),
            ),
            const SizedBox(height: 4),
            tomAgenticLockedTip(
              pick.isInteractive
                  ? null
                  : _texts.text('common.notPermittedText.label'),
              TomOutlinedButton(
                tomId: 'changes.usePaneButton',
                onPressed: pick.isInteractive ? () => onPick(pane) : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
