/// The file editors in their words and grades (the workspace guidelines
/// `i18n.md` and `ui_authorization.md`).
///
/// The editors are constructed under `tom_file_editors`' scope, as Webwork
/// constructs them, and read their words from
/// `lib/resources/tom_file_editors_en.json` there; their controls are graded
/// by the elements `lib/resources/tom_file_editors_auth.json` declares. One
/// test mounts the package under a nested scope.
library;

import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_file_editors/tom_file_editors.dart';
import 'package:tom_file_session/tom_file_session.dart';
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _package = 'tom_file_editors';
const _notPermitted = 'You may not change this';

const String _envText = '''# Database
DB_HOST=db.local
DB_PASSWORD="s3cret pass"
''';

/// The host the editors talk to, recording what they ask of it.
class _Host implements TomFileEditorHost {
  _Host(this.session);

  @override
  final ForgeFileSession session;

  final List<String> notices = [];
  final List<String> copied = [];

  @override
  String get name => session.path.split('/').last;

  @override
  String get filePath => session.path;

  @override
  Future<void> undo(BuildContext context) => session.undo();

  @override
  Future<void> redo(BuildContext context) => session.redo();

  @override
  void notice(BuildContext context, String message, {required String kind}) =>
      notices.add(message);

  @override
  Future<void> copyProtected(String value) async => copied.add(value);
}

/// Opens [path] in the editor [editor] makes, constructed under [scope].
Future<_Host> _open(
  WidgetTester tester,
  String path,
  Widget Function(_Host host) editor, {
  String scope = _package,
}) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final fs = TomMemoryFileSystem(
    root: Uri.directory('/work/'),
    seed: {'/work/notes.txt': 'first\r\nsecond\r\n', '/work/app.env': _envText},
  );
  final session = ForgeFileSession(fileSystem: fs, path: path);
  await tester.runAsync(session.load);
  addTearDown(session.dispose);
  final host = _Host(session);
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      home: Scaffold(body: runInScopePath(scope, () => editor(host))),
    ),
  );
  await _settle(tester);
  return host;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
  }
}

/// The [T] the component keyed [key] draws.
T _inner<T extends Widget>(WidgetTester tester, String key) => tester.widget<T>(
  find.descendant(
    of: find.byKey(Key(key)),
    matching: find.byWidgetPredicate((w) => w is T),
  ),
);

TextField _source(WidgetTester tester) =>
    tester.widget<TextField>(find.byKey(const Key('tom-text-source')));

Finder _tooltip(String message) =>
    find.byWidgetPredicate((w) => w is Tooltip && w.message == message);

Future<void> _openFind(WidgetTester tester, String query) async {
  await tester.tap(find.byKey(const Key('tom-text-find')));
  await tester.pump();
  await tester.enterText(find.byKey(const Key('tom-text-search')), query);
  await tester.pump();
  await tester.tap(find.byKey(const Key('tom-text-search-next')));
  await tester.pump();
}

void main() {
  group('text editor', () {
    testWidgets('the header, the find bar and the history label read the '
        'package\'s texts', (tester) async {
      final host = await _open(
        tester,
        'notes.txt',
        (host) => TomTextFileEditor(host: host),
      );
      expect(find.text('UTF-8 · CRLF'), findsOneWidget);
      expect(find.byTooltip('Find in file'), findsOneWidget);
      await _openFind(tester, 'second');
      expect(find.text('Find in file'), findsOneWidget, reason: 'the hint');
      expect(find.text('1 of 1'), findsOneWidget);
      for (final tip in const ['Previous', 'Next', 'Close']) {
        expect(find.byTooltip(tip), findsOneWidget, reason: tip);
      }
      await tester.enterText(find.byKey(const Key('tom-text-search')), 'zzz');
      await tester.pump();
      expect(find.text('No matches'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('tom-text-source')), 'x');
      await tester.pump();
      expect(host.session.history.single.label, 'Edit notes.txt');
    });

    testWidgets('graded none, the editor draws nothing', (tester) async {
      await withAuthGrades(
        {'$_package.editor.textFileEditor': TomAuthState.none},
        () async {
          await _open(
            tester,
            'notes.txt',
            (host) => TomTextFileEditor(host: host),
          );
          expect(find.byKey(const Key('tom-text-editor')), findsNothing);
          expect(find.byKey(const Key('tom-text-source')), findsNothing);
        },
      );
    });

    testWidgets('graded read, the file is read-only and says so; finding '
        'and selecting keep working', (tester) async {
      await withAuthGrades(
        {'$_package.editor.textFileEditor': TomAuthState.read},
        () async {
          final host = await _open(
            tester,
            'notes.txt',
            (host) => TomTextFileEditor(host: host),
          );
          expect(_source(tester).readOnly, isTrue);
          expect(_source(tester).enabled, isNot(false));
          expect(find.text(_notPermitted), findsOneWidget);
          await tester.enterText(find.byKey(const Key('tom-text-source')), 'x');
          await tester.pump();
          expect(host.session.text, 'first\r\nsecond\r\n');
          await _openFind(tester, 'second');
          expect(find.text('1 of 1'), findsOneWidget);
          expect(
            _source(tester).controller!.selection,
            const TextSelection(baseOffset: 7, extentOffset: 13),
          );
        },
      );
    });

    testWidgets('the find button graded none is not shown; a find bar '
        'button graded disabled says it is not permitted', (tester) async {
      await withAuthGrades(
        {'$_package.text.findIconButton': TomAuthState.none},
        () async {
          await _open(
            tester,
            'notes.txt',
            (host) => TomTextFileEditor(host: host),
          );
          expect(find.byTooltip('Find in file'), findsNothing);
          expect(find.byKey(const Key('tom-text-source')), findsOneWidget);
        },
      );
      await withAuthGrades(
        {'$_package.find.nextIconButton': TomAuthState.disabled},
        () async {
          await _open(
            tester,
            'notes.txt',
            (host) => TomTextFileEditor(host: host),
          );
          await tester.tap(find.byKey(const Key('tom-text-find')));
          await tester.pump();
          final next = _inner<IconButton>(tester, 'tom-text-search-next');
          expect(next.tooltip, _notPermitted);
          expect(next.onPressed, isNull);
          expect(find.byTooltip('Previous'), findsOneWidget);
        },
      );
    });
  });

  group('.env editor', () {
    testWidgets('the header, the rows, the menu, the notices and the '
        'history labels read the package\'s texts', (tester) async {
      final host = await _open(
        tester,
        'app.env',
        (host) => TomEnvFileEditor(host: host),
      );
      for (final word in const ['Table', 'Raw', 'Show values', 'Add entry']) {
        expect(find.text(word), findsOneWidget, reason: word);
      }
      expect(find.byTooltip('Delete'), findsNWidgets(2));
      expect(find.byTooltip('Comment out'), findsNWidgets(2));
      expect(find.byTooltip('Value hidden'), findsNWidgets(2));

      await tester.tap(find.byKey(const Key('tom-env-hidden-DB_PASSWORD')));
      await tester.pumpAndSettle();
      for (final word in const ['Copy', 'Show', 'Edit…']) {
        expect(find.text(word), findsOneWidget, reason: word);
      }
      await tester.tap(find.text('Copy'));
      await _settle(tester);
      expect(host.notices, ['Copied the value of DB_PASSWORD.']);

      await tester.tap(find.byKey(const Key('tom-env-hidden-DB_PASSWORD')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit…'));
      await tester.pumpAndSettle();
      expect(find.text('Value of DB_PASSWORD'), findsOneWidget);
      expect(find.text('Value'), findsOneWidget);
      expect(find.text('Apply'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('tom-env-add')));
      await tester.pumpAndSettle();
      expect(find.text('Key'), findsOneWidget);
      expect(find.text('Add'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('tom-env-add-key')), 'NEW');
      await tester.pump();
      await tester.tap(find.byKey(const Key('tom-env-add-confirm')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('tom-env-active-DB_HOST')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('tom-env-delete-DB_PASSWORD')));
      await tester.pump();
      expect(host.session.history.map((e) => e.label), [
        'Add NEW',
        'Comment out DB_HOST',
        'Delete DB_PASSWORD',
      ]);
    });

    testWidgets('graded none, the editor draws nothing', (tester) async {
      await withAuthGrades(
        {'$_package.editor.envFileEditor': TomAuthState.none},
        () async {
          await _open(
            tester,
            'app.env',
            (host) => TomEnvFileEditor(host: host),
          );
          expect(find.byKey(const Key('tom-env-editor')), findsNothing);
          expect(find.text('Show values'), findsNothing);
        },
      );
    });

    testWidgets('graded read, nothing changes the file: the changing '
        'controls are greyed out under the not-permitted text; copying and '
        'showing values keep working', (tester) async {
      await withAuthGrades(
        {'$_package.editor.envFileEditor': TomAuthState.read},
        () async {
          final host = await _open(
            tester,
            'app.env',
            (host) => TomEnvFileEditor(host: host),
          );
          final key = tester.widget<TextField>(
            find.descendant(
              of: find.byKey(const Key('tom-env-key-DB_HOST')),
              matching: find.byType(TextField),
            ),
          );
          expect(key.readOnly, isTrue);
          final delete = _inner<IconButton>(tester, 'tom-env-delete-DB_HOST');
          expect(delete.tooltip, _notPermitted);
          expect(delete.onPressed, isNull);
          expect(
            _inner<ButtonStyleButton>(tester, 'tom-env-add').onPressed,
            isNull,
          );
          expect(
            find.ancestor(
              of: find.byKey(const Key('tom-env-add')),
              matching: _tooltip(_notPermitted),
            ),
            findsOneWidget,
          );
          expect(
            _inner<Checkbox>(tester, 'tom-env-active-DB_HOST').onChanged,
            isNull,
          );

          await tester.tap(find.byKey(const Key('tom-env-hidden-DB_PASSWORD')));
          await tester.pumpAndSettle();
          final edit = tester.widget<PopupMenuItem<int>>(
            find.byKey(const Key('tom-env-edit-DB_PASSWORD')),
          );
          expect(edit.enabled, isFalse);
          await tester.tap(find.text('Copy'));
          await _settle(tester);
          expect(host.copied, ['s3cret pass']);

          await tester.tap(find.byKey(const Key('tom-env-show-values')));
          await tester.pumpAndSettle();
          expect(
            find.byKey(const Key('tom-env-value-DB_HOST')),
            findsOneWidget,
          );
          expect(host.session.text, _envText);
        },
      );
    });

    testWidgets('the values switch graded none is not shown; disabled it '
        'takes no tap and says it is not permitted', (tester) async {
      await withAuthGrades(
        {'$_package.env.showValuesSwitch': TomAuthState.none},
        () async {
          await _open(
            tester,
            'app.env',
            (host) => TomEnvFileEditor(host: host),
          );
          expect(find.byKey(const Key('tom-env-show-values')), findsNothing);
          expect(find.text('Show values'), findsNothing);
          expect(find.text('Add entry'), findsOneWidget);
        },
      );
      await withAuthGrades(
        {'$_package.env.showValuesSwitch': TomAuthState.disabled},
        () async {
          await _open(
            tester,
            'app.env',
            (host) => TomEnvFileEditor(host: host),
          );
          expect(
            _inner<Switch>(tester, 'tom-env-show-values').onChanged,
            isNull,
          );
          expect(
            find.ancestor(
              of: find.byKey(const Key('tom-env-show-values')),
              matching: _tooltip(_notPermitted),
            ),
            findsOneWidget,
          );
        },
      );
    });

    testWidgets('Add entry graded none is not shown; Delete graded disabled '
        'says it is not permitted; Copy graded none leaves the menu', (
      tester,
    ) async {
      await withAuthGrades(
        {
          '$_package.env.addEntryButton': TomAuthState.none,
          '$_package.env.deleteIconButton': TomAuthState.disabled,
          '$_package.env.copyMenuItem': TomAuthState.none,
        },
        () async {
          await _open(
            tester,
            'app.env',
            (host) => TomEnvFileEditor(host: host),
          );
          expect(find.byKey(const Key('tom-env-add')), findsNothing);
          final delete = _inner<IconButton>(tester, 'tom-env-delete-DB_HOST');
          expect(delete.tooltip, _notPermitted);
          expect(delete.onPressed, isNull);
          await tester.tap(find.byKey(const Key('tom-env-hidden-DB_PASSWORD')));
          await tester.pumpAndSettle();
          expect(find.text('Copy'), findsNothing);
          expect(find.text('Show'), findsOneWidget);
        },
      );
    });
  });

  testWidgets('the Markdown renderer names an image it cannot draw in the '
      'package\'s words', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: runInScopePath(
            _package,
            () => TomMarkdownRendered(
              markdown: '![bed](img/gone.png)\n',
              images: (_) async => null as Uint8List?,
            ),
          ),
        ),
      ),
    );
    await _settle(tester);
    expect(find.text('[image: bed]'), findsOneWidget);
  });

  test('an embedding component constructs the package\'s widgets at the '
      'root, below no other scope; a host below its own', () {
    TomTexts textsOf(T Function<T>(T Function()) place) => runInScopePath(
      'host.other_package',
      () => place(() => TomTexts(TomScope.current)),
    );
    expect(
      textsOf(TomFileEditorTexts.atRoot).text('find.querySearchField.hint'),
      'Find in file',
    );
    expect(
      runInScopePath(
        'host',
        () =>
            TomFileEditorTexts.inPackageScope(() => TomTexts(TomScope.current)),
      ).scopePath,
      'host.tom_file_editors',
    );
  });

  testWidgets('mounted under a nested scope, the editors read their words '
      'there', (tester) async {
    PackageTexts.load(_package).install('host.tom_file_editors');
    final host = await _open(
      tester,
      'app.env',
      (host) => TomEnvFileEditor(host: host),
      scope: 'host.tom_file_editors',
    );
    expect(find.text('Show values'), findsOneWidget);
    expect(find.text('Add entry'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tom-env-delete-DB_HOST')));
    await tester.pump();
    expect(host.session.history.single.label, 'Delete DB_HOST');

    await _open(
      tester,
      'notes.txt',
      (host) => TomTextFileEditor(host: host),
      scope: 'host.tom_file_editors',
    );
    expect(find.text('UTF-8 · CRLF'), findsOneWidget);
    expect(find.byTooltip('Find in file'), findsOneWidget);
  });
}
