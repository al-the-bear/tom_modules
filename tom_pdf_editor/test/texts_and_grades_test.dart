// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The PDF editor in its words and grades (the workspace guidelines
/// `i18n.md` and `ui_authorization.md`).
///
/// The editor and its controller are constructed under `tom_pdf_editor`'s
/// scope, as a host mounts them, and read their words from
/// `lib/resources/tom_pdf_editor_en.json` there; their controls are graded by
/// the elements `lib/resources/tom_pdf_editor_auth.json` declares. One test
/// mounts the package under a nested scope.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_pdf_editor/testing.dart';
import 'package:tom_pdf_editor/tom_pdf_editor.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _package = 'tom_pdf_editor';
const _path = '/docs/sample.pdf';
const _notPermitted = 'You may not change this';

FakePdfDocument _doc({
  int pages = 3,
  String? password,
  Map<int, List<PdfAnnotation>>? annotations,
}) => FakePdfDocument(
  pages: List.filled(pages, const PdfPageSize(595, 842)),
  texts: List.filled(pages, 'reasoning text on a page'),
  password: password,
  annotations: annotations,
);

/// One editor over the fake engine, constructed under [scope].
class _Rig {
  _Rig(FakePdfDocument doc, {String scope = _package}) {
    files.write(_path, utf8.encode('%PDF-original'));
    final engine = FakePdfEngine({_path: doc}, files: files);
    host = FakePdfEditorHost(filePath: _path, files: files, engine: engine);
    controller = runInScopePath(scope, () => TomPdfEditorController(host));
    editor = runInScopePath(
      scope,
      () => TomPdfEditor(
        controller: controller,
        // Pages never finish decoding: these tests read words and grades.
        decoder: (bgra, w, h) => Completer<ui.Image>().future,
      ),
    );
  }

  final files = MemoryBinaryFiles();
  late final FakePdfEditorHost host;
  late final TomPdfEditorController controller;
  late final TomPdfEditor editor;

  Future<void> pump(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: editor)));
    await tester.runAsync(controller.open);
    await settle(tester);
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
  }
}

/// The [T] the Tom component keyed [key] draws.
T _inner<T extends Widget>(WidgetTester tester, String key) => tester.widget<T>(
  find.descendant(
    of: find.byKey(ValueKey(key)),
    matching: find.byWidgetPredicate((w) => w is T),
    matchRoot: true,
  ),
);

Finder _underTooltip(Finder child, String message) => find.ancestor(
  of: child,
  matching: find.byWidgetPredicate((w) => w is Tooltip && w.message == message),
);

void main() {
  testWidgets('the bars, the find bar, the notices and the history labels '
      'read the package\'s texts', (tester) async {
    final rig = _Rig(_doc());
    await rig.pump(tester);
    expect(find.text('3 pages'), findsOneWidget);
    for (final tip in const [
      'Zoom out',
      'Zoom in',
      'Find',
      'Select (V)',
      'Highlight (H)',
      'Note (N)',
      'Ink (I)',
      'Undo',
      'Redo',
    ]) {
      expect(find.byTooltip(tip), findsOneWidget, reason: tip);
    }
    expect(find.text('Fit width'), findsOneWidget);
    expect(find.text('Fit page'), findsOneWidget);

    rig.controller.showFind();
    await tester.pump();
    expect(find.text('Find'), findsOneWidget, reason: 'the hint');
    expect(find.byTooltip('Match case'), findsOneWidget);
    expect(find.byTooltip('Whole word'), findsOneWidget);
    expect(find.text('Aa'), findsOneWidget);
    for (final tip in const ['Previous', 'Next', 'Close']) {
      expect(find.byTooltip(tip), findsOneWidget, reason: tip);
    }
    await tester.enterText(
      find.byKey(const ValueKey('pdf-find-field')),
      'nothing like it',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await rig.settle(tester);
    expect(find.text('none'), findsOneWidget);

    await tester.runAsync(() => rig.controller.addNote(0, 100, 100, 'hi'));
    await rig.settle(tester);
    expect(rig.controller.undoLabel, 'Note');
    expect(find.byTooltip('Undo Note'), findsOneWidget);
  });

  testWidgets('the password panel and the controller\'s failure read the '
      'package\'s texts', (tester) async {
    final rig = _Rig(_doc(password: 'sesame'));
    await rig.pump(tester);
    expect(find.text('sample.pdf is protected by a password.'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Open'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await rig.settle(tester);
    expect(rig.controller.failure, 'could not open: no password given');
    expect(find.text('could not open: no password given'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('graded none, the editor draws nothing', (tester) async {
    await withAuthGrades(
      {'$_package.editor.pdfEditor': TomAuthState.none},
      () async {
        final rig = _Rig(_doc());
        await rig.pump(tester);
        expect(find.byType(PdfPageView), findsNothing);
        expect(find.text('3 pages'), findsNothing);
      },
    );
  });

  testWidgets('graded read, the document is read-only and says so: the '
      'changing controls are greyed out under the not-permitted text; '
      'zooming and finding keep working', (tester) async {
    await withAuthGrades(
      {'$_package.editor.pdfEditor': TomAuthState.read},
      () async {
        final rig = _Rig(_doc());
        await rig.pump(tester);
        final c = rig.controller;
        expect(c.isReadOnly, isTrue);
        expect(c.readOnlyReason, TomPdfReadOnlyReason.notPermitted);
        expect(
          find.text('Read-only: you may not change this document.'),
          findsOneWidget,
        );
        for (final key in const ['pdf-tool-highlight', 'pdf-tool-ink']) {
          final b = _inner<IconButton>(tester, key);
          expect(b.onPressed, isNull, reason: key);
          expect(b.tooltip, _notPermitted, reason: key);
        }
        expect(_inner<IconButton>(tester, 'pdf-undo').tooltip, _notPermitted);

        await tester.runAsync(c.save);
        await rig.settle(tester);
        expect(rig.host.notices.map((n) => n.$2), [
          'This document is read-only: use Save as copy.',
        ]);

        await tester.tap(find.byTooltip('Zoom in'));
        await rig.settle(tester);
        expect(find.text('3 pages'), findsOneWidget);
        c.showFind();
        await tester.pump();
        expect(find.byKey(const ValueKey('pdf-find-field')), findsOneWidget);
      },
    );
  });

  testWidgets('a control graded none is left out; graded disabled it takes '
      'no tap and says it is not permitted', (tester) async {
    await withAuthGrades(
      {
        '$_package.toolbar.zoomInIconButton': TomAuthState.none,
        '$_package.toolbar.fitWidthButton': TomAuthState.disabled,
        '$_package.annotation.inkIconButton': TomAuthState.disabled,
        '$_package.annotation.colorButton': TomAuthState.none,
      },
      () async {
        final rig = _Rig(_doc());
        await rig.pump(tester);
        expect(find.byTooltip('Zoom in'), findsNothing);
        expect(find.byTooltip('Zoom out'), findsOneWidget);
        final fit = find.widgetWithText(TextButton, 'Fit width');
        expect(tester.widget<TextButton>(fit).onPressed, isNull);
        expect(_underTooltip(fit, _notPermitted), findsOneWidget);
        final ink = _inner<IconButton>(tester, 'pdf-tool-ink');
        expect(ink.onPressed, isNull);
        expect(ink.tooltip, _notPermitted);
        expect(
          _inner<IconButton>(tester, 'pdf-tool-highlight').onPressed,
          isNotNull,
        );
        expect(find.byKey(const ValueKey('pdf-color-ffffeb3b')), findsNothing);
      },
    );
  });

  testWidgets('mounted under a nested scope, the editor names no package in '
      'its ids', (tester) async {
    PackageTexts.load(_package).install('host.$_package');
    final rig = _Rig(_doc(), scope: 'host.$_package');
    await rig.pump(tester);
    expect(find.text('3 pages'), findsOneWidget);
    expect(find.byTooltip('Zoom in'), findsOneWidget);
    expect(find.text('Fit width'), findsOneWidget);
    expect(rig.controller.texts.scopePath, 'host.$_package');
  });

  test('a text reference of another package resolves under that package at '
      'the root; a literal stays as it is', () {
    installTexts({
      'other_engine': {
        'engine': {
          'missingMessage': {'text': r'Engine not found at ${path}'},
        },
      },
    });
    final owner = TomTexts(tomPdfEditorScope);
    expect(
      const TomPdfText.library(
        'other_engine',
        'engine.missingMessage.text',
        params: {'path': '/lib'},
      ).resolve(owner),
      'Engine not found at /lib',
    );
    expect(const TomPdfText.literal('as written').resolve(owner), 'as written');
  });
}
