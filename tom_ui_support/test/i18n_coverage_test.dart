// The package has no texts (the workspace guideline i18n.md section 7): it
// draws no text of its own and hands a host none — it shows what its caller
// passes — so it has no lib/resources/tom_ui_support_en.json, and the coverage check
// finds no user-visible literal in lib/. It gets its file with its first
// text.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('no texts: no resource file and no user-visible literal', () {
    expect(File('lib/resources/tom_ui_support_en.json').existsSync(), isFalse);
    final findings = [
      for (final finding in checkTextCoverage(
        'tom_ui_support',
        allowedLiterals: const [
          AllowedLiteral(
            file: 'lib/src/notices/notices.dart',
            text: 'tom notices',
            reason: "an Expando's debug name, never shown",
          ),
        ],
      ).findings)
        // The one finding a package without texts has: its file is missing.
        if (finding.kind != TextCoverageKind.shape) finding,
    ];
    expect(findings, isEmpty, reason: findings.join('\n'));
  });
}
