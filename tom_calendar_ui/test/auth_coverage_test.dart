// The package's authorization declarations and its code agree (the workspace
// guideline ui_authorization.md section 8) for the code that declares its
// elements in lib/resources/tom_calendar_ui_auth.json: the calendar view. The
// rest of the package follows with 05d_woneb9 (see i18n_coverage_test.dart).
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

bool migrated(String file) =>
    file == 'lib/src/calendar/calendar_view.dart' ||
    file.startsWith('lib/resources/');

void main() {
  test('authorization declarations and code agree', () {
    final report = checkAuthCoverage('tom_calendar_ui');
    final findings = [
      for (final finding in report.findings)
        if (migrated(finding.file)) finding,
    ];
    expect(findings, isEmpty, reason: findings.join('\n'));
  });
}
