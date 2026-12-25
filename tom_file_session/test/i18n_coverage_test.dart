/// Every sentence and name `tom_file_session` hands a user is an entry of
/// `lib/resources/tom_file_session_en.json`, and every entry is read (the
/// workspace guideline `i18n.md`): the built-in filter presets' names and
/// the editing session's messages. A rule's description is the rules text's
/// syntax, read back by the parser; an exception's message is for
/// developers; neither is a text.
library;

import 'package:test/test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_file_session',
      carriers: const [
        TextIdCarrier.call(
          r'\bwords\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
        TextIdCarrier.call(r'\bFileSessionWords\(\)\.text', includesKey: true),
        TextIdCarrier.call(r'\b_SessionText', includesKey: true),
      ],
      nonUserCalls: const [r'(Error|Exception)(\.[a-z]\w*)?$'],
      allowedLiterals: const [
        AllowedLiteral(
          file: 'lib/src/filter.dart',
          text: 'hidden entries: {}',
          reason:
              "the rules text's syntax, which the parser reads back (`forgeExplorerParseRules`); the same in every language (decision (a))",
        ),
        AllowedLiteral(
          file: 'lib/src/filter.dart',
          text: 'gitignored entries: {}',
          reason:
              "the rules text's syntax, which the parser reads back (`forgeExplorerParseRules`); the same in every language (decision (a))",
        ),
        AllowedLiteral(
          file: 'lib/src/filter.dart',
          text: 'archived and deleted todo files: {}',
          reason:
              "the rules text's syntax, which the parser reads back (`forgeExplorerParseRules`); the same in every language (decision (a))",
        ),
        AllowedLiteral(
          file: 'lib/src/filter.dart',
          text: 'All files',
          reason:
              "an English name a filter choice was stored under before the built-ins had ids; read back to the id, never shown",
        ),
        AllowedLiteral(
          file: 'lib/src/filter.dart',
          text: 'Text files',
          reason:
              "an English name a filter choice was stored under before the built-ins had ids; read back to the id, never shown",
        ),
        AllowedLiteral(
          file: 'lib/src/filter.dart',
          text: 'Tom quest folder',
          reason:
              "an English name a filter choice was stored under before the built-ins had ids; read back to the id, never shown",
        ),
        AllowedLiteral(
          file: 'lib/src/io/local_content_server.dart',
          text: 'text/html; charset=utf-8',
          reason:
              "a MIME type the local content server sends, a protocol value",
        ),
        AllowedLiteral(
          file: 'lib/src/io/local_content_server.dart',
          text: 'text/javascript; charset=utf-8',
          reason:
              "a MIME type the local content server sends, a protocol value",
        ),
        AllowedLiteral(
          file: 'lib/src/io/local_content_server.dart',
          text: 'text/css; charset=utf-8',
          reason:
              "a MIME type the local content server sends, a protocol value",
        ),
        AllowedLiteral(
          file: 'lib/src/io/local_content_server.dart',
          text: 'text/plain; charset=utf-8',
          reason:
              "a MIME type the local content server sends, a protocol value",
        ),
        AllowedLiteral(
          file: 'lib/src/io/local_content_server.dart',
          text: 'text/csv; charset=utf-8',
          reason:
              "a MIME type the local content server sends, a protocol value",
        ),
        AllowedLiteral(
          file: 'lib/src/io/local_content_server.dart',
          text: 'GET, HEAD',
          reason: "an HTTP Allow header value, a protocol value",
        ),
        AllowedLiteral(
          file: 'lib/src/io/local_content_server.dart',
          text: 'POST, PUT',
          reason: "an HTTP Allow header value, a protocol value",
        ),
      ],
    );
  });
}
