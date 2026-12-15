// The package's texts and its code agree (the workspace guideline i18n.md
// section 7) for the code that reads its texts from
// lib/resources/tom_calendar_ui_en.json: the calendar view. Every id the code
// names is in the file, no entry is unused, every element has its type suffix
// and keys, parameters match, and no user-visible literal is left in it.
//
// The fields, the repeat control and the appointment editor still word their
// texts in code; the webwork quest's 05d_woneb9 moves them, and then this
// test checks the whole package with expectTextCoverage.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The code that has moved to the resource file.
bool migrated(String file) =>
    file == 'lib/src/calendar/calendar_view.dart' ||
    file == 'lib/src/calendar/calendar_theme.dart' ||
    file == 'lib/src/calendar/calendar_event_key.dart' ||
    file.startsWith('lib/resources/');

void main() {
  test('texts and code agree', () {
    final report = checkTextCoverage(
      'tom_calendar_ui',
      carriers: const [
        ...TextIdCarrier.standard,
        // History labels and editor headings, read through a TomTexts under
        // the view's scope.
        TextIdCarrier.call(
          r'\btexts\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
      ],
    );
    final findings = [
      for (final finding in report.findings)
        if (migrated(finding.file)) finding,
    ];
    expect(findings, isEmpty, reason: findings.join('\n'));
  });
}
