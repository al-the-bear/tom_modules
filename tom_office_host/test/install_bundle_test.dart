// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

@TestOn('!windows')
library;

import 'dart:io';

import 'package:test/test.dart';

import '../tool/install_bundle.dart';

void main() {
  late Directory temp;
  late String bundle;
  late String target;

  /// A bundle as Dart 3.14's `dart build cli` writes it on Linux: a launcher
  /// in `bin/`, the program and the trampoline in `lib/`.
  void writeBundle() {
    void write(String relative, String content) => File('$bundle/$relative')
      ..createSync(recursive: true)
      ..writeAsStringSync(content);
    write('bin/tom_office_host', 'launcher');
    write('lib/libdartaottom_office_host.so', 'program');
    write('lib/libtom_office_host_lok.so', 'trampoline');
  }

  setUp(() {
    temp = Directory.systemTemp.createTempSync('install-bundle-');
    bundle = '${temp.path}/bundle';
    target = '${temp.path}/tom/linux-x64';
    writeBundle();
  });
  tearDown(() => temp.deleteSync(recursive: true));

  List<String> install(BundleLayout layout) => installBundle(
    bundleRoot: bundle,
    targetDir: target,
    exe: 'tom_office_host',
    layout: layout,
  );

  List<String> missing(BundleLayout layout) => missingFromInstall(
    bundleRoot: bundle,
    targetDir: target,
    exe: 'tom_office_host',
    layout: layout,
  );

  group('kept layout', () {
    test('keeps bin/ and lib/ and links the executable into it', () {
      install(BundleLayout.kept);

      final link = Link('$target/tom_office_host');
      expect(link.targetSync(), 'tom_office_host.bundle/bin/tom_office_host');
      expect(File(link.path).readAsStringSync(), 'launcher');
      expect(
        File('$target/tom_office_host.bundle/lib/libdartaottom_office_host.so')
            .readAsStringSync(),
        'program',
      );
      expect(missing(BundleLayout.kept), isEmpty);
    });

    test('replaces an earlier install and its flattened files', () {
      install(BundleLayout.flattened);
      File('$bundle/lib/libdartaottom_office_host.so').writeAsStringSync('v2');

      install(BundleLayout.kept);
      install(BundleLayout.kept);

      expect(missing(BundleLayout.kept), isEmpty);
      final names = Directory(target)
          .listSync()
          .map((e) => e.uri.pathSegments.where((s) => s.isNotEmpty).last)
          .toList();
      expect(
        names,
        unorderedEquals(['tom_office_host', 'tom_office_host.bundle']),
      );
      expect(
        File('$target/tom_office_host.bundle/lib/libdartaottom_office_host.so')
            .readAsStringSync(),
        'v2',
      );
    });

    test('names a bundle file the install lacks', () {
      install(BundleLayout.kept);
      File('$target/tom_office_host.bundle/lib/libdartaottom_office_host.so')
          .deleteSync();

      expect(missing(BundleLayout.kept), ['lib/libdartaottom_office_host.so']);
    });

    test('names the executable when the link is gone', () {
      install(BundleLayout.kept);
      Link('$target/tom_office_host').deleteSync();

      expect(missing(BundleLayout.kept), ['tom_office_host']);
    });
  });

  group('flattened layout', () {
    test('puts every file of bin/ and lib/ side by side', () {
      install(BundleLayout.flattened);

      expect(missing(BundleLayout.flattened), isEmpty);
      expect(
        File('$target/libdartaottom_office_host.so').readAsStringSync(),
        'program',
      );
    });

    test('names a bundle file the install lacks or holds changed', () {
      install(BundleLayout.flattened);
      File('$target/libtom_office_host_lok.so').deleteSync();
      File('$target/tom_office_host').writeAsStringSync('older launcher');

      expect(missing(BundleLayout.flattened), [
        'bin/tom_office_host',
        'lib/libtom_office_host_lok.so',
      ]);
    });
  });
}
