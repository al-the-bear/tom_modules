/// Every user-visible text of `tom_file_session_ui` is an entry of
/// `lib/resources/tom_file_session_ui_en.json`, and every entry is read (the
/// workspace guideline `i18n.md`). The session's own refusal and read-only
/// notice are its runtime texts and are shown as they come.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_file_session_ui',
      carriers: const [
        TextIdCarrier.call(
          r'\b_?texts\.(text|word)',
          includesKey: true,
          paramsArgument: 'params',
        ),
        TextIdCarrier.call(
          r'\btomFileSessionUiTexts\.word',
          includesKey: true,
          paramsArgument: 'params',
        ),
      ],
    );
  });
}
