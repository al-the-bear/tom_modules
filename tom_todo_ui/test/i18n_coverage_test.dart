// The package's texts and its code agree (the workspace guideline i18n.md
// section 7): every id the code names is in
// lib/resources/tom_todo_ui_en.json, no entry is unused, every element has
// its type suffix and keys, parameters match, and no user-visible literal is
// left in lib/ but the ones allowed below, each with its reason.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_todo_ui',
      carriers: const [
        // History labels, status and priority words, badge tooltips, notices
        // and the drag label, read through a TomTexts under the component's
        // scope.
        TextIdCarrier.call(
          r'\btexts\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
        TextIdCarrier.call(
          r'\btexts\.count',
          paramsArgument: 'params',
          implicitParams: {'count'},
        ),
      ],
      nonUserCalls: const [
        // A refused relocation's developer message; the editor words the
        // refusal it shows from todoFile.unwritableMessage.
        r'^TomTodoRelocationRefused$',
      ],
      allowedLiterals: const [
        AllowedLiteral(
          file: 'lib/src/todo_file/todo_validation.dart',
          text: 'The id "{}" is also todo {}.',
          reason:
              'the finding\'s developer message (toString, logs); the '
              'editor shows it as todoFile.duplicateIdMessage',
        ),
        AllowedLiteral(
          file: 'lib/src/todo_file/todo_validation.dart',
          text: 'the todo model\'s rules were',
          reason:
              'a part of tom_file_editors\' schema note, which that package '
              'words; it is translated with that package\'s note',
        ),
      ],
    );
  });
}
