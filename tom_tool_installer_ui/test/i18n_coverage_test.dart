/// Every user-visible text of `tom_tool_installer_ui` is an entry of
/// `lib/resources/tom_tool_installer_ui_en.json`, and every entry is read
/// (the workspace guideline `i18n.md`).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_tool_installer_ui',
      carriers: const [
        // The reasons and the not-permitted tooltip, read through a TomTexts
        // captured under the widget's scope.
        TextIdCarrier.call(
          r'\b_?texts\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
      ],
      nonUserCalls: const [
        // The error report's context: the developer's (logs).
        r'^toolInstallerReport$',
      ],
    );
  });
}
