/// The package draws no interactive element (the workspace guideline
/// ui_authorization.md section 8): its code names none, so it needs no
/// lib/resources/tom_file_session_auth.json, and the coverage check agrees.
library;

import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('no interactive element: no authorization file needed', () {
    expect(
      File('lib/resources/tom_file_session_auth.json').existsSync(),
      isFalse,
    );
    expectAuthCoverage('tom_file_session');
  });
}
