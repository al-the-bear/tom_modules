import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The package's texts, mounted at the root under its name as every
/// application mounts them.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_mermaid_view');
  setUp(texts.install);
  tearDown(clearTexts);
  await testMain();
}
