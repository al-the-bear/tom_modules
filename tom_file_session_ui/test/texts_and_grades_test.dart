/// The file frame in its words and grades (the workspace guidelines
/// `i18n.md` and `ui_authorization.md`).
///
/// The frame reads `lib/resources/tom_file_session_ui_en.json` at the root
/// under the package's name, whatever scope the editor that shows it was
/// constructed in; its banner's choices are graded by the elements
/// `lib/resources/tom_file_session_ui_auth.json` declares.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_file_session/tom_file_session.dart';
import 'package:tom_file_session_ui/tom_file_session_ui.dart';
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _package = 'tom_file_session_ui';

/// The frame over a file changed on disk while an edit is unsaved, built
/// in [scope].
Future<ForgeSessionFile> _changedOnDisk(
  WidgetTester tester, {
  String scope = 'some_editor',
}) async {
  final fs = TomMemoryFileSystem(
    root: Uri.directory('/work/'),
    seed: {'notes.md': 'one\n'},
  );
  final session = ForgeFileSession(fileSystem: fs, path: 'notes.md');
  addTearDown(session.dispose);
  await tester.runAsync(session.load);
  var text = 'one\n';
  final file = ForgeSessionFile(
    session: session,
    textOf: () => text,
    adopt: (t) => text = t,
    markSaved: () {},
  );
  addTearDown(file.dispose);
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      home: Scaffold(
        body: runInScopePath(
          scope,
          () => ForgeSessionFileFrame(
            file: file,
            child: const Text('the editor'),
          ),
        ),
      ),
    ),
  );
  text = 'mine\n';
  session.edit('mine\n', 'Type');
  await tester.runAsync(
    () => fs.writeText(Uri.file('/work/notes.md'), 'theirs\n'),
  );
  await tester.runAsync(session.checkExternal);
  await tester.pump();
  return file;
}

TextButton _button(WidgetTester tester, String label) => tester.widget(
  find.ancestor(of: find.text(label), matching: find.byType(TextButton)),
);

void main() {
  testWidgets('built inside another package\'s editor, the banner reads the '
      'package\'s words at the root', (tester) async {
    await _changedOnDisk(tester, scope: 'host.some_editor');
    expect(find.text('This file changed on disk.'), findsOneWidget);
    expect(find.text('Keep mine'), findsOneWidget);
    expect(find.text('Take theirs'), findsOneWidget);
  });

  test('a save is recorded in the history under the package\'s word', () {
    final texts = runInScopePath(_package, () => TomTexts(TomScope.current));
    expect(texts.text('history.saveMessage.text'), 'Save');
  });

  testWidgets('a choice graded none is left out', (tester) async {
    await withAuthGrades(
      {'$_package.frame.takeTheirsButton': TomAuthState.none},
      () async {
        await _changedOnDisk(tester);
        expect(find.text('Take theirs'), findsNothing);
        expect(find.text('Keep mine'), findsOneWidget);
      },
    );
  });

  testWidgets('a choice graded disabled is inactive and says it is not '
      'permitted', (tester) async {
    await withAuthGrades(
      {'$_package.frame.keepMineButton': TomAuthState.disabled},
      () async {
        await _changedOnDisk(tester);
        expect(_button(tester, 'Keep mine').onPressed, isNull);
        expect(find.byTooltip('You may not change this'), findsOneWidget);
        expect(_button(tester, 'Take theirs').onPressed, isNotNull);
      },
    );
  });
}
