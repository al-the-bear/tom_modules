/// Every protectable element of `tom_agentic_ui` is declared in
/// `lib/resources/tom_agentic_ui_auth.json`, and every declaration is used
/// (the workspace guideline `ui_authorization.md`).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_agentic_ui',
      carriers: const [
        // The grades the views ask beside their components' own.
        TextIdCarrier.call(r'\b_?texts\.grade'),
        TextIdCarrier.call(r'\b_?(texts|words)\.text', includesKey: true),
        // A grade asked by its path (a prompt box drawn with a hint, no
        // label).
        TextIdCarrier.call(r'\b_?texts\.path'),
      ],
    );
  });
}
