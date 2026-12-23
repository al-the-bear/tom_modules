// The package's authorization declarations and its code agree (the workspace
// guideline ui_authorization.md section 8): every interactive element its
// code names is declared in lib/resources/tom_credentials_ui_auth.json, and
// nothing declared is unused.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage('tom_credentials_ui');
  });
}
