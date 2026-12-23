// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Every user-visible text of `tom_pdf_pdfjs` is an entry of
/// `lib/resources/tom_pdf_pdfjs_en.json`, and every entry is read (the
/// workspace guideline `i18n.md`).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_pdf_pdfjs/tom_pdf_pdfjs.dart' show kPdfJsLicenses;
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _html = 'markup of the host page made from pdf.js\'s viewer.html';
const _licence =
    'a third-party component\'s name as Flutter\'s licence page lists it '
    '(a proper name, the LicenseRegistry package key)';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_pdf_pdfjs',
      carriers: const [
        // Notices, tooltips and counts, read through a TomTexts captured
        // under the view's or the controller's scope.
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
        r'^pdfReport$',
      ],
      allowedLiterals: [
        for (final text in const [
          '<script src="viewer.mjs" type="module"></script>',
          '<link rel="stylesheet" href="viewer.css" />',
          '<script src="forge/options.js"></script>\n  {}\n',
          '  <script src="forge/generic.mjs" type="module"></script>',
          '{}\n    <link rel="stylesheet" href="forge/read_only.css" />',
        ])
          AllowedLiteral(
            file: 'lib/src/controller.dart',
            text: text,
            reason: _html,
          ),
        const AllowedLiteral(
          file: 'lib/src/view.dart',
          text: 'pdf.js find',
          reason: 'a focus node\'s debug label',
        ),
        // Each name once; `pdf.js` alone reads as no sentence.
        for (final name in {
          ...kPdfJsLicenses.values.expand((n) => n),
        }..remove('pdf.js'))
          AllowedLiteral(
            file: 'lib/src/licenses.dart',
            text: name,
            reason: _licence,
          ),
      ],
    );
  });
}
