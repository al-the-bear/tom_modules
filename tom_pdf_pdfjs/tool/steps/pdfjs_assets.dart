// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause
//
// Writes the asset list of the vendored pdf.js into pubspec.yaml; a D4rt step
// script of this package's pipelines (buildkit.yaml `pipelines:`):
//
//   buildkit :pipeline pdfjs-assets         # write the list
//   buildkit :pipeline pdfjs-assets-check   # fail when it is out of date
//
// Flutter's `assets:` takes folders one level deep, so every folder of
// `third_party/pdfjs/<version>/` holding a file (a dot file does not count) is
// listed, sorted, between the markers `# pdfjs-assets: begin` and
// `# pdfjs-assets: end`. Run it after taking in a new pdf.js release.
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tom_aibuild_base/scripting.dart';

const String begin = '    # pdfjs-assets: begin';
const String end = '    # pdfjs-assets: end';

Future<void> step(StepContext c) async {
  final check = c.args.contains('--check');
  final pubspec = File(p.join(c.folder, 'pubspec.yaml'));
  final text = pubspec.readAsStringSync();
  final from = text.indexOf(begin);
  final to = text.indexOf(end);
  if (from < 0 || to < from) {
    throw 'pubspec.yaml has no pdfjs-assets markers';
  }
  final list = StringBuffer();
  for (final folder in assetFolders(c.folder)) {
    list.write('    - $folder\n');
  }
  final updated =
      '${text.substring(0, from)}$begin\n$list${text.substring(to)}';
  if (check) {
    if (updated != text) {
      throw 'the pdfjs-assets list of pubspec.yaml is out of date: '
          'run buildkit :pipeline pdfjs-assets';
    }
    c.log('the pdfjs-assets list is current');
    return;
  }
  c.log(
    c.write('pubspec.yaml', updated)
        ? 'wrote the pdfjs-assets list into pubspec.yaml'
        : 'the pdfjs-assets list is current',
  );
}

/// Every folder under `third_party/pdfjs/` that holds a file whose name does
/// not start with a dot, relative to [root], with a trailing slash, sorted.
List<String> assetFolders(String root) {
  final base = Directory(p.join(root, 'third_party', 'pdfjs'));
  final folders = <String>{};
  for (final entity in base.listSync(recursive: true, followLinks: false)) {
    if (entity is! File) continue;
    if (p.basename(entity.path).startsWith('.')) continue;
    final relative = p.relative(entity.parent.path, from: root);
    folders.add('${p.split(relative).join('/')}/');
  }
  return folders.toList()..sort();
}
