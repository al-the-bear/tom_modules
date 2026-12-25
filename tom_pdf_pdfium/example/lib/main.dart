// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The PDF editor on the real PDFium library: on a desktop from the
/// binaries layer (`TOM_PDF_FILE=<a pdf> flutter run -d macos`), on Android
/// and iOS bundled into the app by `tom_pdf_pdfium`'s build hook. Without
/// `TOM_PDF_FILE` (always on a phone) it opens a sample PDF it makes,
/// through an in-memory file system and the storage hook. The pdf.js view
/// has its own example (`tom_pdf_pdfjs/example`).
library;

import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomTextResourceProvider;
import 'package:tom_file_session/io.dart';
import 'package:tom_file_session/tom_file_session.dart' show TomDocumentStorage;
import 'package:tom_file_system/tom_file_system.dart' show TomMemoryFileSystem;
import 'package:tom_pdf_editor/testing.dart' show buildSamplePdf;
import 'package:tom_pdf_editor/tom_pdf_editor.dart';
import 'package:tom_pdf_pdfium/tom_pdf_pdfium.dart';

/// The example's host: the PDFium the locator finds (the binaries layer on
/// a desktop, the app's own on Android and iOS), the real file access.
class DesktopPdfHost implements TomPdfEditorHost {
  DesktopPdfHost(this.filePath, {this.onLink});

  @override
  final String filePath;

  /// Called for every external link.
  final void Function(String url)? onLink;

  @override
  String get name => filePath.split('/').last;

  @override
  String get authorName => Platform.environment['USER'] ?? 'user';

  @override
  TomBinaryFiles get files => const TomBinaryFileAccess();

  @override
  TomPdfiumLibrary get engineStatus => const TomPdfiumLocator().locate();

  @override
  Future<TomPdfEngine> startEngine(TomPdfiumLibrary library) =>
      PdfiumEngine.acquire(library.path!);

  @override
  void notice(BuildContext context, String message, {required String kind}) {
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void openLink(String url) => onLink?.call(url);

  @override
  void historyChanged() {}
}

/// Installs the texts `buildkit :tom-resources` assembled for the example
/// (`tom_pdf_editor`'s and `tom_pdf_pdfium`'s, each mounted under its name).
Future<void> installExampleTexts() async {
  final json = await rootBundle.loadString(
    'assets/resources/tom_pdf_pdfium_example_en.json',
  );
  TomTextResourceProvider.setAppResourceProvider(
    TomTextResourceProvider.from(jsonDecode(json) as Map<String, dynamic>),
  );
}

/// `TOM_PDF_FILE`: the PDF to open; without it the sample in memory.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await installExampleTexts();
  final path = Platform.environment['TOM_PDF_FILE'];
  if (path != null) {
    runApp(PdfExampleApp(path: path));
    return;
  }
  final controller = await openMemorySample();
  runApp(PdfExampleApp(controller: controller));
  await controller.open();
}

/// The sample PDF ([buildSamplePdf]) in a new in-memory file system, at
/// `memory:/docs/sample.pdf`, and a controller over it through the storage
/// hook: no file of this machine is read or written.
Future<TomPdfEditorController> openMemorySample({int pages = 3}) async {
  final memory = TomMemoryFileSystem(root: Uri.parse('memory:/'));
  final uri = memory.uriOf('docs/sample.pdf');
  await memory.write(uri, buildSamplePdf(pages: pages));
  return TomPdfEditorController(
    // The host's own path and files stay unused: the storage decides.
    DesktopPdfHost('sample.pdf'),
    storage: TomDocumentStorage(fileSystem: memory, uri: uri),
  );
}

/// The app: one editor over [path].
class PdfExampleApp extends StatefulWidget {
  const PdfExampleApp({super.key, this.path, this.controller});

  /// The PDF to open.
  final String? path;

  /// A controller from outside (the integration test).
  final TomPdfEditorController? controller;

  @override
  State<PdfExampleApp> createState() => _PdfExampleAppState();
}

class _PdfExampleAppState extends State<PdfExampleApp> {
  TomPdfEditorController? _controller;

  @override
  void initState() {
    super.initState();
    _controller =
        widget.controller ??
        (widget.path == null
            ? null
            : (TomPdfEditorController(DesktopPdfHost(widget.path!))..open()));
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      body: _controller == null
          ? const Center(child: Text('Set TOM_PDF_FILE to a PDF.'))
          : TomPdfEditor(controller: _controller!),
    ),
  );
}
