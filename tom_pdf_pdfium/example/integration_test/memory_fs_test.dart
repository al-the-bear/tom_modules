// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// A sample PDF through an in-memory file system on the real PDFium, on
/// every platform the engine runs on (OR-13 (c)): opened through the
/// storage hook, shown, annotated, saved back over the revision read and
/// reopened. On Android and iOS PDFium is the one the build hook bundled.
///
/// `cd example && flutter test integration_test/memory_fs_test.dart -d DEVICE`
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tom_pdf_editor/tom_pdf_editor.dart';
import 'package:tom_pdf_pdfium_example/main.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(installExampleTexts);

  testWidgets('PDF-MEM-1: a sample PDF opens through an in-memory file '
      'system, is annotated and saved back through it '
      '(${Platform.operatingSystem})', (tester) async {
    final c = await openMemorySample();
    expect(
      c.host.engineStatus.isUsable,
      isTrue,
      reason: c.host.engineStatus.message,
    );
    await tester.pumpWidget(PdfExampleApp(controller: c));
    await c.open();
    await tester.pump();
    expect(c.state, TomPdfEditorState.open, reason: '${c.failure}');
    expect(c.info!.pageCount, 3);
    expect(find.byType(TomPdfEditor), findsOneWidget);

    final storage = c.storage!;
    final before = (await storage.fileSystem.read(storage.uri)).bytes;
    await c.addNote(0, 60, 60, 'on ${Platform.operatingSystem}');
    expect(c.isDirty, isTrue);
    await c.save();
    expect(c.conflict, isNull);
    expect(c.isDirty, isFalse);
    final after = (await storage.fileSystem.read(storage.uri)).bytes;
    expect(after.length, greaterThan(before.length));
    expect(after.sublist(0, before.length), before);
    final notes = await c.loadAnnotations(0);
    expect(
      notes.map((a) => a.contents),
      contains('on ${Platform.operatingSystem}'),
    );
    await tester.pump(const Duration(milliseconds: 500));
    c.dispose();
  });
}
