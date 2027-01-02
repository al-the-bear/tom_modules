// Section references: TomSpecs Editor specification

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

import '../agentic_ui_scope.dart';
import 'change_entry.dart';
import 'change_log.dart';

/// The right-panel **Change Log** (§9): lists [ChangeEntry]s newest first,
/// grouped by agent turn, each row showing its section id + summary.
///
/// Selecting a row raises [onSelect] so the host can open the three-way
/// [ChangeReviewPanel] for that entry. The panel is pure UI: it renders over a
/// [ChangeLog] and owns no document state.
///
/// Its words are `tom_agentic_ui`'s texts (section `changes`), read under the
/// scope the panel is constructed in; its grade is the element
/// `changes.changeLogPanel` there: `none` draws nothing. Selecting a row
/// only opens its review, so it stays possible below `full`; the review
/// panel grades the pick.
class ChangeLogPanel extends TomStatelessWidget {
  /// The change log to render.
  final ChangeLog log;

  /// The currently selected entry (highlighted), if any.
  final ChangeEntry? selected;

  /// Raised when the user taps an entry row.
  final ValueChanged<ChangeEntry> onSelect;

  ChangeLogPanel({
    super.key,
    required this.log,
    required this.onSelect,
    this.selected,
  });

  /// The scope the panel reads its texts and grades under.
  final TomScope _scope = tomAgenticUiScopeFor(TomScope.current);

  late final TomTexts _texts = TomTexts(_scope);

  @override
  Widget buildContent(BuildContext context) {
    if (!_texts.grade('changes.changeLogPanel').isVisible) {
      return const SizedBox.shrink();
    }
    return ListenableBuilder(
      listenable: log,
      builder: (context, _) => _scope.runInScope(() {
        if (log.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: TomText(tomId: 'changes.emptyText'),
            ),
          );
        }
        final groups = log.groups;
        return ListView.builder(
          itemCount: groups.length,
          itemBuilder: (context, i) => _scope.runInScope(() {
            final group = groups[i];
            return TomExpansionTile(
              key: ValueKey(group.turnId),
              tomId: 'changes.turnTile',
              params: {'turn': group.turnId, 'count': group.entries.length},
              initiallyExpanded: true,
              children: [
                for (final entry in group.entries.reversed)
                  ListTile(
                    dense: true,
                    selected: entry.id == selected?.id,
                    title: Text(entry.sectionId),
                    subtitle: Text(entry.summary(_texts)),
                    onTap: () => onSelect(entry),
                  ),
              ],
            );
          }),
        );
      }),
    );
  }
}
