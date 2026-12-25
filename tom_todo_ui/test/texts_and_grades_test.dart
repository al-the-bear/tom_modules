/// The todo row, its badges, the details editor, the todo-file editor and the
/// aggregate view in their words and grades (the workspace guidelines
/// `i18n.md` and `ui_authorization.md`).
///
/// Each is constructed under `tom_todo_ui`'s scope, as the applications
/// mount it, and reads its words from `lib/resources/tom_todo_ui_en.json`
/// there; its controls are graded by the elements
/// `lib/resources/tom_todo_ui_auth.json` declares. One test mounts the row
/// and the details editor under a nested scope.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_file_editors/tom_file_editors.dart';
import 'package:tom_file_session/tom_file_session.dart';
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_todo_ui/tom_todo_ui.dart';

const _scope = 'tom_todo_ui';

const String _todoFile = '''quest: garden
references:
  - path: plan.md
todos:
  - id: gx1_ajka-plant
    title: Plant the beds
    description: Tomatoes south.
    status: not-started
  - id: gx3_ajka-harvest
    title: Harvest
    description: In autumn.
    status: completed
    completed_date: "2026-10-01"
''';

// ── the row ────────────────────────────────────────────────────────────────

TomItem _rich() => TomItem(
  id: 'p1',
  headline: 'Plan',
  description: 'More to read.',
  status: TomTodoStatus.blocked,
  priority: TomTodoPriority.high,
  blockedBy: ['legal'],
  dependencies: ['budget', 'venue'],
);

final List<String> _toggles = [];
final List<String> _acts = [];

Future<void> _row(
  WidgetTester tester, {
  String scope = _scope,
  TomItem? item,
  bool? selected,
}) async {
  final todo = item ?? _rich();
  final controller = TextEditingController(text: todo.headline);
  final focus = FocusNode();
  addTearDown(controller.dispose);
  addTearDown(focus.dispose);
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      home: Scaffold(
        body: SizedBox(
          width: 900,
          child: runInScopePath(
            scope,
            () => TomTodoRow(
              item: todo,
              readOnly: false,
              controller: controller,
              focusNode: focus,
              onToggleDone: () => _toggles.add(todo.id),
              onCommitTitle: (_) {},
              onDetails: () => _acts.add('details'),
              onPromote: () => _acts.add('promote'),
              onArchive: () => _acts.add('archive'),
              onDelete: () => _acts.add('delete'),
              onCut: () => _acts.add('cut'),
              onCopy: () => _acts.add('copy'),
              selected: selected,
              onSelectedChanged: (_) {},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openMenu(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Todo options'));
  await tester.pumpAndSettle();
}

// ── the details editor ─────────────────────────────────────────────────────

TomItem? _saved;

Future<void> _details(
  WidgetTester tester, {
  String scope = _scope,
  TomItem? todo,
}) async {
  tester.view.physicalSize = const Size(900, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final uiScope = runInScopePath(scope, () => TomScope.current);
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => _saved = await showTomTodoDetails(
            context,
            todo: todo ?? TomItem(id: 'd1', headline: 'Draft'),
            candidates: const [],
            scope: uiScope,
          ),
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

// ── the todo-file editor ───────────────────────────────────────────────────

class _Aggregate implements TomTodoAggregateSource {
  _Aggregate(this.tree);

  @override
  final TomFileSystem tree;

  @override
  bool get includeSiblings => true;

  @override
  void openTodo(String path, String id) {}
}

class _Host implements TomTodoFileEditorHost {
  _Host(this.session);

  @override
  final ForgeFileSession session;

  @override
  String get name => session.path.split('/').last;

  @override
  String get filePath => session.path;

  @override
  late final TomSchemaCache schemas = TomSchemaCache(read: (_) async => null);

  @override
  late final TomTodoFileValidator validator = TomTodoFileValidator(
    schemas: schemas,
  );

  @override
  late final TomTodoRelocator relocator = TomTodoRelocator(clock: clock);

  @override
  DateTime Function() get clock =>
      () => DateTime.utc(2026, 11, 4, 10);

  @override
  String? author() => 'tester';

  @override
  String? takeSelection() => null;

  @override
  Future<bool> save(BuildContext context) async =>
      await session.save() != ForgeFileSaveOutcome.conflict;

  @override
  TomTodoAggregateSource? get aggregate => null;

  @override
  TomTodoFileTransfer? get transfer => null;

  @override
  Widget Function(BuildContext, TomTodoFileController)? get board => null;

  @override
  Future<void> undo(BuildContext context) => session.undo();

  @override
  Future<void> redo(BuildContext context) => session.redo();

  @override
  void notice(BuildContext context, String message, {required String kind}) {}

  @override
  Future<void> copyProtected(String value) async {}
}

late TomMemoryFileSystem _fs;

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
}

Future<_Host> _fileEditor(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final session = ForgeFileSession(
    fileSystem: _fs,
    path: 'quest/todos.garden.todo.yaml',
  );
  await tester.runAsync(session.load);
  addTearDown(session.dispose);
  final host = _Host(session);
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      home: Scaffold(
        body: runInScopePath(_scope, () => TomTodoFileEditor(host: host)),
      ),
    ),
  );
  await _settle(tester);
  return host;
}

Future<void> _aggregate(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      home: Scaffold(
        body: runInScopePath(
          _scope,
          () => TomTodoAggregateView(source: _Aggregate(_fs)),
        ),
      ),
    ),
  );
  await _settle(tester);
}

void main() {
  setUp(() {
    _toggles.clear();
    _acts.clear();
    _saved = null;
    _fs = TomMemoryFileSystem(
      root: Uri.directory('/work/'),
      seed: {'/work/quest/todos.garden.todo.yaml': _todoFile},
    );
  });

  group('the row', () {
    testWidgets('words: the menu, the selection and the badges come from '
        'the resource file', (tester) async {
      await _row(tester, selected: false);
      expect(find.byTooltip('Select'), findsOneWidget);
      expect(find.text('blocked'), findsOneWidget);
      expect(find.text('high'), findsOneWidget);
      expect(find.text('notes'), findsOneWidget);
      expect(
        tester
            .widget<Tooltip>(find.byKey(const Key('tom-todo-has-blockers-p1')))
            .message,
        'Blocked by 1 todo',
      );
      expect(
        tester
            .widget<Tooltip>(
              find.byKey(const Key('tom-todo-has-dependencies-p1')),
            )
            .message,
        'Depends on 2 todos',
      );
      expect(find.byTooltip('Has a description or notes'), findsOneWidget);
      await _openMenu(tester);
      for (final label in [
        'Details…',
        'Promote to section…',
        'Cut',
        'Copy',
        'Archive todo',
        'Delete todo',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
    });

    testWidgets('an empty title shows the field\'s label as its hint', (
      tester,
    ) async {
      await _row(
        tester,
        item: TomItem(id: 'e', headline: ''),
      );
      expect(find.text('Todo'), findsOneWidget);
    });

    testWidgets('a menu entry graded none is left out', (tester) async {
      await withAuthGrades(
        {'$_scope.row.deleteMenuItem': TomAuthState.none},
        () async {
          await _row(tester);
          await _openMenu(tester);
          expect(find.text('Delete todo'), findsNothing);
          expect(find.text('Archive todo'), findsOneWidget);
        },
      );
    });

    testWidgets('a menu entry graded disabled is greyed out and says why', (
      tester,
    ) async {
      await withAuthGrades(
        {'$_scope.row.cutMenuItem': TomAuthState.disabled},
        () async {
          await _row(tester);
          await _openMenu(tester);
          final cut = tester.widget<PopupMenuItem<void>>(
            find.byKey(const Key('tom-todo-row-cut')),
          );
          expect(cut.enabled, isFalse);
          expect(
            find.descendant(
              of: find.byKey(const Key('tom-todo-row-cut')),
              matching: find.byTooltip('Not permitted'),
            ),
            findsOneWidget,
          );
          await tester.tap(find.text('Copy'));
          await tester.pumpAndSettle();
          expect(_acts, ['copy']);
        },
      );
    });

    testWidgets('the checkbox graded disabled toggles nothing', (tester) async {
      await withAuthGrades(
        {'$_scope.row.doneCheckbox': TomAuthState.disabled},
        () async {
          await _row(tester);
          await tester.tap(
            find.byKey(const Key('todo-done-p1')),
            warnIfMissed: false,
          );
          expect(_toggles, isEmpty);
          expect(
            tester
                .widget<Checkbox>(
                  find.descendant(
                    of: find.byKey(const Key('todo-done-p1')),
                    matching: find.byType(Checkbox),
                  ),
                )
                .onChanged,
            isNull,
          );
        },
      );
      await _row(tester);
      await tester.tap(find.byKey(const Key('todo-done-p1')));
      expect(_toggles, ['p1']);
    });
  });

  group('the details editor', () {
    testWidgets('words: its heading, fields, record and buttons come from '
        'the resource file', (tester) async {
      await _details(tester);
      for (final label in [
        'Todo details',
        'Title',
        'Status',
        'Priority',
        'No due date',
        'Estimate',
        '👤 Yours to do',
        'Tags',
        'Description',
        'Depends on',
        'Blocked by',
        'Blocked until a release',
        'Decisions',
        'Add decision',
        'Notes',
        'Scope',
        'References (0)',
        'Author: —',
        'Cancel',
        'Save',
      ]) {
        expect(find.text(label), findsWidgets, reason: label);
      }
    });

    testWidgets('the validation messages are entries', (tester) async {
      await _details(tester);
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('tom-todo-details-estimate')),
          matching: find.byType(TextField),
        ),
        'two hours',
      );
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('tom-todo-details-blocked-until')),
          matching: find.byType(TextField),
        ),
        'soon',
      );
      await tester.pumpAndSettle();
      expect(
        find.text('An ISO-8601 duration, such as PT2H, PT30M or P1D'),
        findsOneWidget,
      );
      expect(
        find.text(
          '"soon" — one condition per line, like "tom_basics >= 1.2.0"',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a field graded none is left out', (tester) async {
      await withAuthGrades(
        {'$_scope.details.notesField': TomAuthState.none},
        () async {
          await _details(tester);
          expect(find.text('Notes'), findsNothing);
          expect(find.text('Description'), findsOneWidget);
        },
      );
    });

    testWidgets('Save graded disabled returns nothing', (tester) async {
      await withAuthGrades(
        {'$_scope.details.saveButton': TomAuthState.disabled},
        () async {
          await _details(tester);
          await tester.tap(find.text('Save'), warnIfMissed: false);
          await tester.pumpAndSettle();
          expect(find.text('Todo details'), findsOneWidget);
          expect(_saved, isNull);
        },
      );
    });
  });

  group('the todo-file editor', () {
    testWidgets('words: its views, toolbar, header and filters come from '
        'the resource file', (tester) async {
      await _fileEditor(tester);
      for (final label in [
        'List',
        'Source',
        'Add todo',
        'Valid',
        'Quest',
        'Author',
        'Created',
        'Updated',
        '1 references',
        'Any status',
        'Hide done',
        '2 of 2',
      ]) {
        expect(find.text(label), findsWidgets, reason: label);
      }
      expect(find.text('Filter by id, title, tag'), findsOneWidget);
    });

    testWidgets('its dialogs are worded from the resource file', (
      tester,
    ) async {
      await _fileEditor(tester);
      await tester.tap(find.text('1 references'));
      await tester.pumpAndSettle();
      for (final label in [
        'Scope and references',
        'Projects (comma-separated)',
        'Files, one per line',
        'References, one per line',
        'Apply',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add todo'));
      await _settle(tester);
      for (final label in ['Base id', 'Title', 'Description', 'Add']) {
        expect(find.text(label), findsWidgets, reason: label);
      }
      expect(
        find.text('Letters and digits; the date code is added'),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Todo options').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Archive todo'));
      await tester.pumpAndSettle();
      expect(find.text('Archive `gx3_ajka-harvest`?'), findsOneWidget);
      expect(
        find.textContaining('The todo moves to todos-archived.garden'),
        findsOneWidget,
      );
      expect(find.text('Archive'), findsOneWidget);
    });

    testWidgets('Add todo graded none is not built', (tester) async {
      await withAuthGrades(
        {'$_scope.todoFile.addTodoButton': TomAuthState.none},
        () async {
          await _fileEditor(tester);
          expect(find.text('Add todo'), findsNothing);
          expect(find.text('List'), findsOneWidget);
        },
      );
    });

    testWidgets('the header button graded disabled opens nothing', (
      tester,
    ) async {
      await withAuthGrades(
        {'$_scope.todoFile.header.scopeButton': TomAuthState.disabled},
        () async {
          await _fileEditor(tester);
          await tester.tap(find.text('1 references'), warnIfMissed: false);
          await tester.pumpAndSettle();
          expect(find.text('Scope and references'), findsNothing);
        },
      );
    });
  });

  group('the aggregate view', () {
    testWidgets('words: its filters and count come from the resource file', (
      tester,
    ) async {
      await _aggregate(tester);
      for (final label in [
        'Any status',
        'Any priority',
        'Any quest',
        'Any file',
        'Blocked',
        'Decision needed',
        'Hide done',
        'Tag',
        '1 of 2 todos',
      ]) {
        expect(find.text(label), findsWidgets, reason: label);
      }
      expect(find.byTooltip('Scan again'), findsOneWidget);
      expect(find.byTooltip('not-started'), findsOneWidget);
    });

    testWidgets('a filter graded none is not built', (tester) async {
      await withAuthGrades(
        {'$_scope.aggregate.blockedChip': TomAuthState.none},
        () async {
          await _aggregate(tester);
          expect(find.text('Blocked'), findsNothing);
          expect(find.text('Decision needed'), findsOneWidget);
        },
      );
    });
  });

  testWidgets('mounted under a nested scope, the row and the details editor '
      'name no package in their ids', (tester) async {
    PackageTexts.load(_scope).install('host.tom_todo_ui');
    await _row(tester, scope: 'host.tom_todo_ui');
    expect(find.text('blocked'), findsOneWidget);
    await _openMenu(tester);
    expect(find.text('Delete todo'), findsOneWidget);
    await tester.tap(find.text('Details…'));
    await tester.pumpAndSettle();
    expect(_acts, ['details']);

    await _details(tester, scope: 'host.tom_todo_ui');
    expect(find.text('Todo details'), findsOneWidget);
    expect(find.text('Title'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
  });
}
