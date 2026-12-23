import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The package's texts (`lib/resources/tom_agentic_ui_en.json`), mounted
/// under its name as the applications mount them (the views and controllers
/// read them there, or under the package's own scope at the root when they
/// are constructed outside any scope), and also at the root.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_agentic_ui');
  setUp(() => installTexts(mergeTexts([texts.mountedAt(), texts.block])));
  tearDown(clearTexts);
  await testMain();
}
