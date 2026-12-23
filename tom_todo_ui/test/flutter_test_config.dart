// Every test of the package runs on its own texts
// (lib/resources/tom_todo_ui_en.json), as the workspace guideline i18n.md
// section 7 asks: installed before each test under the package's name, the
// scope the package's tests construct its components in. A test that
// installs texts of its own replaces them for itself.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_todo_ui');
  // The source view and the Markdown renderer it shows (tom_file_editors),
  // made in their package's scope at the root.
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
