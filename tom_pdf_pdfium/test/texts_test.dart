// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The engine status in the words of `lib/resources/tom_pdf_pdfium_en.json`
/// (the workspace guideline `i18n.md`): a text reference of the package,
/// read under its scope at the root wherever the editor shows it.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_pdf_editor/tom_pdf_editor.dart';
import 'package:tom_pdf_pdfium/tom_pdf_pdfium.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  /// The editor's texts, which resolve the reference.
  String shown(TomPdfEngineStatus status) =>
      status.userMessage.resolve(TomTexts(tomPdfEditorScope));

  test('each status reads the package\'s words', () {
    expect(
      shown(const TomPdfiumLibrary.found('/b/libpdfium.dylib', 'chromium/1')),
      'PDFium chromium/1 at /b/libpdfium.dylib',
    );
    expect(
      shown(const TomPdfiumLibrary.problem(TomPdfiumProblem.notFound, null)),
      'PDFium not found',
    );
    expect(
      shown(
        const TomPdfiumLibrary.problem(TomPdfiumProblem.notFound, '/b/x.so'),
      ),
      'PDFium not found at /b/x.so',
    );
    expect(
      shown(
        const TomPdfiumLibrary.problem(
          TomPdfiumProblem.versionMismatch,
          '/b/x.so',
          tag: 'chromium/7000',
        ),
      ),
      'PDFium version mismatch: /b/x.so is chromium/7000, this editor was '
      'built for $kPdfiumBindingsTag',
    );
    expect(
      shown(
        const TomPdfiumLibrary.problem(
          TomPdfiumProblem.versionMismatch,
          '/b/x.so',
        ),
      ),
      'PDFium version mismatch: /b/x.so is of an unknown release, this '
      'editor was built for $kPdfiumBindingsTag',
    );
  });

  test('the editor shows the reference under the package mounted at the '
      'root, whatever scope it was constructed in', () {
    PackageTexts.load('tom_pdf_pdfium').install();
    final status = runInScopePath(
      'host.tom_pdf_editor',
      () => const TomPdfiumLibrary.problem(TomPdfiumProblem.notFound, null),
    );
    expect(
      status.userMessage.resolve(TomTexts(TomScope.current)),
      'PDFium not found',
    );
  });
}
