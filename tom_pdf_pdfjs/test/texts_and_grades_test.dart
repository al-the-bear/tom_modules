// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The pdf.js view in its words and grades (the workspace guidelines
/// `i18n.md` and `ui_authorization.md`).
///
/// The view and its controller are constructed under `tom_pdf_pdfjs`' scope,
/// as a host mounts them, and read their words from
/// `lib/resources/tom_pdf_pdfjs_en.json` there; their controls are graded by
/// the elements `lib/resources/tom_pdf_pdfjs_auth.json` declares. One test
/// mounts the package under a nested scope.
library;

import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_pdf_editor/testing.dart';
import 'package:tom_pdf_pdfjs/testing.dart';
import 'package:tom_pdf_pdfjs/tom_pdf_pdfjs.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _package = 'tom_pdf_pdfjs';
const _path = '/docs/sample.pdf';
const _notPermitted = 'You may not change this';

/// One view in `components` mode over the fake channel, constructed under
/// [scope].
class _Rig {
  _Rig({String scope = _package}) {
    files.write(_path, utf8.encode('%PDF-original'));
    host = FakePdfEditorHost(
      filePath: _path,
      files: files,
      engine: FakePdfEngine(const {}),
    );
    controller = runInScopePath(
      scope,
      () => TomPdfJsController(
        host,
        content: TomPdfJsOfflineContent(Uri.parse('http://localhost/')),
      ),
    );
    view = runInScopePath(
      scope,
      () => TomPdfJsView(controller: controller, channelForTesting: channel),
    );
  }

  final files = MemoryBinaryFiles();
  final channel = FakePdfJsChannel();
  late final FakePdfEditorHost host;
  late final TomPdfJsController controller;
  late final TomPdfJsView view;

  /// Shows the view and lets the page open a document of [pages] pages.
  Future<void> open(WidgetTester tester, {int pages = 3}) async {
    await tester.binding.setSurfaceSize(const Size(1200, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.runAsync(controller.start);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: view)));
    await settle(tester);
    channel.send({'type': 'ready', 'mode': 'components'});
    await settle(tester);
    channel.send({'type': 'loaded', 'pageCount': pages, 'ms': 1});
    await settle(tester);
    addTearDown(() async => tester.runAsync(controller.close));
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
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

void main() {
  testWidgets('the toolbar, the find bar, the notices and the failure read '
      'the package\'s texts', (tester) async {
    final rig = _Rig();
    await rig.open(tester);
    expect(find.text('3 pages'), findsOneWidget);
    for (final tip in const [
      'Select',
      'Highlight',
      'Free text',
      'Ink',
      'Image',
      'Undo',
      'Redo',
      'Zoom out',
      'Zoom in',
      'Find',
    ]) {
      expect(find.byTooltip(tip), findsOneWidget, reason: tip);
    }
    expect(find.text('Fit width'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('pdfjs-find')));
    await rig.settle(tester);
    expect(find.text('Find in document'), findsOneWidget);
    for (final tip in const [
      'Match case',
      'Whole word',
      'Previous',
      'Next',
      'Close',
    ]) {
      expect(find.byTooltip(tip), findsOneWidget, reason: tip);
    }
    await tester.enterText(
      find.byKey(const ValueKey('pdfjs-find-field')),
      'zzz',
    );
    rig.channel.send({'type': 'findCount', 'current': 0, 'total': 0});
    await rig.settle(tester);
    expect(find.text('No matches'), findsOneWidget);

    rig.channel.send({'type': 'textLayer', 'value': false});
    await rig.settle(tester);
    expect(rig.host.notices.map((n) => n.$2), [
      'This PDF has no text layer (scanned) — highlighting text, selection '
          'and search find nothing.',
    ]);

    rig.channel.send({'type': 'error', 'kind': 'open', 'message': 'Bad XRef'});
    await rig.settle(tester);
    expect(rig.controller.failure, 'could not open: Bad XRef');
    expect(find.text('could not open: Bad XRef'), findsOneWidget);
    expect(find.text('Reload'), findsOneWidget);
  });

  testWidgets('graded none, the view draws nothing', (tester) async {
    await withAuthGrades(
      {'$_package.view.pdfJsView': TomAuthState.none},
      () async {
        final rig = _Rig();
        await rig.open(tester);
        expect(find.byKey(const ValueKey('pdfjs-webview')), findsNothing);
        expect(find.text('3 pages'), findsNothing);
      },
    );
  });

  testWidgets('graded read, the page is loaded read-only and the document '
      'says so: the tools, undo and redo are greyed out under the '
      'not-permitted text; zooming and finding keep working', (tester) async {
    await withAuthGrades(
      {'$_package.view.pdfJsView': TomAuthState.read},
      () async {
        final rig = _Rig();
        await rig.open(tester);
        final c = rig.controller;
        expect(c.isReadOnly, isTrue);
        expect(c.gradeReadOnly, isTrue);
        expect(c.readOnlyTooltip, _notPermitted);
        expect(rig.channel.loads.single.queryParameters['readonly'], '1');
        expect(
          find.text('Read-only: you may not change this document.'),
          findsOneWidget,
        );
        for (final key in const ['pdfjs-tool-highlight', 'pdfjs-tool-ink']) {
          final b = _inner<IconButton>(tester, key);
          expect(b.onPressed, isNull, reason: key);
          expect(b.tooltip, _notPermitted, reason: key);
        }
        expect(_inner<IconButton>(tester, 'pdfjs-undo').tooltip, _notPermitted);

        await tester.runAsync(c.save);
        await rig.settle(tester);
        expect(
          rig.host.notices.map((n) => n.$2),
          contains('This document is read-only: use Save as copy.'),
        );
        await tester.tap(find.byTooltip('Zoom in'));
        await rig.settle(tester);
        expect(rig.channel.callNames.last, 'zoom');
        await tester.tap(find.byKey(const ValueKey('pdfjs-find')));
        await rig.settle(tester);
        expect(find.byKey(const ValueKey('pdfjs-find-field')), findsOneWidget);
      },
    );
  });

  testWidgets('a control graded none is left out; graded disabled it takes '
      'no tap and says it is not permitted', (tester) async {
    await withAuthGrades(
      {
        '$_package.toolbar.zoomInIconButton': TomAuthState.none,
        '$_package.toolbar.fitWidthButton': TomAuthState.disabled,
        '$_package.toolbar.inkIconButton': TomAuthState.disabled,
      },
      () async {
        final rig = _Rig();
        await rig.open(tester);
        expect(find.byTooltip('Zoom in'), findsNothing);
        expect(find.byTooltip('Zoom out'), findsOneWidget);
        final fit = find.widgetWithText(TextButton, 'Fit width');
        expect(tester.widget<TextButton>(fit).onPressed, isNull);
        expect(
          find.ancestor(
            of: fit,
            matching: find.byWidgetPredicate(
              (w) => w is Tooltip && w.message == _notPermitted,
            ),
          ),
          findsOneWidget,
        );
        final ink = _inner<IconButton>(tester, 'pdfjs-tool-ink');
        expect(ink.onPressed, isNull);
        expect(ink.tooltip, _notPermitted);
        expect(
          _inner<IconButton>(tester, 'pdfjs-tool-highlight').onPressed,
          isNotNull,
        );
      },
    );
  });

  testWidgets('mounted under a nested scope, the view names no package in '
      'its ids', (tester) async {
    PackageTexts.load(_package).install('host.$_package');
    final rig = _Rig(scope: 'host.$_package');
    await rig.open(tester);
    expect(find.text('3 pages'), findsOneWidget);
    expect(find.byTooltip('Zoom in'), findsOneWidget);
    expect(find.text('Fit width'), findsOneWidget);
    expect(rig.controller.texts.scopePath, 'host.$_package');
  });
}
