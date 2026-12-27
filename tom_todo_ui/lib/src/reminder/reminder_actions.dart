/// The reminder actions' widgets (D8 §11.2): Complete, Snooze and Dismiss
/// as a bar, the snooze picker (5 minutes, 1 hour, tomorrow, a time) and
/// the question a parent's completion asks about its open subtasks. The
/// edits themselves are `tom_todo_model`'s (`tomComplete`, `tomSnooze`,
/// `tomDismiss`); a host applies them to the item's home store.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import '../todo/todo_agent.dart' show tomTodoUiScopeFor;

/// The snooze steps the picker offers, as `tomSnoozeMoment` reads them.
const tomSnoozeSteps = ['5m', '1h', 'tomorrow'];

/// Why a reminder of an item in a read-only home is not completed or
/// snoozed (a locked KDBX, a read-only document): only Open is offered.
String tomReminderReadOnlyReason() {
  final texts = TomTexts(tomTodoUiScopeFor(TomScope.current));
  return texts.text('reminders.readOnlyText.label');
}

/// Asks when to snooze until: 5 minutes, 1 hour, tomorrow at
/// [defaultTime], or a time of the user's. Answers the moment, or null when
/// cancelled.
Future<DateTime?> showTomSnoozeDialog(
  BuildContext context, {
  required DateTime now,
  String defaultTime = tomDefaultReminderTime,
}) {
  final uiScope = tomTodoUiScopeFor(TomScope.current);
  return showDialog<DateTime>(
    context: context,
    builder: (dialogContext) => uiScope.runInScope(
      () => TomAlertDialog(
        key: const Key('tom-reminder-snooze-dialog'),
        tomId: 'reminders.snoozeDialog',
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TomTextButton(
              key: const Key('tom-reminder-snooze-5m'),
              tomId: 'reminders.snoozeFiveMinutesButton',
              onPressed: () => Navigator.pop(
                dialogContext,
                tomSnoozeMoment('5m', now, defaultTime: defaultTime),
              ),
            ),
            TomTextButton(
              key: const Key('tom-reminder-snooze-1h'),
              tomId: 'reminders.snoozeOneHourButton',
              onPressed: () => Navigator.pop(
                dialogContext,
                tomSnoozeMoment('1h', now, defaultTime: defaultTime),
              ),
            ),
            TomTextButton(
              key: const Key('tom-reminder-snooze-tomorrow'),
              tomId: 'reminders.snoozeTomorrowButton',
              params: {'time': tomReminderTime(defaultTime)},
              onPressed: () => Navigator.pop(
                dialogContext,
                tomSnoozeMoment('tomorrow', now, defaultTime: defaultTime),
              ),
            ),
            TomTextButton(
              key: const Key('tom-reminder-snooze-time'),
              tomId: 'reminders.snoozeTimeButton',
              onPressed: () async {
                final picked = await showTimePicker(
                  context: dialogContext,
                  initialTime: TimeOfDay.fromDateTime(
                    now.add(const Duration(hours: 1)),
                  ),
                );
                if (picked == null || !dialogContext.mounted) return;
                final hh = picked.hour.toString().padLeft(2, '0');
                final mm = picked.minute.toString().padLeft(2, '0');
                Navigator.pop(
                  dialogContext,
                  tomSnoozeMoment('$hh:$mm', now, defaultTime: defaultTime),
                );
              },
            ),
          ],
        ),
        actions: [
          TomTextButton(
            key: const Key('tom-reminder-snooze-cancel'),
            tomId: 'common.cancelButton',
            onPressed: () => Navigator.pop(dialogContext),
          ),
        ],
      ),
    ),
  );
}

/// Asks whether completing an item completes its [count] open subtasks too
/// (D8 §11.2). Answers true (complete them), false (leave them open) or
/// null (cancelled: nothing is completed).
Future<bool?> showTomOpenSubtasksDialog(
  BuildContext context, {
  required int count,
}) {
  final uiScope = tomTodoUiScopeFor(TomScope.current);
  return showDialog<bool>(
    context: context,
    builder: (dialogContext) => uiScope.runInScope(() {
      final texts = TomTexts(uiScope);
      return TomAlertDialog(
        key: const Key('tom-reminder-subtasks-dialog'),
        tomId: 'reminders.openSubtasksDialog',
        content: Text(
          texts.count(
            'reminders.openSubtasksMessage',
            count,
            params: {'count': count},
          ),
        ),
        actions: [
          TomTextButton(
            key: const Key('tom-reminder-subtasks-cancel'),
            tomId: 'common.cancelButton',
            onPressed: () => Navigator.pop(dialogContext),
          ),
          TomTextButton(
            key: const Key('tom-reminder-subtasks-leave'),
            tomId: 'reminders.leaveSubtasksButton',
            onPressed: () => Navigator.pop(dialogContext, false),
          ),
          TomFilledButton(
            key: const Key('tom-reminder-subtasks-complete'),
            tomId: 'reminders.completeSubtasksButton',
            onPressed: () => Navigator.pop(dialogContext, true),
          ),
        ],
      );
    }),
  );
}

/// Complete, Snooze and Dismiss for a ringing item. With [readOnlyReason]
/// (the item's home is read-only) Complete and Snooze are refused with the
/// reason as their tooltip; Dismiss stays.
class TomReminderActionBar extends TomStatelessWidget {
  TomReminderActionBar({
    super.key,
    required this.onComplete,
    required this.onSnooze,
    required this.onDismiss,
    this.readOnlyReason,
  });

  final VoidCallback onComplete;
  final VoidCallback onSnooze;
  final VoidCallback onDismiss;
  final String? readOnlyReason;

  @override
  Widget buildContent(BuildContext context) {
    final refused = readOnlyReason;
    Widget refusing(Widget button) =>
        refused == null ? button : Tooltip(message: refused, child: button);
    return Wrap(
      spacing: 4,
      children: [
        refusing(
          TomTextButton(
            key: const Key('tom-reminder-complete'),
            tomId: 'reminders.completeButton',
            onPressed: refused == null ? onComplete : null,
          ),
        ),
        refusing(
          TomTextButton(
            key: const Key('tom-reminder-snooze'),
            tomId: 'reminders.snoozeButton',
            onPressed: refused == null ? onSnooze : null,
          ),
        ),
        TomTextButton(
          key: const Key('tom-reminder-dismiss'),
          tomId: 'reminders.dismissButton',
          onPressed: onDismiss,
        ),
      ],
    );
  }
}
