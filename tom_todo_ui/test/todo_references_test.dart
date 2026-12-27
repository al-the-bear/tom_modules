/// Reference entries and processes in the todo-file editor and the
/// aggregate: a pointer to a todo of another quest shows its record, a
/// pointer whose record is deleted shows the finding, a pointer is never
/// edited and the file saves unchanged byte for byte, and a todo's
/// processes are shown on its details with their position and history.
@Timeout(Duration(seconds: 120))
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_file_editors/tom_file_editors.dart';
import 'package:tom_file_session/tom_file_session.dart';
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_todo_model/tom_todo_model.dart' show TomTodoFile;
import 'package:tom_todo_ui/tom_todo_ui.dart';

const String _gardenPath = '_ai/quests/garden/todos.garden.todo.yaml';

const String _garden = '''quest: garden
todos:
  - id: ox1_ajka-prune
    ref: orchard/ox1_ajka-prune
  - id: ox2_ajka-gone
    ref: orchard/ox2_ajka-gone
  - id: gx1_ajka-plant
    title: Plant the beds
    description: Tomatoes south.
    status: in-progress
    processes:
      - process: tom_specs
        run: rel-garden-1_0_0
        position:
          levels:
            - process: tom_specs
              phase: phase0
              phaseIteration: 1
              step: planning
              stepIteration: 2
        history:
          - position: phase0/planning
            at: "2026-12-20"
            by: alice
''';

const String _orchard = '''quest: orchard
todos:
  - id: ox1_ajka-prune
    title: Prune the trees
    description: Before the buds open.
    status: not-started
''';

const String _orchardDeleted = '''quest: orchard
todos:
  - id: ox2_ajka-gone
    title: Water the old orchard
    description: d
    status: cancelled
    deleted: "2026-12-01"
''';

/// The quests folder of the memory file system, as a host reads it.
class _References implements TomTodoReferenceSource {
  _References(this.fs, {this.open});

  final TomFileSystem fs;
  final void Function(String quest, String id)? open;

  @override
  void Function(String quest, String id)? get openRecord => open;

  @override
  Future<List<String>> todoFileNames(String quest) async {
    try {
      return [
        for (final e in await fs.list(fs.uriOf('_ai/quests/$quest')))
          if (e.name.endsWith('.todo.yaml')) e.name,
      ];
    } on Object {
      return const [];
    }
  }

  @override
  Future<String?> readTodoFile(String quest, String fileName) async {
    try {
      return await fs.readText(fs.uriOf('_ai/quests/$quest/$fileName'));
    } on Object {
      return null;
    }
  }
}

class _Aggregate implements TomTodoAggregateSource {
  _Aggregate(this.tree);

  @override
  final TomFileSystem tree;

  @override
  bool get includeSiblings => false;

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
      () => DateTime.utc(2026, 12, 24, 10);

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

Future<void> _real(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
}

Future<ForgeFileSession> _open(
  WidgetTester tester, {
  void Function(String quest, String id)? open,
}) async {
  tester.view.physicalSize = const Size(1400, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final session = ForgeFileSession(fileSystem: _fs, path: _gardenPath);
  await tester.runAsync(session.load);
  addTearDown(session.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: TomTodoFileEditor(
          host: _Host(session),
          references: _References(_fs, open: open),
        ),
      ),
    ),
  );
  await _real(tester);
  return session;
}

Finder _pointer(String id) => find.byKey(Key('tom-todo-file-pointer-$id'));

void main() {
  setUp(() {
    _fs = TomMemoryFileSystem(
      root: Uri.directory('/work/'),
      seed: {
        '/work/$_gardenPath': _garden,
        '/work/_ai/quests/orchard/todos.orchard.todo.yaml': _orchard,
        '/work/_ai/quests/orchard/todos-deleted.orchard.todo.yaml':
            _orchardDeleted,
      },
    );
  });

  testWidgets('TODOREF-1: a pointer to a todo of another quest shows its '
      'record: title, status, description, its quest named', (tester) async {
    await _open(tester);
    final row = _pointer('ox1_ajka-prune');
    expect(row, findsOneWidget);
    expect(
      find.descendant(of: row, matching: find.text('Prune the trees')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: row,
        matching: find.textContaining('Reference to orchard/ox1_ajka-prune'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row, matching: find.text('Before the buds open.')),
      findsOneWidget,
    );
    // Not a row of this file's own todos: no checkbox, no title field.
    expect(find.byKey(const Key('todo-done-ox1_ajka-prune')), findsNothing);
  });

  testWidgets('TODOREF-2: a pointer whose record is deleted is shown as a '
      'pointer with the finding', (tester) async {
    await _open(tester);
    final row = _pointer('ox2_ajka-gone');
    expect(row, findsOneWidget);
    expect(
      find.descendant(of: row, matching: find.text('orchard/ox2_ajka-gone')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: row,
        matching: find.text('The record orchard/ox2_ajka-gone is deleted'),
      ),
      findsOneWidget,
    );
    expect(find.text('Water the old orchard'), findsNothing);
  });

  testWidgets('TODOREF-3: an edit of a pointer is refused with a note; the '
      'file saves unchanged byte for byte', (tester) async {
    final session = await _open(tester);
    await tester.tap(_pointer('ox1_ajka-prune'));
    await tester.pump();
    expect(
      find.text(
        'ox1_ajka-prune is a reference: its record lives in orchard; edit '
        'it there.',
      ),
      findsOneWidget,
    );
    expect(session.text, _garden);

    // The controller never writes over a pointer, not even when asked.
    final controller = TomTodoFileController(
      session: session,
      absolutePath: _gardenPath,
      validator: TomTodoFileValidator(
        schemas: TomSchemaCache(read: (_) async => null),
      ),
      relocator: TomTodoRelocator(),
    );
    addTearDown(controller.dispose);
    expect(controller.isPointer(0), isTrue);
    await controller.toggleDone(0);
    await controller.retitle(0, 'Renamed here');
    expect(session.text, _garden);

    // An edit of the file's own todo and back: the pointers round-trip.
    await controller.retitle(2, 'Plant the north beds');
    expect(session.text, isNot(_garden));
    // Only the retitled todo changed: the pointers stand as written.
    expect(
      session.text,
      contains(
        '  - id: ox1_ajka-prune\n'
        '    ref: orchard/ox1_ajka-prune\n'
        '  - id: ox2_ajka-gone\n'
        '    ref: orchard/ox2_ajka-gone\n',
      ),
    );
    expect(
      TomTodoFile.parse(session.text).items.where((t) => t.isPointer).length,
      2,
    );
    await tester.runAsync(session.undo);
    expect(session.text, _garden);
    await tester.runAsync(session.save);
    expect(await _fs.readText(_fs.uriOf(_gardenPath)), _garden);
  });

  testWidgets('TODOREF-4: where the host can, a pointer opens its record in '
      'its quest', (tester) async {
    final opened = <String>[];
    await _open(tester, open: (quest, id) => opened.add('$quest/$id'));
    await tester.tap(
      find.byKey(const Key('tom-todo-file-pointer-open-ox1_ajka-prune')),
    );
    await tester.pump();
    expect(opened, ['orchard/ox1_ajka-prune']);
  });

  testWidgets('TODOREF-5: a todo\'s process is shown on its details with its '
      'owner, run, position and history, read-only', (tester) async {
    await _open(tester);
    await tester.tap(
      find.descendant(
        of: find.byWidgetPredicate(
          (w) => w is TomTodoRow && w.item.id == 'gx1_ajka-plant',
        ),
        matching: find.byTooltip('Todo options'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tom-todo-details')));
    await tester.pumpAndSettle();
    final processes = find.byKey(const Key('tom-todo-details-processes'));
    await tester.ensureVisible(processes);
    expect(
      find.descendant(
        of: processes,
        matching: find.text('tom_specs (owner —, run rel-garden-1_0_0)'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: processes,
        matching: find.text('Position: tom_specs › phase0 #1 › planning #2'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: processes,
        matching: find.text('2026-12-20 · alice · phase0/planning'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('TODOREF-6: the aggregate shows a pointer as its record and '
      'an unresolvable one as a pointer', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // The aggregate walks the garden quest's folder alone.
    final tree = TomMemoryFileSystem(
      root: Uri.directory('/garden/'),
      seed: {'/garden/todos.garden.todo.yaml': _garden},
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TomTodoAggregateView(
            source: _Aggregate(tree),
            references: _References(_fs),
          ),
        ),
      ),
    );
    await _real(tester);
    // Done todos are hidden by default; the pointers' records are open.
    expect(find.text('Prune the trees'), findsOneWidget);
    expect(
      find.textContaining('Reference to orchard/ox1_ajka-prune'),
      findsOneWidget,
    );
    expect(find.text('orchard/ox2_ajka-gone'), findsOneWidget);
    expect(
      find.textContaining('Reference to orchard/ox2_ajka-gone, not resolved'),
      findsOneWidget,
    );
  });

  test('TODOREF-7: a position is written level by level, with its '
      'iterations; a text stays as it is', () {
    expect(
      tomTodoProcessPosition({
        'levels': [
          {
            'process': 'release',
            'phase': 'build',
            'phaseIteration': 1,
            'step': 'impl',
            'stepIteration': 3,
            'substep': 'tests',
          },
          {'process': 'review', 'step': 'read'},
        ],
      }),
      'release › build #1 › impl #3 › tests ⟩ review › read',
    );
    expect(tomTodoProcessPosition('phase0/planning'), 'phase0/planning');
    expect(tomTodoProcessPosition(null), '');
  });

  test('TODOREF-8: the quests folder source finds a todo file\'s quests '
      'folder and the file that holds a record, live before deleted', () async {
    expect(TomTodoQuestsFolderSource.questsFolderOf(_gardenPath), '_ai/quests');
    expect(
      TomTodoQuestsFolderSource.questsFolderOf(
        '/w/_ai/quests/garden/todos.garden.todo.yaml',
      ),
      '/w/_ai/quests',
    );
    expect(TomTodoQuestsFolderSource.questsFolderOf('notes/todo.yaml'), isNull);
    final opened = <String>[];
    final source = TomTodoQuestsFolderSource(
      fileSystem: _fs,
      questsFolder: '_ai/quests',
      open: (path, id) => opened.add('$path#$id'),
    );
    expect((await source.todoFileNames('orchard'))..sort(), [
      'todos-deleted.orchard.todo.yaml',
      'todos.orchard.todo.yaml',
    ]);
    expect(
      await source.recordFile('orchard', 'ox2_ajka-gone'),
      '_ai/quests/orchard/todos-deleted.orchard.todo.yaml',
    );
    source.openRecord!('orchard', 'ox1_ajka-prune');
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(opened, [
      '_ai/quests/orchard/todos.orchard.todo.yaml#ox1_ajka-prune',
    ]);
    expect(
      TomTodoQuestsFolderSource(
        fileSystem: _fs,
        questsFolder: '_ai/quests',
      ).openRecord,
      isNull,
    );
  });
}
