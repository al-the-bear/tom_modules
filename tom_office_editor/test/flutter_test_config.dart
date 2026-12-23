import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The package's texts (`lib/resources/tom_office_editor_en.json`), mounted
/// under its name as the applications mount them (the texts and grades tests
/// construct the editor there), and also at the root, for the suites that
/// construct the editor as they are (it reads the package's scope at the
/// root then, `tom_office_editor`, which the mount under its name covers).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_office_editor');
  // The detection view words a damaged copy's reason with the install help's
  // texts (tom_tool_installer_ui), read under that package's name at the root.
  final installer = PackageTexts.load(
    'tom_tool_installer_ui',
    packageRoot: '../tom_tool_installer_ui',
  );
  setUp(
    () => installTexts(
      mergeTexts([texts.mountedAt(), texts.block, installer.mountedAt()]),
    ),
  );
  tearDown(clearTexts);
  await testMain();
}
