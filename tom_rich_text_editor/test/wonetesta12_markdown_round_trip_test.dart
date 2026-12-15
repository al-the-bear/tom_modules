/// wonetesta12 — D36 §8.2: a Markdown file through the D6 block model and
/// back. Editing in the rendered view is offered exactly when the result is
/// the file, byte for byte; otherwise the first construct that would change
/// is named.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_rich_text_editor/tom_rich_text_editor.dart';

void main() {
  group('WONETESTA12-RT round trip', () {
    test('WONETESTA12-RT1: ordinary prose survives byte for byte [1011]', () {
      for (final file in [
        '# Title\n\nA paragraph.\n',
        '## H2\n\nText with `code`, **bold** and a [link](other.md).\n',
        '- one\n- two\n',
        '1. one\n2. two\n3. three\n',
        '- [ ] open\n- [x] done\n',
        '> a quotation\n',
        'Plain\n',
      ]) {
        final r = tomMarkdownRoundTrip(file);
        expect(r.identical, isTrue, reason: '$file -> ${r.result}');
        expect(r.result, file);
      }
    });

    test('WONETESTA12-RT2: a file that would change names the construct and '
        'its line [1011]', () {
      // Every construct below is kept as written by the round trip
      // (wonetestb17); what is left for the gate to refuse is a file the
      // block model cannot hold, such as one with Windows line endings. The
      // naming of the first change is checked on its own.
      final crlf = tomMarkdownRoundTrip('# T\r\n\r\nText\r\n');
      expect(crlf.identical, isFalse);
      expect((crlf.line, crlf.construct), (1, TomMarkdownConstruct.crlf));
      final cases = {
        ('---\ntitle: x\n---\n\n# H\n', '# H\n'): (1, TomMarkdownConstruct.frontMatter),
        ('<!-- docspec -->\n# H\n', '# H\n'): (1, TomMarkdownConstruct.htmlComment),
        ('# T\n\n| a | b |\n| :-- | --: |\n| 1 | 2 |\n',
            '# T\n\n|a|b|\n|-|-|\n|1|2|\n'): (3, TomMarkdownConstruct.tableRow),
        ('# T\n\n```dart\nprint(1);\n```\n', '# T\n'):
            (3, TomMarkdownConstruct.fencedCodeBlock),
        ('# T\n\nSee [the spec][spec].\n', '# T\n\nSee x.\n'):
            (3, TomMarkdownConstruct.referenceLink),
        ('# T\n\nA *b*.\n', '# T\n\nA _b_.\n'):
            (3, TomMarkdownConstruct.starOrDoubleUnderscoreEmphasis),
        ('# T\n\n* star\n', '# T\n\n- star\n'):
            (3, TomMarkdownConstruct.starOrPlusListItem),
      };
      cases.forEach((pair, expected) {
        expect(tomFirstMarkdownChange(pair.$1, pair.$2), expected,
            reason: pair.$1);
      });
    });

    test('WONETESTA12-RT3: the writer keeps the common list style [1011]', () {
      final doc = tomDocumentFromMarkdown('# T\n\n- a\n- b\n\n1. x\n2. y\n');
      expect(tomMarkdownFromDocument(doc), '# T\n\n- a\n- b\n\n1. x\n2. y\n');
    });
  });
}
