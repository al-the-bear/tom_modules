/// Every user-visible text of `tom_mermaid_view` is an entry of
/// `lib/resources/tom_mermaid_view_en.json`, and every entry is read (the
/// workspace guideline `i18n.md`).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_mermaid_view',
      carriers: const [
        ...TextIdCarrier.standard,
        // The fallback's words, read at the package's root-level scope.
        TextIdCarrier.call(
          r'\btexts\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
      ],
    );
  });
}
