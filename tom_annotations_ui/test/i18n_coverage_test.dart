import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_annotations_ui',
      carriers: const [
        ...TextIdCarrier.standard,
        // Sentences read through a TomTexts: refusals, prose, history labels.
        TextIdCarrier.call(
          r'\b_?texts\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
        // Count texts (one, other), read through a TomTexts.
        TextIdCarrier.call(r'\b_?texts\.count', paramsArgument: 'params'),
      ],
    );
  });
}
