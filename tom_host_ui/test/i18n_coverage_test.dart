// The package's texts and its code agree (the workspace guideline i18n.md
// section 7): every id the code names is in lib/resources/tom_host_ui_en.json
// (where a print job went), no entry is unused, every element has its type
// suffix and keys, parameters match, and no user-visible literal is left in
// lib/.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_host_ui',
      carriers: const [TextIdCarrier.call(r'\btexts\.text', includesKey: true)],
      allowedLiterals: const [
        AllowedLiteral(
          file: 'lib/src/clipboard/rich_clipboard.dart',
          text: 'set the clipboard to {string:"{}", ',
          reason:
              'an AppleScript command that places the clipboard, not a text',
        ),
        AllowedLiteral(
          file: 'lib/src/clipboard/rich_clipboard.dart',
          text: '«class HTML»:«data HTML{}»}\n',
          reason:
              'an AppleScript command that places the clipboard, not a text',
        ),
      ],
    );
  });
}
