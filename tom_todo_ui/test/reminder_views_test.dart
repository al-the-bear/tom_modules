/// 07_woneb7 — the reminder row, the reminder editor and the smart-list view
/// (webwork D8 §11.1–§11.3), their texts and their grades.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_todo_ui/tom_todo_ui.dart';

final _now = DateTime(2026, 12, 27, 10);

Future<void> _pump(WidgetTester tester, Widget Function() build) async {
  tester.view.physicalSize = const Size(1000, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(home: Scaffold(body: runInScopePath('tom_todo_ui', build))),
  );
  await tester.pumpAndSettle();
}

TomItem _reminder() => TomItem(
  id: 'r1',
  headline: 'Buy stamps',
  due: DateTime.utc(2026, 12, 26),
  priority: TomTodoPriority.high,
  repeat: TomTodoRepeat(rule: TomTodoRepeatRule.daily),
)..flag = true;

void main() {
  testWidgets('RV-1: the row shows the title, the overdue chip, the repeat '
      'icon, the flag and the marks; the checkbox toggles [1227]', (
    tester,
  ) async {
    var toggled = 0;
    await _pump(
      tester,
      () => TomReminderRow(
        item: _reminder(),
        now: _now,
        onToggle: () => toggled++,
      ),
    );
    expect(find.text('Buy stamps'), findsOneWidget);
    expect(find.text('2026-12-26'), findsOneWidget);
    expect(find.text('!!!'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('tom-reminder-row-flag-r1')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('tom-reminder-row-repeat-r1')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('tom-reminder-row-check-r1')));
    expect(toggled, 1);
  });

  testWidgets('RV-2: a reminder with a time shows the day and the time; a '
      'read-only home greys the checkbox [1227]', (tester) async {
    final item = TomItem(
      id: 'r2',
      headline: 'Call',
      reminders: [
        TomItemReminder(at: tomFormatMoment(DateTime(2026, 12, 28, 14, 30))),
      ],
    );
    await _pump(
      tester,
      () => TomReminderRow(item: item, now: _now, readOnlyTooltip: 'Read-only'),
    );
    expect(find.text('2026-12-28, 14:30'), findsOneWidget);
    expect(find.byTooltip('Read-only'), findsOneWidget);
  });

  testWidgets('RV-3: graded none, the row has no checkbox [1227]', (
    tester,
  ) async {
    await withAuthGrades(
      {'tom_todo_ui.reminderRow.doneCheckbox': TomAuthState.none},
      () async {
        await _pump(
          tester,
          () => TomReminderRow(item: _reminder(), now: _now, onToggle: () {}),
        );
        expect(find.byType(Checkbox), findsNothing);
        expect(find.text('Buy stamps'), findsOneWidget);
      },
    );
  });

  Future<List<TomItem?>> pumpEditor(
    WidgetTester tester,
    TomItem item, {
    bool readOnly = false,
  }) async {
    final answers = <TomItem?>[];
    await _pump(
      tester,
      () => TomReminderEditor(
        item: item,
        now: _now,
        readOnly: readOnly,
        onDone: answers.add,
      ),
    );
    return answers;
  }

  testWidgets('RV-4: the editor edits a copy — title, flag, repeat, a '
      'subtask, a link, a removed reminder — and answers it on Save [1227]', (
    tester,
  ) async {
    final item = TomItem(
      id: 'r3',
      headline: 'Water',
      due: DateTime.utc(2026, 12, 30),
      reminders: [
        TomItemReminder(at: tomFormatMoment(DateTime(2026, 12, 30, 8))),
      ],
    );
    final answers = await pumpEditor(tester, item);
    expect(find.text('2026-12-30, 08:00'), findsWidgets);
    await tester.enterText(
      find.byKey(const Key('tom-reminder-editor-title')),
      'Water the roses',
    );
    await tester.tap(find.byKey(const Key('tom-reminder-editor-flag')));
    await tester.pump();
    await tester.tap(
      find.byKey(const ValueKey('tom-reminder-editor-entry-0-remove')),
    );
    await tester.pump();
    await tester.enterText(
      find.byKey(const Key('tom-reminder-editor-subtask-field')),
      'Fill the can',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.enterText(
      find.byKey(const Key('tom-reminder-editor-link-field')),
      '#plan',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.tap(find.byKey(const Key('tom-reminder-editor-repeat')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Weekly').hitTestable().last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('tom-reminder-editor-save')),
    );
    await tester.tap(find.byKey(const Key('tom-reminder-editor-save')));
    final edited = answers.single!;
    expect(edited.headline, 'Water the roses');
    expect(edited.flag, isTrue);
    expect(edited.reminders, isEmpty);
    expect(edited.repeat?.rule, TomTodoRepeatRule.weekly);
    expect(edited.repeat?.weekdays, ['wed']);
    final subtask = (edited.container!.children.single as TomItemInline).item;
    expect(subtask.headline, 'Fill the can');
    expect(subtask.hasStoredType(TomItemType.reminder), isTrue);
    expect(edited.links.related.single.ref, '#plan');
    expect(item.headline, 'Water', reason: 'the original is left alone');
  });

  testWidgets('RV-5: read-only shows every field, changes nothing, has no '
      'Save; graded none, the flag is not offered [1227]', (tester) async {
    final answers = await pumpEditor(tester, _reminder(), readOnly: true);
    expect(find.byKey(const Key('tom-reminder-editor-save')), findsNothing);
    expect(
      find.byKey(const Key('tom-reminder-editor-subtask-field')),
      findsNothing,
    );
    await tester.tap(find.byKey(const Key('tom-reminder-editor-cancel')));
    expect(answers, [null]);

    await withAuthGrades(
      {'tom_todo_ui.reminderDetails.flagSwitch': TomAuthState.none},
      () async {
        await pumpEditor(tester, _reminder());
        expect(find.text('Flagged'), findsNothing);
      },
    );
  });

  testWidgets('RV-6: the smart-list view groups its rows, shows its filters '
      'as chips, adds, removes and clears them, and duplicates [1227]', (
    tester,
  ) async {
    var filters = const TomSmartListFilters(tags: ['errand']);
    var duplicated = 0;
    final toggled = <String>[];
    Widget build() => TomSmartListView(
      title: tomBuiltInSmartListTitle(TomBuiltInSmartList.scheduled),
      grouping: TomSmartListGrouping.day,
      now: _now,
      rows: [
        TomSmartListRow(
          key: 'a',
          item: TomItem(
            id: 'a',
            headline: 'A',
            due: DateTime.utc(2026, 12, 29),
          ),
          listLabel: 'Home',
        ),
        TomSmartListRow(
          key: 'b',
          item: TomItem(
            id: 'b',
            headline: 'B',
            due: DateTime.utc(2026, 12, 28),
          ),
          listLabel: 'Work',
          readOnly: true,
        ),
      ],
      filters: filters,
      onFiltersChanged: (f) => filters = f,
      filterOptions: const [TomSmartListChip('priorities', 'high')],
      onDuplicate: () => duplicated++,
      onToggle: (row) => toggled.add(row.key),
    );
    await _pump(tester, build);
    expect(find.text('Scheduled'), findsOneWidget);
    expect(find.text('2 items'), findsOneWidget);
    expect(find.text('Tag: errand'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('2026-12-28').first).dy,
      lessThan(tester.getTopLeft(find.text('2026-12-29').first).dy),
    );
    await tester.tap(find.byKey(const ValueKey('tom-reminder-row-check-a')));
    await tester.tap(find.byKey(const ValueKey('tom-reminder-row-check-b')));
    expect(toggled, ['a']);
    await tester.tap(find.byKey(const Key('tom-smart-list-add-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Priority: high'));
    await tester.pumpAndSettle();
    expect(filters.priorities, ['high']);
    await tester.tap(find.byKey(const Key('tom-smart-list-clear-filters')));
    expect(filters.isEmpty, isTrue);
    await tester.tap(find.byKey(const Key('tom-smart-list-duplicate')));
    expect(duplicated, 1);
  });

  testWidgets('RV-7: an empty list says so; graded none, Duplicate is not '
      'offered [1227]', (tester) async {
    await withAuthGrades(
      {'tom_todo_ui.smartList.duplicateIconButton': TomAuthState.none},
      () async {
        await _pump(
          tester,
          () => TomSmartListView(
            title: 'Due at work',
            rows: const [],
            now: _now,
            onDuplicate: () {},
          ),
        );
        expect(find.text('Nothing here.'), findsOneWidget);
        expect(find.byIcon(Icons.copy_all_outlined), findsNothing);
      },
    );
  });
}
