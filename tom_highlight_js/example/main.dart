// tom_highlight_js: register every highlight.js language as a fallback of
// tom_text_highlight, then highlight a language tom_text_highlight has no
// highlighter of its own for.
import 'package:flutter/widgets.dart';
import 'package:tom_highlight_js/tom_highlight_js.dart';
import 'package:tom_text_highlight/tom_text_highlight.dart';

const source = '''
void main() {
  // Greet the reader.
  print('Hello, Tom');
}
''';

const theme = HighlightTheme({
  'comment': TextStyle(color: Color(0xFF6A737D)),
  'keyword': TextStyle(color: Color(0xFFD73A49)),
  'string': TextStyle(color: Color(0xFF032F62)),
});

void main() {
  // Once, at start: tom_text_highlight's own YAML, Markdown, JSON, shell and
  // .env highlighters stay first; every other language comes from here.
  registerHighlightJsLanguages();
  final highlighter = highlighterForLanguage('dart', theme: theme)!;
  runApp(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: Text.rich(
          TextSpan(
            style: const TextStyle(fontFamily: 'monospace'),
            children: highlightedInlineSpans(
              source,
              highlighter.highlight(source),
            ),
          ),
        ),
      ),
    ),
  );
}
