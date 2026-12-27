/// 07_woneb8 — the journal view and the entry editor (webwork D8 §11.4):
/// entries by day with their first lines, date and other journals; paging;
/// quick add; a migrated entry read-only with its three actions; an entry
/// not loaded; the grades.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_todo_ui/tom_todo_ui.dart';

Future<void> _pump(WidgetTester tester, Widget Function() build) async {
  tester.view.physicalSize = const Size(1000, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(home: Scaffold(body: runInScopePath('tom_todo_ui', build))),
  );
  await tester.pumpAndSettle();
}

TomJournalRow _row(
  String id,
  DateTime date, {
  String? text,
  List<String> others = const [],
  bool notLoaded = false,
  TomItem? item,
}) => TomJournalRow(
  key: id,
  item:
      item ??
      tomNewJournalEntry(
        id: id,
        headline: 'Entry $id',
        description: text,
        journalRef: '#diary',
        at: date,
      ),
  date: date,
  otherJournals: others,
  notLoaded: notLoaded,
);

void main() {
  test('JV-0: the excerpt is the first lines as plain text [1227]', () {
    expect(
      tomJournalExcerpt('# Walk\n\n- *cold* and [bright](#x)\nthird\nfourth'),
      'Walk\ncold and bright',
    );
    expect(tomJournalExcerpt(null), '');
  });

  testWidgets('JV-1: entries grouped by day with their first lines, time '
      'and other journals [1227]', (tester) async {
    await _pump(
      tester,
      () => TomJournalView(
        title: 'Diary',
        description: 'Every day.',
        rows: [
          _row(
            'b',
            DateTime(2026, 12, 27, 21, 5),
            text: 'Long day.\nGood though.\nThird line.',
            others: ['Travel'],
          ),
          _row('a', DateTime(2026, 12, 26, 8)),
        ],
      ),
    );
    expect(find.text('Diary'), findsOneWidget);
    expect(find.text('Every day.'), findsOneWidget);
    expect(find.text('2 entries'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('2026-12-27')).dy,
      lessThan(tester.getTopLeft(find.text('2026-12-26')).dy),
    );
    expect(find.text('Long day.\nGood though.'), findsOneWidget);
    expect(find.text('21:05 · also in Travel'), findsOneWidget);
  });

  testWidgets('JV-2: a long journal is paged: Show more draws the next page '
      '[1227]', (tester) async {
    final rows = [
      for (var i = 0; i < 7; i++) _row('e$i', DateTime(2026, 12, 27 - i, 9)),
    ];
    await _pump(
      tester,
      () => TomJournalView(title: 'Diary', rows: rows, pageSize: 3),
    );
    expect(find.byKey(const ValueKey('tom-journal-entry-e2')), findsOneWidget);
    expect(find.byKey(const ValueKey('tom-journal-entry-e3')), findsNothing);
    expect(find.text('Show 4 more'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tom-journal-show-more')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tom-journal-entry-e5')), findsOneWidget);
    expect(find.text('Show 1 more'), findsOneWidget);
  });

  testWidgets('JV-3: quick add takes a title and a text in one go [1227]', (
    tester,
  ) async {
    final added = <(String, String)>[];
    await _pump(
      tester,
      () => TomJournalView(
        title: 'Diary',
        rows: const [],
        onQuickAdd: (title, text) => added.add((title, text)),
      ),
    );
    expect(find.text('No entries yet.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tom-journal-new-entry')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('tom-journal-quick-title')),
      'Rain',
    );
    await tester.enterText(
      find.byKey(const Key('tom-journal-quick-text')),
      'All day, **loud**.',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('tom-journal-quick-add')));
    await tester.pumpAndSettle();
    expect(added, [('Rain', 'All day, **loud**.')]);
    expect(find.byKey(const Key('tom-journal-quick-title')), findsNothing);
  });

  testWidgets('JV-4: an entry\'s menu moves it to todo, edits it as todo, '
      'removes it; a tap opens it [1227]', (tester) async {
    final acts = <String>[];
    await _pump(
      tester,
      () => TomJournalView(
        title: 'Diary',
        rows: [_row('a', DateTime(2026, 12, 27, 9))],
        onOpen: (r) => acts.add('open ${r.key}'),
        onMoveToTodo: (r) => acts.add('todo ${r.key}'),
        onEditAsTodo: (r) => acts.add('fields ${r.key}'),
        onRemove: (r) => acts.add('remove ${r.key}'),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('tom-journal-entry-a')));
    for (final key in [
      'tom-journal-move-to-todo-a',
      'tom-journal-edit-as-todo-a',
      'tom-journal-remove-menu-a',
    ]) {
      await tester.tap(find.byKey(const ValueKey('tom-journal-menu-a')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }
    expect(acts, ['open a', 'todo a', 'fields a', 'remove a']);
  });

  testWidgets('JV-5: a migrated entry is read-only with "Migrated to todo", '
      'its status and its three actions; an entry not loaded offers Open '
      '[1227]', (tester) async {
    final migrated = tomNewJournalEntry(
      id: 'm',
      headline: 'Fix the gate',
      journalRef: '#diary',
      at: DateTime(2026, 12, 27, 9),
    );
    tomMoveEntryToTodo(migrated);
    migrated.status = TomTodoStatus.inProgress;
    final acts = <String>[];
    await _pump(
      tester,
      () => TomJournalView(
        title: 'Diary',
        rows: [
          _row('m', DateTime(2026, 12, 27, 9), item: migrated),
          _row('n', DateTime(2026, 12, 26, 9), notLoaded: true),
        ],
        onOpen: (r) => acts.add('open ${r.key}'),
        onRemove: (r) => acts.add('remove ${r.key}'),
        onOpenAsTodo: (r) => acts.add('as todo ${r.key}'),
        onOpenInTodoView: (r) => acts.add('todos ${r.key}'),
        onOpenDocument: (r) => acts.add('document ${r.key}'),
      ),
    );
    expect(find.text('Migrated to todo · in-progress'), findsOneWidget);
    expect(find.byKey(const ValueKey('tom-journal-menu-m')), findsNothing);
    await tester.tap(find.text('Fix the gate'));
    await tester.tap(find.byKey(const ValueKey('tom-journal-remove-m')));
    await tester.tap(find.byKey(const ValueKey('tom-journal-open-as-todo-m')));
    await tester.tap(find.byKey(const ValueKey('tom-journal-open-in-todos-m')));
    expect(find.text('Not loaded'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tom-journal-open-document-n')));
    expect(acts, ['remove m', 'as todo m', 'todos m', 'document n']);
  });

  testWidgets('JV-6: the entry editor edits the title, the Markdown text and '
      'the date [1227]', (tester) async {
    final answers = <TomJournalEntryEdit?>[];
    final key = GlobalKey<State<TomJournalEntryEditor>>();
    await _pump(
      tester,
      () => TomJournalEntryEditor(
        key: key,
        item: tomNewJournalEntry(
          id: 'a',
          headline: 'Walk',
          description: 'Cold.',
          journalRef: '#diary',
          at: DateTime(2026, 12, 27, 9),
        ),
        date: DateTime(2026, 12, 27, 9),
        onDone: answers.add,
      ),
    );
    expect(find.text('2026-12-27, 09:00'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('tom-journal-entry-title')),
      'Long walk',
    );
    await tester.enterText(
      find.byKey(const Key('tom-journal-entry-text')),
      '# Cold\nand bright',
    );
    (key.currentState as dynamic).setDate(DateTime(2026, 12, 26, 18, 30));
    await tester.pump();
    await tester.tap(find.byKey(const Key('tom-journal-entry-save')));
    final edit = answers.single!;
    expect(edit.headline, 'Long walk');
    expect(edit.text, '# Cold\nand bright');
    expect(edit.date, DateTime(2026, 12, 26, 18, 30));
  });

  testWidgets('JV-7: graded none, quick add and the entry menu are not '
      'offered [1227]', (tester) async {
    await withAuthGrades(
      {
        'tom_todo_ui.journal.newEntryIconButton': TomAuthState.none,
        'tom_todo_ui.journal.entryOptionsSelect': TomAuthState.none,
      },
      () async {
        await _pump(
          tester,
          () => TomJournalView(
            title: 'Diary',
            rows: [_row('a', DateTime(2026, 12, 27, 9))],
            onQuickAdd: (_, _) {},
            onRemove: (_) {},
          ),
        );
        expect(find.byIcon(Icons.edit_note), findsNothing);
        expect(find.byIcon(Icons.more_vert), findsNothing);
      },
    );
  });
}
