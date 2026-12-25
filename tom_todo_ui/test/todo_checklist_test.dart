/// The checklist over a plain list of items: one edit per act, the open row,
/// Enter inserts, the done group, delete with what names a todo, the
/// transfer hooks, the read grade, and the copy row.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_todo_ui/tom_todo_ui.dart';

/// A host: the items in memory, each edit applied and its label kept.
class Host extends StatefulWidget {
  const Host({
    super.key,
    required this.items,
    this.readOnly = false,
    this.referrers = const {},
    this.transfer,
    this.scope = 'tom_todo_ui',
  });

  final List<TomItem> items;
  final bool readOnly;
  final Map<String, List<TomTodoReferrer>> referrers;
  final TomTodoChecklistTransfer? transfer;
  final String scope;

  @override
  State<Host> createState() => HostState();
}

class HostState extends State<Host> {
  final labels = <String>[];
  final edits = <TomChecklistEdit>[];
  var ids = 0;

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      body: runInScopePath(
        widget.scope,
        () => TomTodoChecklist(
          items: widget.items,
          readOnly: widget.readOnly,
          author: 'alice',
          newItemId: () => 'new-${ids++}',
          referrersOf: (id) => widget.referrers[id] ?? const [],
          transfer: widget.transfer,
          onEdit: (edit) => setState(() {
            labels.add(edit.label);
            edits.add(edit);
            edit.applyTo(widget.items);
          }),
        ),
      ),
    ),
  );
}

List<TomItem> items() => [
  TomItem(id: 'a', headline: 'Milk'),
  TomItem(id: 'b', headline: 'Bread', status: TomTodoStatus.completed),
  TomItem(id: 'c', headline: 'Eggs'),
];

Future<HostState> pump(
  WidgetTester tester, {
  List<TomItem>? list,
  bool readOnly = false,
  Map<String, List<TomTodoReferrer>> referrers = const {},
  TomTodoChecklistTransfer? transfer,
  String scope = 'tom_todo_ui',
}) async {
  await tester.pumpWidget(
    Host(
      items: list ?? items(),
      readOnly: readOnly,
      referrers: referrers,
      transfer: transfer,
      scope: scope,
    ),
  );
  return tester.state<HostState>(find.byType(Host));
}

Finder title(String text) => find.widgetWithText(TextField, text);

/// A transfer that records what it was asked.
class RecordingTransfer implements TomTodoChecklistTransfer {
  final calls = <String>[];
  VoidCallback? lastMovedOut;

  @override
  Future<void> copy(List<String> ids) async => calls.add('copy $ids');

  @override
  Future<void> cut(List<String> ids) async => calls.add('cut $ids');

  @override
  Future<void> paste({String? after}) async => calls.add('paste $after');

  @override
  Widget dragHandle({
    required List<String> ids,
    required String label,
    required VoidCallback movedOut,
  }) {
    lastMovedOut = movedOut;
    return Text('drag $label', key: Key('drag-${ids.join(',')}'));
  }

  @override
  Widget dropZone({required Widget child, required String? Function() after}) =>
      KeyedSubtree(key: const Key('drop-zone'), child: child);
}

void main() {
  testWidgets('shows the count, the rows and the header in words', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('1 of 3 done'), findsOneWidget);
    expect(title('Milk'), findsOneWidget);
    expect(find.text('Hide done'), findsOneWidget);
    expect(find.byTooltip('Add todo'), findsOneWidget);
  });

  testWidgets('ticking a box is one status change, completed by the author', (
    tester,
  ) async {
    final host = await pump(tester);
    await tester.tap(find.byType(Checkbox).first);
    await tester.pump();
    expect(host.labels, ['Complete todo']);
    final edit = host.edits.single as TomChecklistStatusChange;
    expect(edit.status, TomTodoStatus.completed);
    expect(host.widget.items.first.isDone, isTrue);
    expect(host.widget.items.first.completedBy, 'alice');
    await tester.tap(find.byType(Checkbox).first);
    await tester.pump();
    expect(host.labels.last, 'Reopen todo');
    expect(host.widget.items.first.isDone, isFalse);
  });

  testWidgets('Add opens a row that is written only with a title, and Enter '
      'opens the next', (tester) async {
    final host = await pump(tester);
    await tester.tap(find.byTooltip('Add todo'));
    await tester.pumpAndSettle();
    expect(host.edits, isEmpty, reason: 'an empty open row is not a todo');
    await tester.enterText(find.byType(TextField).last, 'Butter');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(host.labels, ['Add todo']);
    final insert = host.edits.single as TomChecklistInsert;
    expect(insert.after, 'c');
    expect(host.widget.items.last.headline, 'Butter');
    expect(host.widget.items.last.author, 'alice');
    // Enter opened the next row below; leaving it empty writes nothing.
    expect(find.byType(TextField), findsNWidgets(5));
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(host.labels, ['Add todo']);
    expect(find.byType(TextField), findsNWidgets(4));
  });

  testWidgets('ticking the open row after typing writes it, then completes '
      'it — two edits in one frame', (tester) async {
    final host = await pump(tester);
    await tester.tap(find.byTooltip('Add todo'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Butter');
    await tester.tap(find.byType(Checkbox).last);
    await tester.pumpAndSettle();
    expect(host.labels, ['Add todo', 'Complete todo']);
    expect(host.widget.items.last.headline, 'Butter');
    expect(host.widget.items.last.isDone, isTrue);
  });

  testWidgets(
    'an edited title is one retitle; an emptied one removes the row',
    (tester) async {
      final host = await pump(tester);
      await tester.enterText(title('Milk'), 'Oat milk');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(host.labels.first, 'Edit todo');
      expect(host.widget.items.first.headline, 'Oat milk');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();

      await tester.enterText(title('Eggs'), '');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(host.labels.last, 'Remove todo');
      expect(host.widget.items.map((i) => i.id), ['a', 'b']);
    },
  );

  testWidgets('Backspace in an empty title deletes the row', (tester) async {
    final host = await pump(tester);
    await tester.enterText(title('Eggs'), '');
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.pumpAndSettle();
    expect(host.labels, contains('Delete todo'));
    expect(host.widget.items.map((i) => i.id), ['a', 'b']);
  });

  testWidgets('the done group hides and shows completed todos, writing '
      'nothing', (tester) async {
    final host = await pump(tester);
    await tester.tap(find.text('Hide done'));
    await tester.pump();
    expect(title('Bread'), findsNothing);
    expect(find.text('Show done'), findsOneWidget);
    await tester.tap(find.text('Show done'));
    await tester.pump();
    expect(title('Bread'), findsOneWidget);
    expect(host.edits, isEmpty);
  });

  testWidgets('deleting a todo something names asks first, listing them', (
    tester,
  ) async {
    final host = await pump(
      tester,
      referrers: {
        'a': const [TomTodoReferrer('"Bake" depends on it')],
      },
    );
    await tester.tap(find.byType(PopupMenuButton<void>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tom-todo-delete')));
    await tester.pumpAndSettle();
    expect(find.text('Delete todo?'), findsOneWidget);
    expect(find.text('“Milk” is named elsewhere:'), findsOneWidget);
    expect(find.text('• "Bake" depends on it'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(host.edits, isEmpty);

    await tester.tap(find.byType(PopupMenuButton<void>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tom-todo-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tom-todo-delete-confirm')));
    await tester.pumpAndSettle();
    expect(host.labels, ['Delete todo']);
    expect(host.widget.items.map((i) => i.id), ['b', 'c']);
  });

  testWidgets('a reorder edit moves by id and lands last when its target is '
      'gone', (tester) async {
    final list = items();
    const TomChecklistReorder('x', id: 'a', before: 'c').applyTo(list);
    expect(list.map((i) => i.id), ['b', 'a', 'c']);
    const TomChecklistReorder('x', id: 'b', before: 'gone').applyTo(list);
    expect(list.map((i) => i.id), ['a', 'c', 'b']);
    const TomChecklistInsert('x', todos: [], after: null).applyTo(list);
    expect(list, hasLength(3));
  });

  testWidgets('selecting, cut, copy, paste and drag go through the transfer', (
    tester,
  ) async {
    final transfer = RecordingTransfer();
    final host = await pump(tester, transfer: transfer);
    expect(find.byKey(const Key('drop-zone')), findsOneWidget);
    expect(find.text('drag Milk'), findsOneWidget);

    await tester.tap(find.byTooltip('Select todos'));
    await tester.pump();
    expect(find.text('0 selected'), findsOneWidget);
    await tester.tap(find.byKey(const Key('todo-select-a')));
    await tester.pump();
    expect(find.text('1 selected'), findsOneWidget);
    await tester.tap(find.byTooltip('Copy the selected todos'));
    await tester.pump();
    await tester.tap(find.byTooltip('Cut the selected todos'));
    await tester.pumpAndSettle();
    expect(transfer.calls.take(2), ['copy [a]', 'cut [a]']);
    expect(host.labels, ['Cut todo']);
    expect(host.widget.items.map((i) => i.id), ['b', 'c']);

    await tester.tap(find.byTooltip('Paste todos'));
    await tester.pump();
    expect(transfer.calls.last, startsWith('paste'));

    transfer.lastMovedOut!();
    await tester.pump();
    expect(host.labels.last, 'Move todo out');
  });

  testWidgets('read-only shows the todos and offers no edit', (tester) async {
    final host = await pump(tester, readOnly: true);
    expect(find.text('Milk'), findsOneWidget);
    expect(find.byTooltip('Add todo'), findsNothing);
    await tester.tap(find.byType(Checkbox).first);
    await tester.pump();
    expect(host.edits, isEmpty);
  });

  group('grades', () {
    testWidgets('read: the list is shown and nothing is edited', (
      tester,
    ) async {
      await withAuthGrades(
        {'tom_todo_ui.checklist.todoListView': TomAuthState.read},
        () async {
          final host = await pump(tester);
          expect(find.text('Milk'), findsOneWidget);
          expect(find.byTooltip('Add todo'), findsNothing);
          await tester.tap(find.byType(Checkbox).first);
          await tester.pump();
          expect(host.edits, isEmpty);
        },
      );
    });

    testWidgets('none: the list is not built', (tester) async {
      await withAuthGrades(
        {'tom_todo_ui.checklist.todoListView': TomAuthState.none},
        () async {
          await pump(tester);
          expect(title('Milk'), findsNothing);
        },
      );
    });

    testWidgets('disabled: Add is shown inactive', (tester) async {
      await withAuthGrades(
        {'tom_todo_ui.checklist.addIconButton': TomAuthState.disabled},
        () async {
          final host = await pump(tester);
          await tester.tap(find.byTooltip('Add todo'));
          await tester.pumpAndSettle();
          expect(find.byType(TextField), findsNWidgets(3));
          expect(host.edits, isEmpty);
        },
      );
    });
  });

  testWidgets('mounted under a nested scope, it names no package in its ids', (
    tester,
  ) async {
    PackageTexts.load('tom_todo_ui').install('app.todos');
    await pump(tester, scope: 'app.todos');
    expect(find.text('1 of 3 done'), findsOneWidget);
    expect(find.byTooltip('Add todo'), findsOneWidget);
  });

  testWidgets('the copy row reports an edited copy and leaves its todo', (
    tester,
  ) async {
    final todo = TomItem(id: 'a', headline: 'Milk');
    TomItem? reported;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TomTodoCopyRow(item: todo, onChanged: (t) => reported = t),
        ),
      ),
    );
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    expect(reported!.isDone, isTrue);
    expect(todo.isDone, isFalse);
    reported = null;
    await tester.enterText(find.byType(TextField), '');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    expect(reported, isNull, reason: 'an emptied title is not a delete');
  });
}
