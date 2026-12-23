import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_annotations_ui');
  // The calendar model's words (an appointment's times, a repeat rule),
  // mounted under its name at the root, as the applications mount it.
  final model = PackageTexts.load(
    'tom_calendar_model',
    packageRoot: '../tom_calendar_model',
  );
  setUp(() => installTexts(mergeTexts([texts.mountedAt(), model.mountedAt()])));
  tearDown(clearTexts);
  await testMain();
}
