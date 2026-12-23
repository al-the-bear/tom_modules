import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The package's texts (`lib/resources/tom_office_zetaoffice_en.json`) and
/// the office editor's (`tom_office_editor`, whose notices and save outcomes
/// the tab shares), each mounted under its name as the applications mount
/// them (the texts and grades tests construct the view there); the
/// package's own also at the root, for the suites that construct the view
/// as they are (the editor's cannot be there too: both blocks have a
/// `common` section).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_office_zetaoffice');
  final editor = PackageTexts.load(
    'tom_office_editor',
    packageRoot: '../tom_office_editor',
  );
  setUp(
    () => installTexts(
      mergeTexts([texts.mountedAt(), editor.mountedAt(), texts.block]),
    ),
  );
  tearDown(clearTexts);
  await testMain();
}
