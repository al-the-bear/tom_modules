/// Every user-visible text of `tom_office_editor` is an entry of
/// `lib/resources/tom_office_editor_en.json`, and every entry is read (the
/// workspace guideline `i18n.md`).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_office_editor',
      carriers: const [
        // Labels, notices and messages read through a TomTexts captured
        // under the component's or the controller's scope.
        TextIdCarrier.call(
          r'\b_?(texts|words)\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
        // The controller's texts, resolved where they are shown.
        TextIdCarrier.call(
          r'\bTomOfficeText',
          includesKey: true,
          paramsArgument: 'params',
        ),
        // A colour button's arrow (`RibbonColour`).
        TextIdCarrier.namedArgument('menuTomId'),
      ],
      // The editor's error reports go to the log.
      nonUserCalls: const [r'^officeReport$'],
      allowedLiterals: const [
        AllowedLiteral(
          file: 'lib/src/ribbon/ribbon_model.dart',
          text: 'Color',
          reason: 'a UNO argument name',
        ),
        AllowedLiteral(
          file: 'lib/src/ribbon/ribbon_model.dart',
          text: 'Style',
          reason: 'a UNO argument name',
        ),
        AllowedLiteral(
          file: 'lib/src/ribbon/ribbon_model.dart',
          text: '{"PageStyle":{"type":"string","value":"Default Page Style"},',
          reason: 'UNO arguments: LibreOffice\'s own page style name',
        ),
        AllowedLiteral(
          file: 'lib/src/storage/office_storage.dart',
          text: 'TomOfficeTypedPassword(<redacted>, toModify: {})',
          reason: 'a toString for logs',
        ),
        AllowedLiteral(
          file: 'lib/src/testing/fake_helper.dart',
          text: 'Segmentation fault',
          reason: 'the fake helper\'s stderr (test support)',
        ),
        AllowedLiteral(
          file: 'lib/src/testing/fake_helper.dart',
          text: 'save failed',
          reason: 'the fake helper\'s error (test support)',
        ),
        AllowedLiteral(
          file: 'lib/src/widgets/dialog_layer.dart',
          text: 'office window',
          reason: 'a focus node\'s debug label',
        ),
        AllowedLiteral(
          file: 'lib/src/widgets/document_view.dart',
          text: 'office editor',
          reason: 'a focus node\'s debug label',
        ),
      ],
    );
  });
}
