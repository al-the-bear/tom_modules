// The package's authorization declarations and its code agree (the
// workspace guideline ui_authorization.md section 8): every interactive
// element the code names is declared in
// lib/resources/tom_rich_text_editor_auth.json, and every declaration is
// named. The editor, the Markdown view and the tool bar name their grades
// through TomCtr.resolvePath, a standard carrier.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_rich_text_editor',
      carriers: const [
        // The tool bar's controls, menu entries and colours, made by local
        // helpers whose first argument is the element id.
        TextIdCarrier.call(r'\btoggle'),
        TextIdCarrier.call(r'\bitem'),
        TextIdCarrier.call(r'\b_colorItem'),
      ],
    );
  });
}
