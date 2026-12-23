/// Every user-visible text of `tom_ai_trail_ui` is an entry of
/// `lib/resources/tom_ai_trail_ui_en.json`, and every entry is read (the
/// workspace guideline `i18n.md`).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    final report = checkTextCoverage(
      'tom_ai_trail_ui',
      carriers: const [
        ...TextIdCarrier.standard,
        // Notice lines, a copy's notice and the session line, read through a
        // TomTexts.
        TextIdCarrier.call(
          r'\btexts\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
        // The copy notice of the tab row, under the scope it was built in.
        TextIdCarrier.call(
          r'\bTomTexts\(scope\)\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
        // The controller's refusals, under the package's root scope.
        TextIdCarrier.call(
          r'\b_texts\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
      ],
    );
    expect(report.findings, isEmpty, reason: report.findings.join('\n'));
  });
}
