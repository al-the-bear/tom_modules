import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The package's texts under its name at the root, where the controls read
/// them wherever they are shown (every host mounts them there).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_ui_controls');
  setUp(texts.install);
  tearDown(clearTexts);
  await testMain();
}
