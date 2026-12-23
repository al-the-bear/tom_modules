// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Every protectable element of `tom_pdf_editor` is declared in
/// `lib/resources/tom_pdf_editor_auth.json`, and every declaration is used
/// (the workspace guideline `ui_authorization.md`).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_pdf_editor',
      carriers: const [
        // The grades the editor asks beside its components' own.
        TextIdCarrier.call(r'\b_?texts\.grade'),
        TextIdCarrier.call(r'\b_?texts\.text', includesKey: true),
        TextIdCarrier.call(r'\b_?texts\.count'),
        TextIdCarrier.call(r'\bTomPdfText', includesKey: true),
      ],
    );
  });
}
