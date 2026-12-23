/// Every protectable element of `tom_file_editors` is declared in
/// `lib/resources/tom_file_editors_auth.json`, and every declaration is used
/// (the workspace guideline `ui_authorization.md`).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_file_editors',
      carriers: const [
        // The grades the editors ask beside their components' own.
        TextIdCarrier.call(r'\b_?texts\.grade'),
        TextIdCarrier.call(r'\b_?texts\.text', includesKey: true),
      ],
    );
  });
}
