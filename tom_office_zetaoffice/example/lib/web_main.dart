// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// ZetaOffice in a browser (FQ-4 (b)): a sample DOCX this app makes, in an
/// in-memory file system, opened through the storage hook in ZetaOffice
/// loaded from allotropia's CDN in an iframe; the file's download as the
/// fallback.
///
/// The page must be cross-origin isolated:
/// `flutter run -d chrome -t lib/web_main.dart
/// --web-header=Cross-Origin-Opener-Policy=same-origin
/// --web-header=Cross-Origin-Embedder-Policy=require-corp`.
/// `?trail` in the address turns on the debug trail; `?cdn=<address>` loads
/// ZetaOffice from another address.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_file_session/tom_file_session.dart';
import 'package:tom_file_system/tom_file_system.dart' show TomMemoryFileSystem;
import 'package:tom_office_editor/tom_office_editor.dart';
import 'package:tom_office_zetaoffice/web.dart';
import 'package:tom_ui_support/tom_ui_support.dart';

import 'example_texts.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await installExampleTexts();
  final query = Uri.base.queryParameters;
  if (query.containsKey('trail')) kZetaOfficeDebug = true;
  final controller = await openWebSample(cdn: query['cdn']);
  runApp(ZetaOfficeWebExampleApp(controller: controller));
  await controller.prepare();
}

/// The text of the sample's first paragraph.
const kWebSampleText = 'Tom ZetaOffice sample';

/// A small, valid DOCX made here (nothing of anyone else's): one paragraph
/// saying [text].
Uint8List buildSampleDocx({String text = kWebSampleText}) {
  const types =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
      '</Types>';
  const rels =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
      '</Relationships>';
  final escaped = const HtmlEscape(HtmlEscapeMode.element).convert(text);
  final document =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
      '<w:body><w:p><w:r><w:t>$escaped</w:t></w:r></w:p></w:body>'
      '</w:document>';
  final archive = Archive()
    ..addFile(ArchiveFile.string('[Content_Types].xml', types))
    ..addFile(ArchiveFile.string('_rels/.rels', rels))
    ..addFile(ArchiveFile.string('word/document.xml', document));
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

/// The sample in a new in-memory file system at `memory:/docs/sample.docx`
/// and a controller over it through the storage hook, ZetaOffice from [cdn]
/// (default allotropia's), [fileDownload] as the fallback (default the
/// browser's download).
Future<TomZetaOfficeController> openWebSample({
  String? cdn,
  Future<void> Function(String name, Uint8List bytes)? fileDownload,
}) async {
  final memory = TomMemoryFileSystem(root: Uri.parse('memory:/'));
  final uri = memory.uriOf('docs/sample.docx');
  await memory.write(uri, buildSampleDocx());
  final storage = TomDocumentStorage(fileSystem: memory, uri: uri);
  return TomZetaOfficeController(
    host: WebExampleHost(storage),
    storage: storage,
    files: TomZetaOfficeWebFiles(cdn: cdn ?? TomZetaOfficeWebFiles.defaultCdn),
    serving: TomZetaOfficeWebServing(),
    fileDownload: fileDownload ?? zetaOfficeBrowserDownload,
  );
}

/// The app: one ZetaOffice tab with Save, Undo and Redo above it.
class ZetaOfficeWebExampleApp extends StatelessWidget {
  /// The app over [controller].
  const ZetaOfficeWebExampleApp({super.key, required this.controller});

  /// The tab.
  final TomZetaOfficeController controller;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'ZetaOffice',
    home: ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: Text(controller.name),
          actions: [
            IconButton(
              tooltip: 'Undo',
              onPressed: controller.canUndo
                  ? () => unawaited(controller.undo())
                  : null,
              icon: const Icon(Icons.undo),
            ),
            IconButton(
              tooltip: 'Redo',
              onPressed: controller.canRedo
                  ? () => unawaited(controller.redo())
                  : null,
              icon: const Icon(Icons.redo),
            ),
            IconButton(
              key: const ValueKey('example-save'),
              tooltip: 'Save',
              onPressed: controller.state == TomZetaOfficeState.open
                  ? () => unawaited(controller.save())
                  : null,
              icon: const Icon(Icons.save_outlined),
            ),
            IconButton(
              tooltip: 'Download the file',
              onPressed: () => unawaited(controller.downloadFile()),
              icon: const Icon(Icons.download_outlined),
            ),
          ],
        ),
        body: TomZetaOfficeView(controller: controller),
      ),
    ),
  );
}

/// The office editor's host in the browser: the file is the storage's.
/// ZetaOffice starts no helper.
class WebExampleHost implements TomOfficeEditorHost {
  /// The host of [storage]'s file.
  WebExampleHost(this.storage);

  /// Where the file is.
  final TomDocumentStorage storage;

  @override
  String get filePath => storage.path;

  @override
  String get name => storage.name;

  @override
  TomBinaryFiles get files => TomFileSystemBinaryFiles(storage.fileSystem);

  @override
  final TomOfficeHelperLauncher helper = const _NoHelper();

  @override
  void notice(BuildContext context, String message, {required String kind}) =>
      tomShowNotice(
        ScaffoldMessenger.maybeOf(context),
        kind: kind,
        message: message,
      );

  @override
  void openLink(String url) {}

  @override
  void historyChanged() {}

  @override
  Future<String?> pickImage() async => null;
}

/// No helper: ZetaOffice runs in the iframe.
class _NoHelper implements TomOfficeHelperLauncher {
  const _NoHelper();

  @override
  LibreOfficeInstallation get installation =>
      const LibreOfficeInstallation(state: LibreOfficeState.missing);

  @override
  Future<TomOfficeHelperChannel> start({required String documentPath}) =>
      Future.error(StateError('ZetaOffice starts no helper'));
}
