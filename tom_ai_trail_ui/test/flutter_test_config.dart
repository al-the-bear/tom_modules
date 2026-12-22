import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The package's texts, mounted under its name as the applications mount
/// them.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_ai_trail_ui');
  setUp(texts.install);
  tearDown(clearTexts);
  await testMain();
}
