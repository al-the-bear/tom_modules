// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The package's texts (`lib/resources/tom_pdf_pdfium_en.json`) and the
/// editor's (`tom_pdf_editor`, whose controller the integration suites
/// drive), each mounted under its name as the applications mount them.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final pdfium = PackageTexts.load('tom_pdf_pdfium');
  final editor = PackageTexts.load(
    'tom_pdf_editor',
    packageRoot: '../tom_pdf_editor',
  );
  setUp(
    () => installTexts(
      mergeTexts([pdfium.mountedAt(), editor.mountedAt(), editor.block]),
    ),
  );
  tearDown(clearTexts);
  await testMain();
}
