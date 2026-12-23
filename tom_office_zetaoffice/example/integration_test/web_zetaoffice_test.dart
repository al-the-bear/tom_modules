// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The web route (FQ-4 (b)) in Chrome: ZetaOffice loaded from allotropia's
/// CDN in an iframe opens a DOCX of an in-memory file system, edits it and
/// saves it back through the file system; when ZetaOffice fails (it cannot
/// load, it ends in use) the tab says so and the file's download works.
///
/// Needs the network (cdn.zetaoffice.net), a cross-origin isolated page and
/// chromedriver on port 4444:
/// `flutter drive --driver=test_driver/integration_test.dart
/// --target=integration_test/web_zetaoffice_test.dart -d web-server
/// --browser-name=chrome --headless --cross-origin-isolation`.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tom_file_session/tom_file_session.dart'
    show TomFileRevisionContent;
import 'package:tom_office_editor/tom_office_editor.dart'
    show TomOfficeSaveOutcome;
import 'package:tom_office_zetaoffice/web.dart';
import 'package:tom_office_zetaoffice_example/example_texts.dart';
import 'package:tom_office_zetaoffice_example/web_main.dart';

/// What the page said last (for a failure's message).
final _said = <String>[];

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(installExampleTexts);
  kZetaOfficeDebug = true;

  Future<void> waitFor(
    WidgetTester tester,
    TomZetaOfficeController c,
    bool Function() done,
    String what, {
    Duration timeout = const Duration(minutes: 3),
  }) async {
    final end = DateTime.now().add(timeout);
    while (!done()) {
      if (DateTime.now().isAfter(end)) {
        fail(
          'timed out waiting for $what (${c.state.name}, ${c.error}, '
          'status "${c.statusText}"; the page last said: ${_said.join(' | ')})',
        );
      }
      await tester.pump(const Duration(milliseconds: 250));
    }
  }

  /// The document text of a DOCX.
  String docxText(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);
    final document = archive.findFile('word/document.xml')!;
    return utf8.decode(document.content as List<int>);
  }

  Future<TomZetaOfficeController> open(
    WidgetTester tester, {
    String? cdn,
    required List<(String, int)> downloads,
  }) async {
    // The browser download is recorded, then runs for real.
    final c = await openWebSample(
      cdn: cdn,
      fileDownload: (name, bytes) async {
        downloads.add((name, bytes.length));
        await zetaOfficeBrowserDownload(name, bytes);
      },
    );
    addTearDown(() async {
      await c.close();
      c.dispose();
    });
    _said.clear();
    c.pageMessagesForTest.listen((m) {
      _said.add('${m['type']}: ${m['text'] ?? m['code'] ?? ''}');
      if (_said.length > 12) _said.removeAt(0);
    });
    await tester.pumpWidget(ZetaOfficeWebExampleApp(controller: c));
    await c.prepare();
    await tester.pump();
    return c;
  }

  testWidgets('ZETA-WEB-1: a DOCX of an in-memory file system opens in '
      'ZetaOffice from the CDN, is edited and saved back through the file '
      'system', (tester) async {
    TomZetaOfficeWebFiles.resetAgreement();
    final downloads = <(String, int)>[];
    final c = await open(tester, downloads: downloads);
    // Nothing is loaded before the user agrees; the prompt names the size.
    expect(c.state, TomZetaOfficeState.needsDownload);
    expect(c.files.keptByBrowser, isTrue);
    expect(find.textContaining('52.5 MB'), findsWidgets);
    expect(c.pageUri, isNull);
    await c.download(); // the user agrees
    await waitFor(
      tester,
      c,
      () =>
          c.state == TomZetaOfficeState.open ||
          c.state == TomZetaOfficeState.failed,
      'ZetaOffice to show the document',
    );
    expect(c.state, TomZetaOfficeState.open, reason: c.error);
    expect(c.kind, 'text');
    expect(
      c.pageUri!.queryParameters['zeta'],
      TomZetaOfficeWebFiles.defaultCdn,
    );
    expect(c.pageUri!.queryParameters['doc'], startsWith('blob:'));
    expect(await c.readForTest(), contains(kWebSampleText));

    await c.editForTest('Edited on the web. ');
    await waitFor(tester, c, () => c.isDirty, 'the edit to make it dirty');
    final storage = c.storage!;
    final before = await storage.fileSystem.read(storage.uri);
    final outcome = await c.save();
    expect(outcome, TomOfficeSaveOutcome.saved);
    expect(c.isDirty, isFalse);
    final after = await storage.fileSystem.read(storage.uri);
    expect(after.revision.sameContent(before.revision), isFalse);
    expect(docxText(after.bytes), contains('Edited on the web.'));
    expect(docxText(after.bytes), contains(kWebSampleText));
    expect(downloads, isEmpty);
  });

  testWidgets('ZETA-WEB-2: ZetaOffice ending in use is reported; the tab '
      'offers the file, whose download works', (tester) async {
    final downloads = <(String, int)>[];
    final c = await open(tester, downloads: downloads);
    // Agreed in ZETA-WEB-1: it starts at once.
    await waitFor(
      tester,
      c,
      () =>
          c.state == TomZetaOfficeState.open ||
          c.state == TomZetaOfficeState.failed,
      'ZetaOffice to show the document',
    );
    expect(c.state, TomZetaOfficeState.open, reason: c.error);
    // What a WebAssembly trap does: an uncaught RuntimeError.
    await c.runInPageForTest(
      "setTimeout(() => { throw new WebAssembly.RuntimeError('unreachable'); });",
    );
    await waitFor(
      tester,
      c,
      () => c.state == TomZetaOfficeState.failed,
      'the tab to report the end',
      timeout: const Duration(seconds: 30),
    );
    expect(c.error, contains('ZetaOffice stopped while showing sample.docx'));
    await tester.pump();
    expect(find.text('Download sample.docx'), findsOneWidget);
    await tester.tap(find.text('Download sample.docx'));
    await waitFor(
      tester,
      c,
      () => downloads.isNotEmpty,
      'the download',
      timeout: const Duration(seconds: 10),
    );
    expect(downloads.single.$1, 'sample.docx');
    expect(downloads.single.$2, greaterThan(100));
  });

  testWidgets('ZETA-WEB-3: ZetaOffice that cannot be loaded is reported; the '
      'tab offers the file', (tester) async {
    final downloads = <(String, int)>[];
    final c = await open(
      tester,
      cdn: 'https://cdn.zetaoffice.net/no-such-release/',
      downloads: downloads,
    );
    await waitFor(
      tester,
      c,
      () => c.state == TomZetaOfficeState.failed,
      'the load to fail',
      timeout: const Duration(minutes: 1),
    );
    expect(c.error, contains('could not be loaded'));
    await tester.pump();
    expect(find.text('Download sample.docx'), findsOneWidget);
    expect(await c.downloadFile(), isTrue);
    expect(downloads.single.$1, 'sample.docx');
  });
}
