import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The package's texts, mounted under its name as the applications mount
/// them.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_ai_trail_ui');
  // The trail's Markdown renderer (tom_file_editors), made in its package's
  // scope at the root.
  final fileEditors = PackageTexts.load(
    'tom_file_editors',
    packageRoot: '../tom_file_editors',
  );
  setUp(
    () =>
        installTexts(mergeTexts([texts.mountedAt(), fileEditors.mountedAt()])),
  );
  tearDown(clearTexts);
  await testMain();
}
