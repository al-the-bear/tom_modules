/// Every user-visible text of `tom_file_editors` is an entry of
/// `lib/resources/tom_file_editors_en.json`, and every entry is read (the
/// workspace guideline `i18n.md`).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_file_editors',
      carriers: const [
        // History labels, notices, tooltips and format names, read through
        // a TomTexts captured under the component's scope.
        TextIdCarrier.call(
          r'\b_?(texts|words)\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
      ],
    );
  });
}
