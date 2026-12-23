// The package's texts and its code agree (the workspace guideline i18n.md
// section 7): every id the code names is in lib/resources/tom_sync_ui_en.json,
// no entry is unused, every element has its type suffix and keys, parameters
// match, and no user-visible literal is left in lib/.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_sync_ui',
      carriers: const [
        // The sync presentation's words and the merge view's titles, read
        // through a TomTexts.
        TextIdCarrier.call(
          r'\b_?(t|texts)\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
        TextIdCarrier.call(
          r'\b_?(t|texts)\.count',
          paramsArgument: 'params',
          implicitParams: {'count'},
        ),
      ],
    );
  });
}
