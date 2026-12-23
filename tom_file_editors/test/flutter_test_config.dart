import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The package's texts (`lib/resources/tom_file_editors_en.json`), mounted
/// under its name as the applications mount them (the texts and grades tests
/// construct the editors there), and also at the root, for the suites that
/// construct the editors as they are.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_file_editors');
  setUp(() => installTexts(mergeTexts([texts.mountedAt(), texts.block])));
  tearDown(clearTexts);
  await testMain();
}
