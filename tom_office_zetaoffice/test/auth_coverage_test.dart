/// Every protectable element of `tom_office_zetaoffice` is declared in
/// `lib/resources/tom_office_zetaoffice_auth.json`, and every declaration
/// is used (the workspace guideline `ui_authorization.md`).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_office_zetaoffice',
      carriers: const [
        // The grades the view asks beside its components' own.
        TextIdCarrier.call(r'\b_?texts\.grade'),
        TextIdCarrier.call(r'\b_?texts\.text', includesKey: true),
      ],
    );
  });
}
