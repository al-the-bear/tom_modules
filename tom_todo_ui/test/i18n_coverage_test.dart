// The package's texts and its code agree (the workspace guideline i18n.md
// section 7) for the code that reads its texts from
// lib/resources/tom_todo_ui_en.json: the checklist, its transfer bar and the
// copy row. Every id the code names is in the file, no entry is unused, every
// element has its type suffix and keys, parameters match, and no
// user-visible literal is left in those files.
//
// The row, the badges, the details editor and the todo-file editor still
// word their texts in code; the webwork quest's 05d_woneb11 moves them, and
// then this test checks the whole package with expectTextCoverage.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The code that has moved to the resource file.
bool migrated(String file) =>
    file.startsWith('lib/src/checklist/') ||
    file == 'lib/src/todo/todo_copy_row.dart' ||
    file == 'lib/src/todo/todo_agent.dart' ||
    file.startsWith('lib/resources/');

void main() {
  test('texts and code agree', () {
    final report = checkTextCoverage(
      'tom_todo_ui',
      carriers: const [
        ...TextIdCarrier.standard,
        // History labels and the drag label, read through a TomTexts under
        // the checklist's scope.
        TextIdCarrier.call(
          r'\btexts\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
        TextIdCarrier.call(r'\btexts\.count'),
      ],
    );
    final findings = [
      for (final finding in report.findings)
        if (migrated(finding.file)) finding,
    ];
    expect(findings, isEmpty, reason: findings.join('\n'));
  });
}
