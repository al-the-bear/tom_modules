// tom_text_highlight: a YAML snippet highlighted by the package's own
// highlighter, styled by a theme of token classes, drawn as rich text.
import 'package:flutter/widgets.dart';
import 'package:tom_text_highlight/tom_text_highlight.dart';

const source = '''
# The quest's settings
name: webwork
enabled: true
retries: 3
''';

// A theme names the token classes it styles; a class it does not name
// (`literal.boolean`) takes its nearest prefix's style (`literal`).
const theme = HighlightTheme({
  'comment': TextStyle(color: Color(0xFF6A737D)),
  'attr': TextStyle(color: Color(0xFF005CC5)),
  'literal': TextStyle(color: Color(0xFFD73A49)),
  'number': TextStyle(color: Color(0xFF6F42C1)),
});

void main() {
  final highlighter = highlighterForLanguage('yml', theme: theme)!;
  final spans = highlighter.highlight(source);
  runApp(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: Text.rich(
          TextSpan(
            style: const TextStyle(fontFamily: 'monospace'),
            children: highlightedInlineSpans(source, spans),
          ),
        ),
      ),
    ),
  );
}
