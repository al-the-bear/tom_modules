/// The fallback's words: entries of the package's resource file, read at
/// its root-level scope (`tomMermaidViewScope`), where every application
/// mounts `tom_mermaid_view`.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_mermaid_view/tom_mermaid_view.dart';

void main() {
  test('MV-T1: the scope is the package\'s, at the root', () {
    expect(tomMermaidViewScope.getScopePath(), 'tom_mermaid_view');
  });

  test('MV-T2: the fallback\'s words resolve there', () {
    final texts = TomTexts(tomMermaidViewScope);
    expect(
      texts.text('fallback.unavailableText.label'),
      'WebView unavailable',
    );
    expect(
      texts.text('fallback.renderFailedText.label'),
      'Diagram render failed',
    );
    expect(
      texts.text('fallback.linuxTitleText.label'),
      'Mermaid preview unavailable on Linux',
    );
  });
}
