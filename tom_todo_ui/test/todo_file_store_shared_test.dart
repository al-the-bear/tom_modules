/// 07_woneb5 — the todo-file editor's todos are written through
/// `TomTodoFileStore` over the file's session (D36 §7.2): the controller's
/// edits are store writes, and a write through the same store from another
/// view is an edit of the same session.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_file_editors/tom_file_editors.dart';
import 'package:tom_file_session/tom_file_session.dart';
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_todo_ui/tom_todo_ui.dart';

const _path = 'tasks.todo.yaml';
const _text = '''# Kept as written.
todos:
  - id: tx1_aa-water
    title: Water the beds   # a comment kept
    status: not-started

  - id: tx2_aa-weed
    title: Weed
    status: not-started
''';

Future<(ForgeFileSession, TomTodoFileController)> _open() async {
  final fs = TomMemoryFileSystem(
    root: Uri.directory('/work/'),
    seed: {'/work/$_path': _text},
  );
  final session = ForgeFileSession(fileSystem: fs, path: _path);
  await session.load();
  final controller = TomTodoFileController(
    session: session,
    absolutePath: '/work/$_path',
    validator: TomTodoFileValidator(
      schemas: TomSchemaCache(read: (_) async => null),
    ),
    relocator: TomTodoRelocator(),
    clock: () => DateTime.utc(2026, 12, 27),
  );
  return (session, controller);
}

void main() {
  test('STORE-1: the controller writes its todos through its store, the '
      'layout kept [1227]', () async {
    final (session, controller) = await _open();
    addTearDown(() {
      controller.dispose();
      session.dispose();
    });
    final changes = <String>[];
    final watching = controller.store.watch().listen(
      (c) => changes.add('${c.kind.name} ${c.id}'),
    );
    addTearDown(watching.cancel);
    await controller.toggleDone(0);
    await Future<void>.delayed(Duration.zero);
    expect(changes, ['changed tx1_aa-water']);
    expect(session.text, contains('# Kept as written.'));
    expect(session.text, contains('# a comment kept'));
    expect(session.text, contains('status: completed'));
    expect(session.history.last.label, 'Set status of `tx1_aa-water` to completed');
    expect((await controller.store.read('tx1_aa-water'))!.item.isDone, isTrue);
  });

  test('STORE-2: a write through the store from another view is an edit of '
      'the session, the editor reads it [1227]', () async {
    final (session, controller) = await _open();
    addTearDown(() {
      controller.dispose();
      session.dispose();
    });
    final weed = (await controller.store.read('tx2_aa-weed'))!.item.copy()
      ..headline = 'Weed the paths';
    await controller.store.write(weed);
    await Future<void>.delayed(Duration.zero);
    expect(session.text, contains('title: Weed the paths'));
    expect(session.text, contains('# a comment kept'));
    expect(session.history.last.label, 'Edit a todo from another view');
    expect(
      controller.file!.entryFor('tx2_aa-weed')!.item!.headline,
      'Weed the paths',
    );
    expect(session.canUndo, isTrue);
  });

  test('STORE-3: an edit of the session outside the store is reported by '
      'its watch [1227]', () async {
    final (session, controller) = await _open();
    addTearDown(() {
      controller.dispose();
      session.dispose();
    });
    await controller.store.refresh();
    final changes = <String>[];
    final watching = controller.store.watch().listen(
      (c) => changes.add('${c.kind.name} ${c.id}'),
    );
    addTearDown(watching.cancel);
    session.edit(
      session.text.replaceFirst('title: Weed', 'title: Weed now'),
      'Source edit',
    );
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(changes, contains('changed tx2_aa-weed'));
  });
}
