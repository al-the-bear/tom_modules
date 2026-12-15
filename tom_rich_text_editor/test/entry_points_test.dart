/// `commands.dart` and `toolbar.dart` import no editor: a host that shows the
/// tool bar, or holds a body registered with it, does not link
/// `appflowy_editor` where it does so.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The files [entry] reaches through relative imports and exports, with the
/// package imports each of them names.
Map<String, Set<String>> closureOf(String entry) {
  final out = <String, Set<String>>{};
  final pending = [File(entry).absolute.path];
  final directive = RegExp(r"^(?:import|export)\s+'([^']+)'", multiLine: true);
  while (pending.isNotEmpty) {
    final path = pending.removeLast();
    if (out.containsKey(path)) continue;
    final packages = out[path] = <String>{};
    for (final match in directive.allMatches(File(path).readAsStringSync())) {
      final uri = match.group(1)!;
      if (uri.startsWith('package:')) {
        packages.add(uri.substring(8).split('/').first);
      } else if (!uri.startsWith('dart:')) {
        pending.add(File(path).parent.uri.resolve(uri).toFilePath());
      }
    }
  }
  return out;
}

void main() {
  for (final entry in ['lib/commands.dart', 'lib/toolbar.dart']) {
    test('$entry reaches no appflowy_editor', () {
      final closure = closureOf(entry);
      expect(closure, isNotEmpty);
      final reaching = [
        for (final MapEntry(:key, :value) in closure.entries)
          if (value.contains('appflowy_editor')) key,
      ];
      expect(reaching, isEmpty);
    });
  }
}
