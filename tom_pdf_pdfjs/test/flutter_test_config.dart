// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The package's texts (`lib/resources/tom_pdf_pdfjs_en.json`), mounted under
/// its name as the applications mount them (the view and its controller read
/// them there, also when a suite constructs them outside any scope), and also
/// at the root; with them the texts of `tom_pdf_editor`, whose bars the view
/// shows.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_pdf_pdfjs');
  final editor = PackageTexts.load(
    'tom_pdf_editor',
    packageRoot: '../tom_pdf_editor',
  );
  setUp(
    () => installTexts(
      mergeTexts([texts.mountedAt(), texts.block, editor.mountedAt()]),
    ),
  );
  tearDown(clearTexts);
  await testMain();
}
