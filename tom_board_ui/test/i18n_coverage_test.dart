// The package's texts and its code agree (the workspace guideline i18n.md
// section 7): every id the code names is in lib/resources/tom_board_ui_en.json,
// no entry is unused, every element has its type suffix and keys, parameters
// match, and no user-visible literal is left in lib/.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_board_ui',
      carriers: const [
        ...TextIdCarrier.standard,
        // The refusals, read through a TomTexts under the board's scope.
        TextIdCarrier.call(
          r'\btexts\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
      ],
    );
  });
}
