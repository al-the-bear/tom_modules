/// WONEB3 — the D11 §4.1 both-present finding reaches the user in this module's
/// words, from the folder the finding names; the log keeps its own sentence.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_annotations/tom_annotations.dart';
import 'package:tom_annotations_ui/tom_annotations_ui.dart';
import 'package:tom_basics/diagnostics.dart';

import 'support/names.dart';

void main() {
  final scope = testScopeFor('/notes/handbook.webwork.kdbx');
  final finding = TomCollaborationDiscovery(
    scope: scope,
    present: TomCollaborationForm.values.toSet(),
  ).warnings.single;

  test('WONEB3-A1: the both-present finding is worded from its scope', () {
    final notice = TomAnnotationNotice(
      scope: scope,
      finding: finding,
      wording: (n) => tomAnnotationNoticeMessage(testTexts(), n),
    );
    expect(
      notice.message,
      'Folder ${scope.folder} holds both ${scope.names.kdbx} and '
      '${scope.names.yaml}. The encrypted file is in use; the plaintext one '
      'is ignored and will not receive new annotations. Convert or remove '
      'one of them.',
    );
    expect(finding.operation, tomCollaborationDiscoveryOperation);
  });

  test('WONEB3-A2: another finding keeps the sentence it was raised with', () {
    final other = TomDiagnosticNotice(
      operation: 'annotation.deliver.failed',
      fields: const {},
      message: 'Worded by whoever raised it.',
    );
    final notice = TomAnnotationNotice(
      scope: scope,
      finding: other,
      wording: (n) => tomAnnotationNoticeMessage(testTexts(), n),
    );
    expect(notice.message, 'Worded by whoever raised it.');
  });
}
