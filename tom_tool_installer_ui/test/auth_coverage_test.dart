/// Every protectable element of `tom_tool_installer_ui` is declared in
/// `lib/resources/tom_tool_installer_ui_auth.json`, and every declaration is
/// used (the workspace guideline `ui_authorization.md`).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_tool_installer_ui',
      carriers: const [
        // The grades the widgets ask beside their components' own.
        TextIdCarrier.call(r'\b_?texts\.grade'),
        TextIdCarrier.call(r'\b_?texts\.text', includesKey: true),
      ],
    );
  });
}
