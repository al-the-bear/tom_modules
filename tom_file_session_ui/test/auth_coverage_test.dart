/// Every element `tom_file_session_ui` grades is declared in
/// `lib/resources/tom_file_session_ui_auth.json`, and every declared element
/// is read (the workspace guideline `ui_authorization.md`).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('grades and code agree', () {
    expectAuthCoverage(
      'tom_file_session_ui',
      carriers: const [TextIdCarrier.call(r'\b_?texts\.grade')],
    );
  });
}
