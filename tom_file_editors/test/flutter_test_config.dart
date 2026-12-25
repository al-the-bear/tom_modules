import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The package's texts (`lib/resources/tom_file_editors_en.json`), mounted
/// under its name as the applications mount them (the texts and grades tests
/// construct the editors there), and also at the root, for the suites that
/// construct the editors as they are. `tom_file_session`'s texts (the
/// session's refusals, read-only reasons and notices the editors show) are
/// mounted at the root, as the applications mount that pure-Dart library.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_file_editors');
  final session = PackageTexts.load(
    'tom_file_session',
    packageRoot: '../tom_file_session',
  );
  setUp(
    () => installTexts(
      mergeTexts([texts.mountedAt(), texts.block, session.mountedAt()]),
    ),
  );
  tearDown(clearTexts);
  await testMain();
}
