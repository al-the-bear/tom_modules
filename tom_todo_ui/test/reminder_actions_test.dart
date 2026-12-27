/// 07_woneb6 — the reminder actions' widgets (D8 §11.2): the snooze picker,
/// the open-subtasks question, the Complete / Snooze / Dismiss bar with a
/// read-only home's refusal, and their grades.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_todo_ui/tom_todo_ui.dart';

/// Pumps a button that opens [open] and keeps what it answered.
Future<List<Object?>> _host(
  WidgetTester tester,
  Future<Object?> Function(BuildContext context) open,
) async {
  final answers = <Object?>[];
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: runInScopePath(
          'tom_todo_ui',
          () => Builder(
            builder: (context) => TextButton(
              key: const Key('open'),
              onPressed: () async => answers.add(await open(context)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('open')));
  await tester.pumpAndSettle();
  return answers;
}

void main() {
  final now = DateTime(2026, 12, 27, 10, 30);

  testWidgets('RA-1: the snooze picker answers 5 minutes, 1 hour, tomorrow '
      'at the default time; Cancel nothing [1227]', (tester) async {
    for (final (key, expected) in [
      ('tom-reminder-snooze-5m', DateTime(2026, 12, 27, 10, 35)),
      ('tom-reminder-snooze-1h', DateTime(2026, 12, 27, 11, 30)),
      ('tom-reminder-snooze-tomorrow', DateTime(2026, 12, 28, 8, 15)),
    ]) {
      final answers = await _host(
        tester,
        (context) =>
            showTomSnoozeDialog(context, now: now, defaultTime: '08:15'),
      );
      expect(find.text('Tomorrow at 08:15'), findsOneWidget);
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
      expect(answers, [expected], reason: key);
    }
    final answers = await _host(
      tester,
      (context) => showTomSnoozeDialog(context, now: now),
    );
    await tester.tap(find.byKey(const Key('tom-reminder-snooze-cancel')));
    await tester.pumpAndSettle();
    expect(answers, [null]);
  });

  testWidgets('RA-2: completing a parent asks about its open subtasks '
      '[1227]', (tester) async {
    var answers = await _host(
      tester,
      (context) => showTomOpenSubtasksDialog(context, count: 2),
    );
    expect(
      find.text('It has 2 open subtasks. Complete them too?'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('tom-reminder-subtasks-complete')));
    await tester.pumpAndSettle();
    expect(answers, [true]);

    answers = await _host(
      tester,
      (context) => showTomOpenSubtasksDialog(context, count: 1),
    );
    expect(
      find.text('It has 1 open subtask. Complete it too?'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('tom-reminder-subtasks-leave')));
    await tester.pumpAndSettle();
    expect(answers, [false]);
  });

  Future<List<String>> pumpBar(WidgetTester tester, {String? reason}) async {
    final pressed = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: runInScopePath(
            'tom_todo_ui',
            () => TomReminderActionBar(
              onComplete: () => pressed.add('complete'),
              onSnooze: () => pressed.add('snooze'),
              onDismiss: () => pressed.add('dismiss'),
              readOnlyReason: reason,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return pressed;
  }

  testWidgets('RA-3: the bar; a read-only home refuses Complete and Snooze '
      'with the reason, Dismiss stays [1227]', (tester) async {
    var pressed = await pumpBar(tester);
    await tester.tap(find.byKey(const Key('tom-reminder-complete')));
    await tester.tap(find.byKey(const Key('tom-reminder-snooze')));
    await tester.tap(find.byKey(const Key('tom-reminder-dismiss')));
    expect(pressed, ['complete', 'snooze', 'dismiss']);

    pressed = await pumpBar(tester, reason: 'Its home is read-only.');
    await tester.tap(find.byKey(const Key('tom-reminder-complete')));
    await tester.tap(find.byKey(const Key('tom-reminder-snooze')));
    await tester.tap(find.byKey(const Key('tom-reminder-dismiss')));
    expect(pressed, ['dismiss']);
    expect(find.byTooltip('Its home is read-only.'), findsNWidgets(2));
    expect(
      runInScopePath('tom_todo_ui', tomReminderReadOnlyReason),
      contains('read-only'),
    );
  });

  testWidgets('RA-4: graded none, Snooze is not offered [1227]', (
    tester,
  ) async {
    await withAuthGrades(
      {'tom_todo_ui.reminders.snoozeButton': TomAuthState.none},
      () async {
        await pumpBar(tester);
        expect(find.text('Snooze'), findsNothing);
        expect(find.text('Complete'), findsOneWidget);
      },
    );
  });
}
