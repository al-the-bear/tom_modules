/// Every user-visible text of `tom_contacts_ui` is an entry of
/// `lib/resources/tom_contacts_ui_en.json`, and every entry is read (the
/// workspace guideline `i18n.md`).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    final report = checkTextCoverage(
      'tom_contacts_ui',
      carriers: const [
        ...TextIdCarrier.standard,
        // Headings and words read through a TomTexts under the component's
        // scope.
        TextIdCarrier.call(
          r'\btexts\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
        // Counts.
        TextIdCarrier.call(
          r'\btexts\.count',
          paramsArgument: 'params',
          implicitParams: {'count'},
        ),
      ],
    );
    expect(report.findings, isEmpty, reason: report.findings.join('\n'));
  });
}
