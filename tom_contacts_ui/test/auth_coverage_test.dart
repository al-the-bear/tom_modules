/// Every protectable element of `tom_contacts_ui` is declared in
/// `lib/resources/tom_contacts_ui_auth.json`, and every declaration is used
/// (the workspace guideline `ui_authorization.md`).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    final report = checkAuthCoverage('tom_contacts_ui');
    expect(report.findings, isEmpty, reason: report.findings.join('\n'));
  });
}
