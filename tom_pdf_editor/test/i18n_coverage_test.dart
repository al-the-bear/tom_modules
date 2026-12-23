// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Every user-visible text of `tom_pdf_editor` is an entry of
/// `lib/resources/tom_pdf_editor_en.json`, and every entry is read (the
/// workspace guideline `i18n.md`).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The fakes of `testing.dart`: test-only words, never shown in an
/// application.
const _testing = 'test-only fake (testing.dart), never shown in an application';

/// The sample PDF's objects (`testing.dart`): PDF syntax.
const _pdfSyntax = 'PDF syntax of the test-only sample PDF (testing.dart)';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_pdf_editor',
      carriers: const [
        // Notices, history labels, tooltips and counts, read through a
        // TomTexts captured under the editor's or the controller's scope.
        TextIdCarrier.call(
          r'\b_?texts\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
        TextIdCarrier.call(
          r'\b_?texts\.count',
          paramsArgument: 'params',
          implicitParams: {'count'},
        ),
        // The controller's failures, resolved where they are shown.
        TextIdCarrier.call(
          r'\bTomPdfText',
          includesKey: true,
          paramsArgument: 'params',
        ),
      ],
      nonUserCalls: const [
        // The debug trail's error reports.
        r'^pdf(Editor)?Report$',
      ],
      allowedLiterals: const [
        AllowedLiteral(
          file: 'lib/src/pdf_editor_trail.dart',
          text: '(information collector failed: {})',
          reason: 'trail output',
        ),
        AllowedLiteral(
          file: 'lib/src/testing/fake_engine.dart',
          text: 'file not found',
          reason: _testing,
        ),
        AllowedLiteral(
          file: 'lib/src/testing/fake_engine.dart',
          text: 'password required or incorrect',
          reason: _testing,
        ),
        AllowedLiteral(
          file: 'lib/src/testing/fake_host.dart',
          text: 'fake engine',
          reason: _testing,
        ),
        AllowedLiteral(
          file: 'lib/src/testing/fake_host.dart',
          text: 'Test Author',
          reason: _testing,
        ),
        AllowedLiteral(
          file: 'lib/src/testing/sample_pdf.dart',
          text: 'Tom sample page',
          reason: _testing,
        ),
        AllowedLiteral(
          file: 'lib/src/testing/sample_pdf.dart',
          text: 'at least 1',
          reason: _testing,
        ),
        AllowedLiteral(
          file: 'lib/src/testing/sample_pdf.dart',
          text: '<< /Type /Catalog /Pages 2 0 R >>',
          reason: _pdfSyntax,
        ),
        AllowedLiteral(
          file: 'lib/src/testing/sample_pdf.dart',
          text: '<< /Type /Pages /Kids [{}] /Count {} >>',
          reason: _pdfSyntax,
        ),
        AllowedLiteral(
          file: 'lib/src/testing/sample_pdf.dart',
          text: '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
          reason: _pdfSyntax,
        ),
        AllowedLiteral(
          file: 'lib/src/testing/sample_pdf.dart',
          text: 'BT /F1 24 Tf 72 760 Td ({}) Tj ET',
          reason: _pdfSyntax,
        ),
        AllowedLiteral(
          file: 'lib/src/testing/sample_pdf.dart',
          text: '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] ',
          reason: _pdfSyntax,
        ),
        AllowedLiteral(
          file: 'lib/src/testing/sample_pdf.dart',
          text: 'trailer\n<< /Size {} /Root 1 0 R >>\n',
          reason: _pdfSyntax,
        ),
      ],
    );
  });
}
