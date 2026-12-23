/// Every user-visible text of `tom_ui_controls` is an entry of
/// `lib/resources/tom_ui_controls_en.json`, and every entry is read (the
/// workspace guideline `i18n.md`). Labels a host passes (a search hint, a
/// button's tooltip) are its own words.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_ui_controls',
      carriers: const [
        TextIdCarrier.call(
          r'\b_?texts\.(text|word)',
          includesKey: true,
          paramsArgument: 'params',
        ),
        TextIdCarrier.call(
          r'\btomUiControlsTexts\.word',
          includesKey: true,
          paramsArgument: 'params',
        ),
      ],
      allowedLiterals: const [
        AllowedLiteral(
          file: 'lib/src/tree/tree_node.dart',
          text: 'TreeNode({}, children: {}, expanded: {})',
          reason: 'a debug description (toString), never shown to a user',
        ),
      ],
    );
  });
}
