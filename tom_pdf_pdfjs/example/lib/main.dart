// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The pdf.js view in a window or a browser tab. On a desktop
/// `TOM_PDF_FILE=<a pdf> TOM_PDF_VIEW=components|integrated|full
/// flutter run -d macos` opens a file of this machine; without
/// `TOM_PDF_FILE` (always in a browser: `flutter run -d chrome`) it opens a
/// sample PDF it makes, through an in-memory file system and the storage
/// hook. The PDFium editor has its own example (`tom_pdf_pdfium/example`).
library;

import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomTextResourceProvider;
import 'package:tom_file_session/tom_file_session.dart';
import 'package:tom_file_system/tom_file_system.dart' show TomMemoryFileSystem;
import 'package:tom_pdf_editor/testing.dart' show buildSamplePdf;
import 'package:tom_pdf_editor/tom_pdf_editor.dart';
import 'package:tom_pdf_pdfjs/tom_pdf_pdfjs.dart';

import 'desktop_host.dart'
    if (dart.library.js_interop) 'src/no_environment.dart'
    show controllerFromEnvironment;

/// A host for a document of an in-memory file system: its files are the
/// file system's.
class MemoryPdfHost implements TomPdfViewHost {
  MemoryPdfHost(this.storage);

  /// Where the document is.
  final TomDocumentStorage storage;

  @override
  String get filePath => storage.path;

  @override
  String get name => storage.name;

  @override
  String get authorName => 'user';

  @override
  TomBinaryFiles get files => TomFileSystemBinaryFiles(storage.fileSystem);

  @override
  void notice(BuildContext context, String message, {required String kind}) {
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void openLink(String url) {}

  @override
  void historyChanged() {}
}

/// The sample PDF ([buildSamplePdf]) in a new in-memory file system, at
/// `memory:/docs/sample.pdf`, and a controller over it through the storage
/// hook: no file of this machine is read or written.
Future<TomPdfJsController> openMemorySample({int pages = 3}) async {
  final memory = TomMemoryFileSystem(root: Uri.parse('memory:/'));
  final uri = memory.uriOf('docs/sample.pdf');
  await memory.write(uri, buildSamplePdf(pages: pages));
  final storage = TomDocumentStorage(fileSystem: memory, uri: uri);
  return TomPdfJsController(MemoryPdfHost(storage), storage: storage);
}

/// Installs the texts `buildkit :tom-resources` assembled for the example
/// (`tom_pdf_pdfjs`'s and `tom_pdf_editor`'s, each mounted under its name).
Future<void> installExampleTexts() async {
  final json = await rootBundle.loadString(
    'assets/resources/tom_pdf_pdfjs_example_en.json',
  );
  TomTextResourceProvider.setAppResourceProvider(
    TomTextResourceProvider.from(jsonDecode(json) as Map<String, dynamic>),
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await installExampleTexts();
  // `?trail` in the page's address: the editor's debug trail in the
  // browser's console.
  if (Uri.base.queryParameters.containsKey('trail')) kPdfEditorDebug = true;
  runApp(
    PdfJsExampleApp(
      controller: controllerFromEnvironment() ?? await openMemorySample(),
    ),
  );
}

/// The app with the pdf.js view over [controller]'s file.
class PdfJsExampleApp extends StatelessWidget {
  const PdfJsExampleApp({super.key, required this.controller});

  /// The pdf.js view's controller.
  final TomPdfJsController controller;

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(body: TomPdfJsView(controller: controller)),
  );
}
