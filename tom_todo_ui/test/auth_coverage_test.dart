// The package's authorization declarations and its code agree (the
// workspace guideline ui_authorization.md section 8): every interactive
// element the code names is declared in lib/resources/tom_todo_ui_auth.json,
// and every declaration is used.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_todo_ui',
      carriers: const [
        TextIdCarrier.call(r'\btexts\.text', includesKey: true),
        TextIdCarrier.call(r'\btexts\.count'),
        // A grade asked by its path (a field drawn with a hint, no label).
        TextIdCarrier.call(r'\btexts\.path'),
      ],
    );
  });
}
