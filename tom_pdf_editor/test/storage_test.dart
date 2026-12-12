// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The storage hook (`TomDocumentStorage`): a file of an application's file
/// system that has no path on this machine is read and saved through it.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_file_session/tom_file_session.dart';
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_pdf_editor/testing.dart';
import 'package:tom_pdf_editor/tom_pdf_editor.dart';

const _a4 = PdfPageSize(595, 842);

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

class _Rig {
  _Rig() {
    engine = FakePdfEngine({
      FakePdfEngine.bytesKey(_bytes('%PDF-original')): FakePdfDocument(
        pages: List.filled(3, _a4),
      ),
    });
    host = FakePdfEditorHost(
      // The host's own path and files: never used with a storage.
      filePath: '/nowhere/unused.pdf',
      files: MemoryBinaryFiles(),
      engine: engine,
    );
  }

  final fs = TomMemoryFileSystem(root: Uri.parse('memory:/'));
  late final Uri uri = fs.uriOf('docs/report.pdf');
  late final FakePdfEngine engine;
  late final FakePdfEditorHost host;

  Future<TomPdfEditorController> open() async {
    await fs.write(uri, _bytes('%PDF-original'));
    final controller = TomPdfEditorController(
      host,
      storage: TomDocumentStorage(fileSystem: fs, uri: uri),
    );
    await controller.open();
    return controller;
  }

  Future<String> text() async => utf8.decode((await fs.read(uri)).bytes);
}

void main() {
  group('PDF-STORE the storage hook', () {
    test('PDF-STORE-1: a file without a local path opens from its bytes, '
        'read through the file system', () async {
      final rig = _Rig();
      final c = await rig.open();
      expect(c.state, TomPdfEditorState.open);
      expect(c.info!.pageCount, 3);
      expect(c.filePath, 'docs/report.pdf');
      expect(c.name, 'report.pdf');
      expect(c.files, isA<TomFileSystemBinaryFiles>());
      expect(rig.engine.calls, contains('openBytes 13'));
      expect(c.isReadOnly, isFalse);
    });

    test('PDF-STORE-2: a save is written back through the file system over '
        'the revision read; no temporary file is left', () async {
      final rig = _Rig();
      final c = await rig.open();
      await c.save();
      expect(c.conflict, isNull);
      expect(await rig.text(), '%PDF-saved-1');
      expect(c.state, TomPdfEditorState.open, reason: 'reopened');
      final names = [
        for (final e in await rig.fs.list(rig.fs.uriOf('docs'))) e.name,
      ];
      expect(names, ['report.pdf']);
    });

    test('PDF-STORE-3: a file changed in the file system since it was read '
        'is a conflict; Keep mine replaces it', () async {
      final rig = _Rig();
      final c = await rig.open();
      await rig.fs.write(rig.uri, _bytes('%PDF-theirs'));
      await c.save();
      expect(c.conflict, isNotNull);
      expect(await rig.text(), '%PDF-theirs');
      rig.engine.documents[FakePdfEngine.bytesKey(_bytes('%PDF-saved-1'))] =
          FakePdfDocument(pages: List.filled(3, _a4));
      await c.keepMine();
      expect(await rig.text(), '%PDF-saved-1');
      expect(c.conflict, isNull);
    });
  });
}
