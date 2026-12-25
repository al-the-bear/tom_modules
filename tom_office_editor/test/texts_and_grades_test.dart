/// The office editor in its words and grades (the workspace guidelines
/// `i18n.md` and `ui_authorization.md`).
///
/// The widgets and the controller are constructed under
/// `tom_office_editor`'s scope, as a host mounts the package, and read their
/// words from `lib/resources/tom_office_editor_en.json` there; their controls
/// are graded by the elements `lib/resources/tom_office_editor_auth.json`
/// declares. One test mounts the package under a nested scope.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_office_editor/tom_office_editor.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

import 'support.dart';

const _package = 'tom_office_editor';
const _notPermitted = 'You may not change this';

/// Pumps [view], constructed under [scope].
Future<void> _pump(
  WidgetTester tester,
  Widget Function() view, {
  String scope = _package,
}) async {
  tester.view.physicalSize = const Size(1000, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      home: Scaffold(body: runInScopePath(scope, view)),
    ),
  );
}

/// Opens [host]'s document in an editor whose controller and widget are
/// constructed under [scope].
Future<TomOfficeEditorController> _open(
  WidgetTester tester,
  TestHost host, {
  String scope = _package,
}) async {
  final controller = runInScopePath(
    scope,
    () => TomOfficeEditorController(
      host: host,
      pingInterval: const Duration(seconds: 1),
      hangTimeout: const Duration(seconds: 3),
    ),
  );
  await _pump(
    tester,
    () => TomOfficeEditor(controller: controller),
    scope: scope,
  );
  await controller.open();
  await settle(tester);
  return controller;
}

Finder _tooltip(String message) =>
    find.byWidgetPredicate((w) => w is Tooltip && w.message == message);

/// The detection view of [state] with every callback, constructed under
/// [scope]; [calls] counts the callbacks.
Future<void> _detection(
  WidgetTester tester,
  LibreOfficeState state,
  List<String> calls, {
  String scope = _package,
}) => _pump(
  tester,
  () => TomOfficeDetectionView(
    installation: LibreOfficeInstallation(
      state: state,
      version: '24.2.7.2',
      bundlePath: '/Applications/LibreOffice.app',
    ),
    onCheckAgain: () => calls.add('check'),
    onChooseLibreOffice: () => calls.add('choose'),
    onOpenDownloadPage: () => calls.add('download'),
    onOpenLibreOffice: () => calls.add('open'),
  ),
  scope: scope,
);

void main() {
  setUp(TomOfficeEditorController.resetUntestedNotices);

  group('detection view', () {
    testWidgets('a missing LibreOffice: its message and buttons read the '
        'package\'s texts', (tester) async {
      final calls = <String>[];
      await _detection(tester, LibreOfficeState.missing, calls);
      expect(find.text('LibreOffice is not installed.'), findsOneWidget);
      await tester.tap(find.text('Download LibreOffice'));
      await tester.tap(find.text('Choose LibreOffice…'));
      await tester.tap(find.text('Check again'));
      expect(calls, ['download', 'choose', 'check']);
      expect(find.text('Open LibreOffice'), findsNothing);
    });

    testWidgets('a quarantined or too old LibreOffice says so', (tester) async {
      final calls = <String>[];
      await _detection(tester, LibreOfficeState.quarantined, calls);
      expect(
        find.text(
          'LibreOffice has not been opened yet. Open it once from Finder to '
          'confirm it.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Open LibreOffice'));
      expect(calls, ['open']);
      await _detection(tester, LibreOfficeState.tooOld, calls);
      expect(
        find.text('LibreOffice 24.2.7.2 is older than 26.8.3.1.'),
        findsOneWidget,
      );
    });

    testWidgets('Choose LibreOffice… graded none is left out', (tester) async {
      await withAuthGrades(
        {'$_package.detection.chooseLibreOfficeButton': TomAuthState.none},
        () async {
          await _detection(tester, LibreOfficeState.missing, []);
          expect(find.text('Choose LibreOffice…'), findsNothing);
          expect(find.text('Download LibreOffice'), findsOneWidget);
          expect(find.text('Check again'), findsOneWidget);
        },
      );
    });

    for (final grade in const [TomAuthState.disabled, TomAuthState.read]) {
      testWidgets('Choose LibreOffice… graded ${grade.name} is inactive and '
          'says it is not permitted', (tester) async {
        await withAuthGrades(
          {'$_package.detection.chooseLibreOfficeButton': grade},
          () async {
            final calls = <String>[];
            await _detection(tester, LibreOfficeState.missing, calls);
            final choose = find.byKey(const ValueKey('office-choose'));
            expect(choose, findsOneWidget);
            expect(
              innerWidget<OutlinedButton>(tester, choose).onPressed,
              isNull,
            );
            expect(
              find.ancestor(of: choose, matching: _tooltip(_notPermitted)),
              findsOneWidget,
            );
            await tester.tap(find.text('Check again'));
            expect(calls, ['check']);
          },
        );
      });
    }

    testWidgets('the download button graded none is left out', (tester) async {
      await withAuthGrades(
        {'$_package.detection.downloadButton': TomAuthState.none},
        () async {
          await _detection(tester, LibreOfficeState.missing, []);
          expect(find.text('Download LibreOffice'), findsNothing);
          expect(find.text('Choose LibreOffice…'), findsOneWidget);
        },
      );
    });
  });

  group('password panel', () {
    testWidgets('its question, field and buttons read the package\'s texts', (
      tester,
    ) async {
      final answers = <String?>[];
      await _pump(
        tester,
        () => TomOfficePasswordPanel(
          name: 'secret.odt',
          request: const TomOfficePasswordRequest(toModify: true, attempt: 2),
          onAnswer: answers.add,
        ),
      );
      expect(
        find.text('secret.odt needs a password to be edited.'),
        findsOneWidget,
      );
      expect(find.text('Wrong password. Try again.'), findsOneWidget);
      expect(find.text('Password'), findsOneWidget);
      await tester.tap(find.text('Open read-only'));
      expect(answers, [null]);
      expect(find.text('Open'), findsOneWidget);
    });
  });

  group('editor', () {
    testWidgets('the ribbon, the status line and the find bar read the '
        'package\'s texts', (tester) async {
      final host = TestHost();
      final c = await _open(tester, host);
      for (final tab in const ['Home', 'Insert', 'Layout', 'Review', 'View']) {
        expect(find.text(tab), findsOneWidget, reason: tab);
      }
      for (final group in const ['Clipboard', 'Font', 'Paragraph']) {
        expect(find.text(group), findsWidgets, reason: group);
      }
      expect(find.byTooltip('Bold'), findsOneWidget);
      expect(find.byTooltip('Font colour: more colours'), findsOneWidget);
      expect(find.text('Dialogs: windows'), findsOneWidget);
      expect(find.text('100 %'), findsOneWidget);

      c.openFindBar();
      await tester.pump();
      expect(find.text('Find'), findsOneWidget, reason: 'the hint');
      for (final tip in const ['Previous match', 'Next match', 'Close']) {
        expect(find.byTooltip(tip), findsOneWidget, reason: tip);
      }
      await closeEditor(tester, c);
    });

    testWidgets('graded none, the editor draws nothing', (tester) async {
      await withAuthGrades(
        {'$_package.editor.officeEditor': TomAuthState.none},
        () async {
          final c = await _open(tester, TestHost());
          expect(find.byKey(const ValueKey('ribbon-bold')), findsNothing);
          expect(find.byType(TomOfficeDocumentView), findsNothing);
          await closeEditor(tester, c);
        },
      );
    });

    testWidgets('graded read, the document is held read-only and says the '
        'user may not change it; copying and finding keep working', (
      tester,
    ) async {
      await withAuthGrades(
        {'$_package.editor.officeEditor': TomAuthState.read},
        () async {
          final host = TestHost();
          final c = await _open(tester, host);
          expect(c.authorizationReadOnly, isTrue);
          expect(c.readOnlyReason, TomOfficeReadOnlyReason.notPermitted);
          expect(
            find.descendant(
              of: find.byKey(const ValueKey('office-read-only')),
              matching: find.text(_notPermitted),
            ),
            findsOneWidget,
          );
          final bold = innerWidget<IconButton>(
            tester,
            find.byKey(const ValueKey('ribbon-bold')),
          );
          expect(bold.onPressed, isNull);
          expect(bold.tooltip, _notPermitted);
          expect(
            innerWidget<IconButton>(
              tester,
              find.byKey(const ValueKey('ribbon-copy')),
            ).onPressed,
            isNotNull,
          );
          final findButton = find.byKey(const ValueKey('ribbon-find'));
          await tester.ensureVisible(findButton);
          await tester.pump();
          expect(
            innerWidget<IconButton>(tester, findButton).onPressed,
            isNotNull,
          );
          expect(await c.save(), TomOfficeSaveOutcome.refused);
          await tester.pump();
          expect(
            host.notices.last.$2,
            'report.docx is read-only. Use Save as copy.',
          );
          await closeEditor(tester, c);
        },
      );
    });

    testWidgets('a ribbon control graded none is left out; one graded '
        'disabled says it is not permitted', (tester) async {
      await withAuthGrades(
        {
          '$_package.ribbon.controls.boldIconButton': TomAuthState.none,
          '$_package.ribbon.controls.italicIconButton': TomAuthState.disabled,
          '$_package.ribbon.tabs.insertButton': TomAuthState.none,
        },
        () async {
          final c = await _open(tester, TestHost());
          expect(find.byKey(const ValueKey('ribbon-bold')), findsNothing);
          expect(find.byKey(const ValueKey('ribbon-tab-insert')), findsNothing);
          expect(find.byKey(const ValueKey('ribbon-tab-review')), findsOne);
          final italic = innerWidget<IconButton>(
            tester,
            find.byKey(const ValueKey('ribbon-italic')),
          );
          expect(italic.onPressed, isNull);
          expect(italic.tooltip, _notPermitted);
          expect(
            innerWidget<IconButton>(
              tester,
              find.byKey(const ValueKey('ribbon-underline')),
            ).onPressed,
            isNotNull,
          );
          await closeEditor(tester, c);
        },
      );
    });

    testWidgets('a file that is gone fails in the package\'s words', (
      tester,
    ) async {
      final host = TestHost();
      await host.fs.delete(host.fs.uriOf(host.filePath));
      final c = await _open(tester, host);
      expect(c.state, TomOfficeEditorState.failed);
      expect(find.text('report.docx does not exist'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      await closeEditor(tester, c);
    });
  });

  test('a host constructs the package\'s parts below its scope; another '
      'package constructs them at the root', () {
    expect(
      runInScopePath(
        'host',
        () => TomOfficeEditorTexts.inPackageScope(
          () => TomTexts(TomScope.current),
        ),
      ).scopePath,
      'host.tom_office_editor',
    );
    expect(
      runInScopePath(
        'host.other_package',
        () => TomOfficeEditorTexts.atRoot(() => TomTexts(TomScope.current)),
      ).text('detection.checkAgainButton.label'),
      'Check again',
    );
  });

  test('the time of kept changes is formatted by the text', () {
    expect(
      TomTexts(tomOfficeEditorScope).text(
        'stopped.stoppedKeptText.label',
        params: {'time': DateTime.utc(2026, 12, 23, 9, 5)},
      ),
      'LibreOffice stopped while showing this document. The unsaved changes '
      'as of 09:05 were kept.',
    );
  });

  testWidgets('mounted under a nested scope, the editor and the detection '
      'view read their words there', (tester) async {
    PackageTexts.load(_package).install('host.tom_office_editor');
    await _detection(
      tester,
      LibreOfficeState.missing,
      [],
      scope: 'host.tom_office_editor',
    );
    expect(find.text('LibreOffice is not installed.'), findsOneWidget);
    expect(find.text('Choose LibreOffice…'), findsOneWidget);

    final c = await _open(tester, TestHost(), scope: 'host.tom_office_editor');
    expect(find.text('Home'), findsOneWidget);
    expect(find.byTooltip('Bold'), findsOneWidget);
    expect(find.text('Dialogs: windows'), findsOneWidget);
    await closeEditor(tester, c);
  });
}
