// tomFindTodoAgentOffers: the nearest workspace at or above a path whose
// _ai has roles/ or aspect_guidelines/, read with the _agent_guidelines
// folder beside it.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:tom_todo_ui/io.dart';

void main() {
  // Under the package's own .dart_tool, which no repository tracks.
  final sandbox = Directory(
    p.join(Directory.current.path, '.dart_tool', 'todo_agent_io_test'),
  );

  setUp(() {
    if (sandbox.existsSync()) sandbox.deleteSync(recursive: true);
    void file(String path, String text) => (File(
      p.join(sandbox.path, path),
    )..createSync(recursive: true)).writeAsStringSync(text);
    file('ws/_ai/roles/code_reviewer/role.md', '# Reviewer');
    file('ws/_ai/aspect_guidelines/dart/aspect.yaml', 'default: packages\n');
    file('ws/_agent_guidelines/aspects/dart/flutter.md', '');
    file('ws/project/todos.x.todo.yaml', 'todos: []\n');
    file('elsewhere/notes.md', '');
  });

  tearDown(() {
    if (sandbox.existsSync()) sandbox.deleteSync(recursive: true);
  });

  test('a path inside a workspace finds its offers', () async {
    final offers = await tomFindTodoAgentOffers(
      p.join(sandbox.path, 'ws', 'project', 'todos.x.todo.yaml'),
    );
    expect(offers!.roles, ['code_reviewer']);
    expect(offers.aspects, {
      'dart': ['flutter', 'packages'],
    });
  });

  test('a path in no workspace finds none', () async {
    // The sandbox sits inside the repository, whose own root may have an _ai;
    // a folder above every workspace is the file system root.
    expect(await tomFindTodoAgentOffers(p.rootPrefix(sandbox.path)), isNull);
  });
}
