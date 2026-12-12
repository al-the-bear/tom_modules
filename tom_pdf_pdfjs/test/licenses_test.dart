// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_pdf_pdfjs/tom_pdf_pdfjs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'PDFJS-NOTICE-1: every licence file of the vendored pdf.js is '
    'registered once for the licence page, pdf.js\'s Apache-2.0 first',
    () async {
      resetPdfJsLicenseRegistration();
      registerPdfJsLicenses();
      registerPdfJsLicenses();
      final entries = (await LicenseRegistry.licenses.toList())
          .where((e) => e.packages.any((p) => p.contains('pdf.js')))
          .toList();
      expect(entries, hasLength(kPdfJsLicenses.length));
      expect(entries.first.packages, ['pdf.js']);
      expect(
        entries.first.paragraphs.map((p) => p.text).join('\n'),
        contains('Apache License'),
      );
    },
  );

  test('PDFJS-NOTICE-2: the list names every licence file the vendored tree '
      'has, and there is no NOTICE file to carry', () {
    final root = Directory('third_party/pdfjs/$kPdfJsVersion');
    final files = root
        .listSync(recursive: true)
        .whereType<File>()
        .map((f) => f.path.substring(root.path.length + 1))
        .where((p) => p.split('/').last.toUpperCase().startsWith('LICENSE'))
        .toSet();
    expect(files, kPdfJsLicenses.keys.toSet());
    final notices = root
        .listSync(recursive: true)
        .where(
          (e) => e.path.split('/').last.toUpperCase().startsWith('NOTICE'),
        );
    expect(notices, isEmpty);
  });
}
