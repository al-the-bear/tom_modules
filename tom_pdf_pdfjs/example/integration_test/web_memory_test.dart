// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The web route (OR-13 (c)): in a browser, a sample PDF of an in-memory
/// file system opens in pdf.js — served from the application's own assets,
/// the document a blob URL of its bytes — and a save comes back as a blob
/// and is written through the file system over the revision read.
///
/// Run with chromedriver listening on port 4444:
/// `flutter drive --driver=test_driver/integration_test.dart
/// --target=integration_test/web_memory_test.dart -d chrome`
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tom_pdf_pdfjs/tom_pdf_pdfjs.dart';
import 'package:tom_pdf_pdfjs_example/main.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(installExampleTexts);

  late TomPdfJsController c;
  String state() => '${c.state.name}, ${c.failure}';

  Future<void> waitFor(
    WidgetTester tester,
    bool Function() done,
    String what,
  ) async {
    final end = DateTime.now().add(const Duration(seconds: 60));
    while (!done()) {
      if (DateTime.now().isAfter(end)) {
        fail('timed out waiting for $what (${state()})');
      }
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('PDFJS-WEB-1: a sample PDF of an in-memory file system opens '
      'in the browser and is saved back through it', (tester) async {
    c = await openMemorySample();
    expect(c.content, isNot(isA<TomPdfJsOfflineContent>()));
    expect(c.content.servesGenericPages, isFalse);
    expect(c.mode, TomPdfJsMode.components);
    await tester.pumpWidget(PdfJsExampleApp(controller: c));
    await waitFor(
      tester,
      () => c.state == TomPdfJsState.open || c.state == TomPdfJsState.failed,
      'the document to open',
    );
    expect(c.state, TomPdfJsState.open, reason: '${c.failure}');
    expect(c.pageCount, 3);
    expect(c.documentUri!.scheme, 'blob');
    expect(c.hasTextLayer, isNot(isFalse));

    final storage = c.storage!;
    final before = await storage.fileSystem.read(storage.uri);
    await c.save();
    await waitFor(tester, () => c.generation == 1, 'the reopen after saving');
    expect(c.conflict, isNull);
    final after = await storage.fileSystem.read(storage.uri);
    expect(String.fromCharCodes(after.bytes.take(5)), '%PDF-');
    expect(after.revision, isNot(same(before.revision)));
    await waitFor(tester, () => c.state == TomPdfJsState.open, 'the reopen');
    expect(c.pageCount, 3);
  });
}
