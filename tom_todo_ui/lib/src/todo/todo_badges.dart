/// The facet badges a todo wears, on a row and on a board card.
///
/// One widget rather than two: the two surfaces show the *same* facets, and
/// two renderings of one fact drift — the board would gain a badge the row
/// never grew, and the user would learn each surface separately.
library;

import 'package:flutter/material.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import 'package:tom_ui_support/tom_ui_support.dart';

import 'todo_agent.dart';

/// The word a status is shown as, read under the scope current now.
String tomTodoStatusText(TomTexts texts, TomTodoStatus status) =>
    switch (status) {
      TomTodoStatus.notStarted => texts.text('status.notStartedText.label'),
      TomTodoStatus.inProgress => texts.text('status.inProgressText.label'),
      TomTodoStatus.blocked => texts.text('status.blockedText.label'),
      TomTodoStatus.decisionNeeded => texts.text(
        'status.decisionNeededText.label',
      ),
      TomTodoStatus.failed => texts.text('status.failedText.label'),
      TomTodoStatus.waitingForRepeat => texts.text(
        'status.waitingForRepeatText.label',
      ),
      TomTodoStatus.group => texts.text('status.groupText.label'),
      TomTodoStatus.none => texts.text('status.noneText.label'),
      TomTodoStatus.completed => texts.text('status.completedText.label'),
      TomTodoStatus.cancelled => texts.text('status.cancelledText.label'),
    };

/// The word a priority is shown as; null is no priority.
String tomTodoPriorityText(TomTexts texts, TomTodoPriority? priority) =>
    switch (priority) {
      null => texts.text('priority.noneText.label'),
      TomTodoPriority.low => texts.text('priority.lowText.label'),
      TomTodoPriority.medium => texts.text('priority.mediumText.label'),
      TomTodoPriority.high => texts.text('priority.highText.label'),
      TomTodoPriority.critical => texts.text('priority.criticalText.label'),
    };

/// The facet badges of one todo item — whose it is, priority, due, estimate,
/// tags, what it waits on and what waits on it. Renders nothing when the item
/// has none of them.
///
/// Its words are read under the scope it is constructed in (the package's
/// own, [tomTodoUiScope], when that is none): the status and priority words,
/// the tooltips.
class TomTodoBadges extends StatelessWidget {
  TomTodoBadges({super.key, required this.item})
    : _scope = tomTodoUiScopeFor(TomScope.current);

  final TomItem item;

  final TomScope _scope;

  /// Whether [status] wears a badge: every status the checkbox cannot
  /// express. `not-started` and `completed` are already visible as the
  /// checkbox state, so badging them would be a second, redundant channel.
  ///
  /// Exhaustive on purpose, so a status the shared model gains is a compile
  /// error here rather than a silently unbadged row.
  static bool _badgesStatus(TomTodoStatus status) => switch (status) {
    TomTodoStatus.notStarted || TomTodoStatus.completed => false,
    TomTodoStatus.inProgress ||
    TomTodoStatus.blocked ||
    TomTodoStatus.decisionNeeded ||
    // The work did not succeed: open, and needs attention.
    TomTodoStatus.failed ||
    TomTodoStatus.waitingForRepeat ||
    TomTodoStatus.cancelled ||
    // A group of todos is no work itself: the checkbox cannot say that.
    TomTodoStatus.group ||
    // An item not treated as a todo now: neither open work nor done.
    TomTodoStatus.none => true,
  };

  static Color _priorityColor(TomTodoPriority priority) => switch (priority) {
    TomTodoPriority.low => Colors.blueGrey,
    TomTodoPriority.medium => Colors.blue,
    TomTodoPriority.high => Colors.orange,
    TomTodoPriority.critical => Colors.red,
  };

  static bool _hasNotes(TomItem item) =>
      (item.description ?? '').trim().isNotEmpty ||
      (item.notes ?? '').trim().isNotEmpty;

  /// Whether [item] wears any badge — what a row asks before giving the
  /// badges a line of their own.
  static bool hasAny(TomItem item) =>
      (item.workflow?.userAction ?? false) ||
      _badgesStatus(item.status) ||
      item.priority != null ||
      item.due != null ||
      item.estimate != null ||
      item.tags.isNotEmpty ||
      item.hasBlocker ||
      item.hasOpenDecision ||
      _hasNotes(item) ||
      item.blocking.isNotEmpty ||
      item.dependencies.isNotEmpty ||
      TomTodoAgentBadges.hasAny(item);

  @override
  Widget build(BuildContext context) => _scope.runInScope(() {
    if (!hasAny(item)) return const SizedBox.shrink();
    return Wrap(spacing: 4, runSpacing: 2, children: _badges(TomTexts()));
  });

  List<Widget> _badges(TomTexts texts) => <Widget>[
    // The user's to do: an agent only prepares and reports, and a queue
    // walk passes it by (`user_action`). The VS Code extension marks it 👤;
    // the same mark here, so a todo reads the same in every host.
    if (item.workflow?.userAction ?? false)
      TomTooltip(
        key: Key('tom-todo-user-action-${item.id}'),
        tomId: 'badges.userActionTooltip',
        child: const TomTodoBadgeChip(text: '👤', color: Colors.purple),
      ),
    if (_badgesStatus(item.status))
      TomTodoBadgeChip(
        text: tomTodoStatusText(texts, item.status),
        color: Colors.purple,
      ),
    if (item.priority != null)
      TomTodoBadgeChip(
        text: tomTodoPriorityText(texts, item.priority),
        color: _priorityColor(item.priority!),
      ),
    if (item.due != null)
      TomTodoBadgeChip(
        text: TomItem.encodeDate(item.due!),
        color: Colors.teal,
        icon: Icons.event,
      ),
    if (item.estimate != null)
      TomTodoBadgeChip(
        text: item.estimate!,
        color: Colors.indigo,
        icon: Icons.timer_outlined,
      ),
    for (final tag in item.tags)
      TomTodoBadgeChip(text: '#$tag', color: Colors.grey),
    // What the row does not show: that there is more to read (a
    // description) and what the todo waits on (its dependencies). Shown on
    // the row and on a board card alike, so the details are discoverable
    // without opening every todo.
    if (item.hasBlocker)
      Tooltip(
        key: Key('tom-todo-has-blockers-${item.id}'),
        message: [
          if (item.blockedBy.isNotEmpty)
            texts.count('badges.blockedByMessage', item.blockedBy.length),
          for (final condition in item.blockedUntil)
            texts.text(
              'badges.blockedUntilMessage.text',
              params: {'condition': condition},
            ),
        ].join('\n'),
        child: TomTodoBadgeChip(
          text: '${item.blockedBy.length + item.blockedUntil.length}',
          color: Colors.red,
          icon: Icons.block,
        ),
      ),
    if (item.hasOpenDecision)
      Tooltip(
        key: Key('tom-todo-has-open-decisions-${item.id}'),
        message: [
          for (final d in item.workflow?.decisions ?? const <TomTodoDecision>[])
            if (d.isOpen) d.summary,
        ].join('\n'),
        child: TomTodoBadgeChip(
          text:
              '${(item.workflow?.decisions ?? const <TomTodoDecision>[]).where((d) => d.isOpen).length}',
          color: Colors.purple,
          icon: Icons.help_outline,
        ),
      ),
    if (_hasNotes(item))
      TomTooltip(
        key: Key('tom-todo-has-description-${item.id}'),
        tomId: 'badges.descriptionTooltip',
        child: TomTodoBadgeChip(
          text: texts.text('badges.notesText.label'),
          color: Colors.brown,
          icon: Icons.notes,
        ),
      ),
    // What waits on this one: `blocking`, the reverse of the others'
    // `blocked_by`, kept in step by the todo writers. ⛓️ as in the
    // extension.
    if (item.blocking.isNotEmpty)
      Tooltip(
        key: Key('tom-todo-blocks-${item.id}'),
        message: [
          texts.count('badges.blocksMessage', item.blocking.length),
          ...item.blocking,
        ].join('\n'),
        child: TomTodoBadgeChip(
          text: '⛓️ ${item.blocking.length}',
          color: Colors.deepPurple,
        ),
      ),
    if (item.dependencies.isNotEmpty)
      Tooltip(
        key: Key('tom-todo-has-dependencies-${item.id}'),
        message: texts.count(
          'badges.dependsOnMessage',
          item.dependencies.length,
        ),
        child: TomTodoBadgeChip(
          text: '${item.dependencies.length}',
          color: Colors.deepOrange,
          icon: Icons.link,
        ),
      ),
    // The role and the guidelines, under the same scope.
    if (TomTodoAgentBadges.hasAny(item)) TomTodoAgentBadges(item: item),
  ];
}

/// One badge: a tinted chip with an optional icon.
class TomTodoBadgeChip extends StatelessWidget {
  const TomTodoBadgeChip({
    super.key,
    required this.text,
    required this.color,
    this.icon,
  });

  final String text;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    // The hue names the facet; its lightness is moved until the text reads on
    // the chip, in either theme (wonetestb4).
    final chip = tomTintedChip(color, Theme.of(context).colorScheme.surface);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: chip.background,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: chip.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: chip.foreground),
            const SizedBox(width: 3),
          ],
          // Flexible, because a `Wrap` wraps *between* badges, never
          // inside one: a single badge wider than the line — a long tag at
          // double text scale on a 238 px card — overflowed (woneqrc7).
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: chip.foreground),
            ),
          ),
        ],
      ),
    );
  }
}
