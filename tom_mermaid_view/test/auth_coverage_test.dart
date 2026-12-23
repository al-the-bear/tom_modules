/// `tom_mermaid_view` draws no interactive element of its own: a diagram
/// and, when it cannot be drawn, the fallback with the diagram's source
/// (the workspace guideline `ui_authorization.md`).
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test(
      'no protectable element: no authorization file, and the code names '
      'none', () {
    expect(
        File('lib/resources/tom_mermaid_view_auth.json').existsSync(), isFalse);
    final findings = [
      for (final finding in checkAuthCoverage('tom_mermaid_view').findings)
        if (finding.kind != AuthCoverageKind.shape) finding,
    ];
    expect(findings, isEmpty, reason: findings.join('\n'));
  });
}
