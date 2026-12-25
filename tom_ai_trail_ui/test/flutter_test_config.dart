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
  // A run error's cause, worded by tom_tool_installer_ui in its package's
  // scope at the root.
  final installer = PackageTexts.load(
    'tom_tool_installer_ui',
    packageRoot: '../tom_tool_installer_ui',
  );
  setUp(
    () => installTexts(
      mergeTexts([
        texts.mountedAt(),
        fileEditors.mountedAt(),
        installer.mountedAt(),
      ]),
    ),
  );
  tearDown(clearTexts);
  await testMain();
}
