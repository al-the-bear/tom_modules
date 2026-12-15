// The package's texts and its code agree (the workspace guideline i18n.md
// section 7): every id the code names is in
// lib/resources/tom_rich_text_editor_en.json, no entry is unused, every
// element has its type suffix and keys, parameters match, and no
// user-visible literal is left in lib/.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_rich_text_editor',
      carriers: const [
        ...TextIdCarrier.standard,
        // The shortcut descriptions and the Markdown constructs, read through
        // a TomTexts under the component's scope.
        TextIdCarrier.call(
          r'\btexts\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
        // The tool bar's controls, menu entries and colours, made by local
        // helpers whose first argument is the element id.
        TextIdCarrier.call(r'\btoggle'),
        TextIdCarrier.call(r'\bitem'),
        TextIdCarrier.call(r'\b_colorItem'),
      ],
    );
  });
}
