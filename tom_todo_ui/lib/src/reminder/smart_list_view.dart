/// The smart-list view (webwork D8 §11.3): a smart list's rows — built-in
/// or the user's, evaluated by the host over its item index — grouped as
/// the list says, its filters as chips above it ("Add filter", a chip's ✕,
/// "Clear filters") and "Duplicate as new smart list".
///
/// The view is controlled: it holds no list and no filters; the host passes
/// what they are now and stores what each act asks for.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import '../todo/todo_agent.dart' show tomTodoUiScopeFor;
import 'reminder_row.dart';
import 'smart_lists.dart';

/// One row of a smart list: an item where its host keeps it.
class TomSmartListRow {
  const TomSmartListRow({
    required this.key,
    required this.item,
    this.listLabel,
    this.readOnly = false,
  });

  /// The host's key of the item (its store and id).
  final String key;
  final TomItem item;

  /// The list it is in, as the host names it: the row's subtitle and its
  /// group in a list-grouped smart list.
  final String? listLabel;

  /// Its home is read-only: the checkbox is greyed.
  final bool readOnly;
}

/// A group of rows: its heading (null for the one group of an ungrouped
/// list) and its rows.
typedef TomSmartListGroup = ({String? heading, List<TomSmartListRow> rows});

/// [rows] grouped by [grouping] (D8 §11.3): by day earliest first with the
/// unscheduled last, by list in the order the lists first appear, or by the
/// day completed newest first. [noDate] heads the unscheduled rows.
List<TomSmartListGroup> tomGroupSmartListRows(
  List<TomSmartListRow> rows,
  TomSmartListGrouping grouping, {
  String dueTime = tomDefaultReminderTime,
  required String noDate,
}) {
  String dayOf(DateTime? at) {
    if (at == null) return noDate;
    final local = at.toLocal();
    return TomItem.encodeDate(DateTime.utc(local.year, local.month, local.day));
  }

  switch (grouping) {
    case TomSmartListGrouping.none:
      return [(heading: null, rows: rows)];
    case TomSmartListGrouping.list:
      final groups = <String, List<TomSmartListRow>>{};
      for (final row in rows) {
        (groups[row.listLabel ?? ''] ??= []).add(row);
      }
      return [
        for (final MapEntry(:key, :value) in groups.entries)
          (heading: key, rows: value),
      ];
    case TomSmartListGrouping.day:
      final sorted = [...rows]
        ..sort((a, b) {
          final x = tomScheduledMoment(a.item, dueTime: dueTime);
          final y = tomScheduledMoment(b.item, dueTime: dueTime);
          if (x == null || y == null) {
            return (x == null ? 1 : 0) - (y == null ? 1 : 0);
          }
          return x.compareTo(y);
        });
      final groups = <String, List<TomSmartListRow>>{};
      for (final row in sorted) {
        (groups[dayOf(tomScheduledMoment(row.item, dueTime: dueTime))] ??= [])
            .add(row);
      }
      return [
        for (final MapEntry(:key, :value) in groups.entries)
          (heading: key, rows: value),
      ];
    case TomSmartListGrouping.completed:
      final sorted = [...rows]
        ..sort((a, b) {
          final x = a.item.completedDate;
          final y = b.item.completedDate;
          if (x == null || y == null) {
            return (x == null ? 1 : 0) - (y == null ? 1 : 0);
          }
          return y.compareTo(x);
        });
      final groups = <String, List<TomSmartListRow>>{};
      for (final row in sorted) {
        (groups[dayOf(row.item.completedDate)] ??= []).add(row);
      }
      return [
        for (final MapEntry(:key, :value) in groups.entries)
          (heading: key, rows: value),
      ];
  }
}

/// A smart list.
class TomSmartListView extends TomStatelessWidget {
  TomSmartListView({
    super.key,
    required this.title,
    required this.rows,
    required this.now,
    this.grouping = TomSmartListGrouping.none,
    this.dueTime = tomDefaultReminderTime,
    this.filters = const TomSmartListFilters(),
    this.onFiltersChanged,
    this.filterOptions = const [],
    this.chipLabel,
    this.onDuplicate,
    this.onToggle,
    this.onOpen,
    this.trailing,
    this.readOnlyTooltip,
  });

  final String title;
  final List<TomSmartListRow> rows;
  final DateTime now;
  final TomSmartListGrouping grouping;
  final String dueTime;

  /// The list's filters, shown as chips.
  final TomSmartListFilters filters;

  /// Stores changed filters; null shows the chips without changing them.
  final ValueChanged<TomSmartListFilters>? onFiltersChanged;

  /// The chips "Add filter" offers.
  final List<TomSmartListChip> filterOptions;

  /// A chip's words; default the filter's name and the value.
  final String Function(TomSmartListChip chip)? chipLabel;

  /// "Duplicate as new smart list"; null leaves it out.
  final VoidCallback? onDuplicate;

  final ValueChanged<TomSmartListRow>? onToggle;
  final ValueChanged<TomSmartListRow>? onOpen;
  final Widget? Function(TomSmartListRow row)? trailing;
  final String? readOnlyTooltip;

  static String keyName(TomTexts texts, String key) => switch (key) {
    'types' => texts.text('smartList.typesFilterText.label'),
    'lists' => texts.text('smartList.listsFilterText.label'),
    'stores' => texts.text('smartList.storesFilterText.label'),
    'categories' => texts.text('smartList.categoriesFilterText.label'),
    'tags' => texts.text('smartList.tagsFilterText.label'),
    'priorities' => texts.text('smartList.prioritiesFilterText.label'),
    _ => texts.text('smartList.flaggedFilterText.label'),
  };

  @override
  Widget buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final texts = TomTexts(tomTodoUiScopeFor(TomScope.current));
    String label(TomSmartListChip chip) =>
        chipLabel?.call(chip) ??
        texts.text(
          'smartList.chipText.label',
          params: {'filter': keyName(texts, chip.key), 'value': chip.value},
        );
    final change = onFiltersChanged;
    final offered = [
      for (final option in filterOptions)
        if (!filters.chips.contains(option)) option,
    ];
    final groups = tomGroupSmartListRows(
      rows,
      grouping,
      dueTime: dueTime,
      noDate: texts.text('smartList.noDateText.label'),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  key: const Key('tom-smart-list-title'),
                  style: theme.textTheme.titleLarge,
                ),
              ),
              Text(
                texts.count('smartList.countMessage', rows.length),
                key: const Key('tom-smart-list-count'),
                style: theme.textTheme.bodySmall,
              ),
              if (onDuplicate != null)
                TomIconButton(
                  key: const Key('tom-smart-list-duplicate'),
                  tomId: 'smartList.duplicateIconButton',
                  icon: const Icon(Icons.copy_all_outlined, size: 18),
                  onPressed: onDuplicate,
                ),
            ],
          ),
        ),
        if (filters.chips.isNotEmpty || (change != null && offered.isNotEmpty))
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final chip in filters.chips)
                  TomInputChip(
                    key: ValueKey(
                      'tom-smart-list-chip-${chip.key}-${chip.value}',
                    ),
                    tomId: 'smartList.filterChip',
                    params: {'label': label(chip)},
                    onDeleted: change == null
                        ? null
                        : () => change(filters.without(chip)),
                  ),
                if (change != null && offered.isNotEmpty)
                  TomPopupMenuButton<TomSmartListChip>(
                    key: const Key('tom-smart-list-add-filter'),
                    tomId: 'smartList.addFilterSelect',
                    icon: const Icon(Icons.filter_list, size: 18),
                    onSelected: (chip) => change(filters.adding(chip)),
                    itemBuilder: (_) => [
                      for (final option in offered)
                        PopupMenuItem(
                          key: ValueKey(
                            'tom-smart-list-option-${option.key}-${option.value}',
                          ),
                          value: option,
                          child: Text(label(option)),
                        ),
                    ],
                  ),
                if (change != null && filters.chips.isNotEmpty)
                  TomTextButton(
                    key: const Key('tom-smart-list-clear-filters'),
                    tomId: 'smartList.clearFiltersButton',
                    onPressed: () => change(const TomSmartListFilters()),
                  ),
              ],
            ),
          ),
        Expanded(
          child: rows.isEmpty
              ? Center(
                  child: TomText(
                    key: const Key('tom-smart-list-empty'),
                    tomId: 'smartList.emptyText',
                  ),
                )
              : ListView(
                  key: const Key('tom-smart-list-rows'),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  children: [
                    for (final group in groups) ...[
                      if (group.heading case final heading?
                          when heading.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 12, 4, 2),
                          child: Text(
                            heading,
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                      for (final row in group.rows)
                        TomReminderRow(
                          key: ValueKey('tom-smart-list-row-${row.key}'),
                          item: row.item,
                          now: now,
                          dueTime: dueTime,
                          subtitle: grouping == TomSmartListGrouping.list
                              ? null
                              : row.listLabel,
                          onToggle: row.readOnly || onToggle == null
                              ? null
                              : () => onToggle!(row),
                          onOpen: onOpen == null ? null : () => onOpen!(row),
                          trailing: trailing?.call(row),
                          readOnlyTooltip: readOnlyTooltip,
                        ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

/// The name of the built-in smart list [list], in [scope] (default the
/// scope current now, the package's own at the root).
String tomBuiltInSmartListTitle(TomBuiltInSmartList list, {TomScope? scope}) {
  final texts = TomTexts(tomTodoUiScopeFor(scope ?? TomScope.current));
  return switch (list) {
    TomBuiltInSmartList.today => texts.text('smartList.todayText.label'),
    TomBuiltInSmartList.scheduled => texts.text(
      'smartList.scheduledText.label',
    ),
    TomBuiltInSmartList.flagged => texts.text('smartList.flaggedText.label'),
    TomBuiltInSmartList.all => texts.text('smartList.allText.label'),
    TomBuiltInSmartList.completed => texts.text(
      'smartList.completedText.label',
    ),
  };
}
