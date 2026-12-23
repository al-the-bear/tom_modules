// Every test of the package runs on its own texts
// (lib/resources/tom_storage_ui_en.json), as the workspace guideline i18n.md
// section 7 asks: installed before each test under the package's name, the
// scope the package's tests construct the dialogs in, beside the token
// prompt's. A test that installs texts of its own replaces them for
// itself.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_storage_ui');
  // The token prompt a remote step raises is tom_credentials_ui's, made in
  // that package's root-level scope.
  final credentials = PackageTexts.load(
    'tom_credentials_ui',
    packageRoot: '../tom_credentials_ui',
  );
  setUp(
    () =>
        installTexts(mergeTexts([texts.mountedAt(), credentials.mountedAt()])),
  );
  tearDown(clearTexts);
  await testMain();
}
