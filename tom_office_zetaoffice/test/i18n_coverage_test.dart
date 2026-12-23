/// Every user-visible text of `tom_office_zetaoffice` is an entry of
/// `lib/resources/tom_office_zetaoffice_en.json`, and every entry is read
/// (the workspace guideline `i18n.md`).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_office_zetaoffice',
      carriers: const [
        // The view's fallback and not-permitted texts, read through the
        // TomTexts captured under its scope.
        TextIdCarrier.call(
          r'\b_?(texts|words)\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
        // The controller's errors, notices and status line: references
        // resolved where they are handed to the user.
        TextIdCarrier.call(
          r'\b_ZText',
          includesKey: true,
          paramsArgument: 'params',
        ),
      ],
      nonUserCalls: const ['zetaTrail', 'zetaReport'],
      allowedLiterals: const [
        AllowedLiteral(
          file: 'lib/src/cache.dart',
          text: 'Library',
          reason: 'a segment of the macOS cache path',
        ),
        AllowedLiteral(
          file: 'lib/src/cache.dart',
          text: 'Caches',
          reason: 'a segment of the macOS cache path',
        ),
        AllowedLiteral(
          file: 'lib/src/cache.dart',
          text: 'Local',
          reason: 'a segment of the Windows cache path',
        ),
        AllowedLiteral(
          file: 'lib/src/cache.dart',
          text: '{} is not in {}',
          reason:
              'the cache check\'s diagnostic naming its files; the view '
              'shows it as the parameter of download.damagedText',
        ),
        AllowedLiteral(
          file: 'lib/src/cache.dart',
          text: '{} is missing',
          reason:
              'the cache check\'s diagnostic naming its files; the view '
              'shows it as the parameter of download.damagedText',
        ),
        AllowedLiteral(
          file: 'lib/src/cache.dart',
          text: '{} does not match its checksum',
          reason:
              'the cache check\'s diagnostic naming its files; the view '
              'shows it as the parameter of download.damagedText',
        ),
        AllowedLiteral(
          file: 'lib/src/controller.dart',
          text: 'Maximum call stack size exceeded',
          reason: 'ZetaOffice\'s error text the controller looks for',
        ),
        AllowedLiteral(
          file: 'lib/src/controller.dart',
          text: 'no answer in {} s',
          reason: 'a test hook\'s answer (exportErrorForTest), never shown',
        ),
        AllowedLiteral(
          file: 'lib/src/testing/fake_zetaoffice.dart',
          text: 'soffice.wasm.br does not match its checksum',
          reason: 'a test fake\'s cache diagnostic',
        ),
      ],
    );
  });
}
