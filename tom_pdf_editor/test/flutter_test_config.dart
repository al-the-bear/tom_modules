// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The package's texts (`lib/resources/tom_pdf_editor_en.json`), mounted
/// under its name as the applications mount them (the editor and its
/// controller read them there, also when a suite constructs them outside any
/// scope), and also at the root.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_pdf_editor');
  setUp(() => installTexts(mergeTexts([texts.mountedAt(), texts.block])));
  tearDown(clearTexts);
  await testMain();
}
