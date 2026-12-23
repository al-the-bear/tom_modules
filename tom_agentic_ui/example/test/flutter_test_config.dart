import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// `tom_agentic_ui`'s texts mounted under the scope the example constructs
/// its views in (`tom_agentic_ui`), as its assembled resource file holds
/// them.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_agentic_ui', packageRoot: '..');
  setUp(() => installTexts(texts.mountedAt()));
  tearDown(clearTexts);
  await testMain();
}
