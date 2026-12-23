// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Every user-visible text of `tom_pdf_pdfium` is an entry of
/// `lib/resources/tom_pdf_pdfium_en.json`, and every entry is read (the
/// workspace guideline `i18n.md`).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_pdf_pdfium/src/licenses.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _developer =
    'the developer message for the trail (TomPdfiumLibrary.message); the tab '
    'shows userMessage';
const _engine =
    'the engine\'s own error for the trail; the editor words an open failure '
    'from its PdfOpenError and shows a save failure\'s error as a runtime '
    'value';
const _licence =
    'a third-party component\'s name as Flutter\'s licence page lists it '
    '(a proper name, the LicenseRegistry package key)';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_pdf_pdfium',
      carriers: const [
        // The status message, a text reference the editor resolves.
        TextIdCarrier.call(
          r'\b_pdfiumText',
          includesKey: true,
          paramsArgument: 'params',
        ),
      ],
      allowedLiterals: [
        for (final text in const [
          'PDFium not found{}',
          'PDFium version mismatch: {} is {}, ',
          'this editor was built for {}',
        ])
          AllowedLiteral(
            file: 'lib/src/library.dart',
            text: text,
            reason: _developer,
          ),
        for (final text in const [
          'unknown error',
          'file not found or could not be opened',
          'not a PDF, or damaged',
          'password required or incorrect',
          'unsupported security scheme',
          'page not found or content error',
          'FPDF_SaveAsCopy failed',
        ])
          AllowedLiteral(
            file: 'lib/src/pdfium_worker.dart',
            text: text,
            reason: _engine,
          ),
        const AllowedLiteral(
          file: 'lib/src/pdfium_worker.dart',
          text: 'Contents',
          reason: 'a PDF annotation dictionary key',
        ),
        // Each name once; `PDFium` alone reads as no sentence.
        for (final name in {
          ...kPdfiumLicenses.values.expand((n) => n),
        }..remove('PDFium'))
          AllowedLiteral(
            file: 'lib/src/licenses.dart',
            text: name,
            reason: _licence,
          ),
      ],
    );
  });
}
