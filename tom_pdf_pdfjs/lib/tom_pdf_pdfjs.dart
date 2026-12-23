// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The pdf.js view: [TomPdfJsView] (pdf.js in the workspace's webview fork),
/// its [TomPdfJsController] and the bridge's [TomPdfJsChannel], in the three
/// modes of [TomPdfJsMode]. pdf.js is vendored (`third_party/pdfjs/`); a
/// [TomPdfJsContent] delivers it with the document: on a desktop the local
/// content server (`package:tom_pdf_pdfjs/io.dart`), in a browser the
/// application's own assets (the `components` mode). The host is
/// `package:tom_pdf_editor`'s `TomPdfViewHost`. pdf.js's notices ship with
/// its assets and go on the application's licence page
/// ([registerPdfJsLicenses]).
library;

export 'src/assets.dart';
export 'src/channel.dart';
export 'src/content.dart';
export 'src/controller.dart';
export 'src/licenses.dart';
export 'src/pdfjs_texts.dart';
export 'src/view.dart';
