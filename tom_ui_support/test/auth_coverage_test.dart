// The package draws no interactive element (the workspace guideline
// ui_authorization.md section 8): its code names none, so it needs no
// lib/resources/tom_ui_support_auth.json, and the coverage check agrees.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('no interactive element: no authorization file needed', () {
    expect(
      File('lib/resources/tom_ui_support_auth.json').existsSync(),
      isFalse,
    );
    expectAuthCoverage('tom_ui_support');
  });
}
