// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// `tom_pdf_pdfium` shows no interactive element of its own (the editor it
/// drives is `tom_pdf_editor`'s), so it declares none (the workspace
/// guideline `ui_authorization.md`).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_pdf_pdfium',
      carriers: const [TextIdCarrier.call(r'\b_pdfiumText', includesKey: true)],
    );
  });
}
