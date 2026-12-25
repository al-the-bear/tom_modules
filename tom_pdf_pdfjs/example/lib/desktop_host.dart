// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The example's desktop side: a host over a file on this machine, and the
/// controller `TOM_PDF_FILE` and `TOM_PDF_VIEW` ask for.
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:tom_file_session/io.dart';
import 'package:tom_pdf_editor/tom_pdf_editor.dart';
import 'package:tom_pdf_pdfjs/tom_pdf_pdfjs.dart';

/// A desktop host: the real file access.
class DesktopPdfHost implements TomPdfViewHost {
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

/// `TOM_PDF_FILE`: the PDF to open; `TOM_PDF_VIEW`: the mode, `components`
/// (the default), `integrated` or `full`. `null` without `TOM_PDF_FILE`.
TomPdfJsController? controllerFromEnvironment() {
  final path = Platform.environment['TOM_PDF_FILE'];
  if (path == null) return null;
  final view = Platform.environment['TOM_PDF_VIEW'] ?? 'components';
  final mode = TomPdfJsMode.values.firstWhere(
    (m) => view == m.name,
    orElse: () => TomPdfJsMode.components,
  );
  return TomPdfJsController(DesktopPdfHost(path), mode: mode);
}
