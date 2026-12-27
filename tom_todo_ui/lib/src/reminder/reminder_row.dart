/// The reminder row (webwork D8 §11.1): checkbox, title, the due / time
/// chip, a repeat icon, the flag and the priority marks — Apple Reminders'
/// row over a `TomItem`, whatever its types.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import '../todo/todo_agent.dart' show tomTodoUiScopeFor;
import 'smart_lists.dart';

/// The chip's words for [item]'s scheduled moment, or null when it has
/// none: the day (`yyyy-MM-dd`) and, for a reminder or a time set, the time.
String? tomReminderChipText(
  TomTexts texts,
  TomItem item, {
  String dueTime = tomDefaultReminderTime,
}) {
  final at = tomScheduledMoment(item, dueTime: dueTime)?.toLocal();
  if (at == null) return null;
  final day = TomItem.encodeDate(DateTime.utc(at.year, at.month, at.day));
  final timed = item.reminders.isNotEmpty;
  final time =
      '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
  return texts.text(
    'reminderRow.dueChipText.label',
    params: {'day': day, 'time': timed ? time : null},
  );
}

/// A reminder row. [onToggle] completes and reopens it (null: its home is
/// read-only, the checkbox greyed with [readOnlyTooltip]); [onOpen] opens
/// its editor; [trailing] is the host's menu.
class TomReminderRow extends TomStatelessWidget {
  TomReminderRow({
    super.key,
    required this.item,
    required this.now,
    this.dueTime = tomDefaultReminderTime,
    this.onToggle,
    this.onOpen,
    this.subtitle,
    this.trailing,
    this.readOnlyTooltip,
  });

  final TomItem item;

  /// The moment the row is drawn at: an item scheduled before it is
  /// overdue.
  final DateTime now;
  final String dueTime;
  final VoidCallback? onToggle;
  final VoidCallback? onOpen;

  /// A line under the title (the list it is in, in a smart list).
  final String? subtitle;
  final Widget? trailing;
  final String? readOnlyTooltip;

  @override
  Widget buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final texts = TomTexts(tomTodoUiScopeFor(TomScope.current));
    final done =
        item.status == TomTodoStatus.completed ||
        item.status == TomTodoStatus.waitingForRepeat;
    final chip = tomReminderChipText(texts, item, dueTime: dueTime);
    final at = tomScheduledMoment(item, dueTime: dueTime);
    final overdue = !done && at != null && at.isBefore(now);
    final marks = switch (item.priority) {
      TomTodoPriority.low => texts.text('reminderRow.lowMarksText.label'),
      TomTodoPriority.medium => texts.text('reminderRow.mediumMarksText.label'),
      TomTodoPriority.high => texts.text('reminderRow.highMarksText.label'),
      TomTodoPriority.critical => texts.text(
        'reminderRow.criticalMarksText.label',
      ),
      null => null,
    };
    Widget checkbox = TomCheckbox(
      key: ValueKey('tom-reminder-row-check-${item.id}'),
      tomId: 'reminderRow.doneCheckbox',
      value: done,
      shape: const CircleBorder(),
      onChanged: onToggle == null ? null : (_) => onToggle!(),
    );
    if (onToggle == null && readOnlyTooltip != null) {
      checkbox = Tooltip(message: readOnlyTooltip, child: checkbox);
    }
    return InkWell(
      key: ValueKey('tom-reminder-row-${item.id}'),
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            checkbox,
            const SizedBox(width: 4),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (marks != null) ...[
                          Text(
                            marks,
                            key: ValueKey('tom-reminder-row-marks-${item.id}'),
                            style: TextStyle(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: Text(
                            item.headline,
                            style: done
                                ? TextStyle(
                                    color: theme.disabledColor,
                                    decoration: TextDecoration.lineThrough,
                                  )
                                : null,
                          ),
                        ),
                        if (item.flag)
                          TomTooltip(
                            key: ValueKey('tom-reminder-row-flag-${item.id}'),
                            tomId: 'reminderRow.flagTooltip',
                            child: Icon(
                              Icons.flag,
                              size: 16,
                              color: theme.colorScheme.tertiary,
                            ),
                          ),
                      ],
                    ),
                    if (chip != null || item.repeat != null || subtitle != null)
                      Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (chip != null)
                            Text(
                              chip,
                              key: ValueKey('tom-reminder-row-chip-${item.id}'),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: overdue ? theme.colorScheme.error : null,
                              ),
                            ),
                          if (item.repeat != null)
                            TomTooltip(
                              key: ValueKey(
                                'tom-reminder-row-repeat-${item.id}',
                              ),
                              tomId: 'reminderRow.repeatTooltip',
                              child: const Icon(Icons.repeat, size: 14),
                            ),
                          if (subtitle != null)
                            Text(subtitle!, style: theme.textTheme.bodySmall),
                        ],
                      ),
                  ],
                ),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}
