// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// How a `dart build cli` bundle (`bin/` + `lib/`) goes into the binaries
/// layer, and the check that nothing of it was left out. Used by
/// `tool/install_helper.dart`; tested by `test/install_bundle_test.dart`.
library;

import 'dart:io';

/// How a bundle lies in `$TOM_BINARY_PATH/<platform>/`.
enum BundleLayout {
  /// Every file of the bundle's `bin/` and `lib/` side by side, as
  /// `<platform>/<file>` (DPPK-2). The helper loads its trampoline from
  /// beside itself. Windows (and macOS, by its own shell steps): their
  /// executables hold the program.
  flattened,

  /// The bundle kept as it is, `<platform>/<exe>.bundle/{bin,lib}/`, and
  /// `<platform>/<exe>` a symbolic link to `<exe>.bundle/bin/<exe>`. Linux
  /// with Dart 3.14: the executable is a launcher that loads the program
  /// (`lib/libdartaot<name>.so`) from `<its real folder>/../lib/` only, so
  /// the bundle cannot be flattened; the link resolves to the real folder.
  kept,
}

/// The folder a [BundleLayout.kept] bundle is installed as.
String keptBundleName(String exe) => '$exe.bundle';

/// Installs the bundle at [bundleRoot] into [targetDir] in [layout]: every
/// file is written under a new name and renamed into place, so a running
/// helper is never overwritten. Returns the paths written.
///
/// [BundleLayout.kept] also removes files beside the link that an earlier
/// flattened install left there under the name of a bundle file.
List<String> installBundle({
  required String bundleRoot,
  required String targetDir,
  required String exe,
  required BundleLayout layout,
}) {
  final target = Directory(targetDir)..createSync(recursive: true);
  return switch (layout) {
    BundleLayout.flattened => _installFlattened(bundleRoot, target),
    BundleLayout.kept => _installKept(bundleRoot, target, exe),
  };
}

/// The files of the bundle at [bundleRoot] that the install in [targetDir]
/// lacks, or holds with another size, relative to the bundle (`lib/...`);
/// for [BundleLayout.kept] also `<exe>` when the link does not lead to the
/// bundle's executable. Empty when the install is complete.
List<String> missingFromInstall({
  required String bundleRoot,
  required String targetDir,
  required String exe,
  required BundleLayout layout,
}) {
  final missing = <String>[];
  for (final (relative, source) in _bundleFiles(bundleRoot)) {
    final installed = switch (layout) {
      BundleLayout.flattened => File(_join(targetDir, _basename(relative))),
      BundleLayout.kept => File(
        _join(_join(targetDir, keptBundleName(exe)), relative),
      ),
    };
    if (!installed.existsSync() ||
        installed.lengthSync() != source.lengthSync()) {
      missing.add(relative);
    }
  }
  if (layout == BundleLayout.kept) {
    final link = Link(_join(targetDir, exe));
    final expected = _join(_join(keptBundleName(exe), 'bin'), exe);
    if (!link.existsSync() || link.targetSync() != expected) missing.add(exe);
  }
  return missing;
}

List<String> _installFlattened(String bundleRoot, Directory target) {
  final written = <String>[];
  for (final (relative, source) in _bundleFiles(bundleRoot)) {
    final name = _basename(relative);
    final staged = source.copySync(_join(target.path, '.$name.new'));
    final path = _join(target.path, name);
    staged.renameSync(path);
    written.add(path);
  }
  return written;
}

List<String> _installKept(String bundleRoot, Directory target, String exe) {
  final bundleName = keptBundleName(exe);
  final staged = Directory(_join(target.path, '.$bundleName.new'));
  if (staged.existsSync()) staged.deleteSync(recursive: true);
  final written = <String>[];
  for (final (relative, source) in _bundleFiles(bundleRoot)) {
    final to = File(_join(staged.path, relative));
    to.parent.createSync(recursive: true);
    source.copySync(to.path);
    written.add(_join(_join(target.path, bundleName), relative));
  }
  // The old bundle is moved aside before it is deleted, so the new one is
  // complete when it takes the name.
  final installed = Directory(_join(target.path, bundleName));
  final old = Directory(_join(target.path, '.$bundleName.old'));
  if (old.existsSync()) old.deleteSync(recursive: true);
  if (installed.existsSync()) installed.renameSync(old.path);
  staged.renameSync(installed.path);
  if (old.existsSync()) old.deleteSync(recursive: true);

  final linkPath = _join(target.path, exe);
  final newLink = Link(_join(target.path, '.$exe.new'));
  if (newLink.existsSync()) newLink.deleteSync();
  newLink.createSync(_join(_join(bundleName, 'bin'), exe));
  newLink.renameSync(linkPath);
  written.add(linkPath);

  // Files an earlier flattened install left beside the link.
  for (final (relative, _) in _bundleFiles(bundleRoot)) {
    final name = _basename(relative);
    if (name == exe) continue;
    final stale = File(_join(target.path, name));
    if (stale.existsSync()) stale.deleteSync();
  }
  return written;
}

/// Every file of the bundle, relative to it (`bin/<exe>`, `lib/<lib>`), in
/// a stable order.
List<(String, File)> _bundleFiles(String bundleRoot) {
  final root = Directory(bundleRoot);
  final prefix = root.absolute.path.length + 1;
  final files = [
    for (final e in root.absolute.listSync(recursive: true, followLinks: false))
      if (e is File) (e.path.substring(prefix), e),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  return files;
}

String _join(String a, String b) => '$a${Platform.pathSeparator}$b';

String _basename(String path) => path.split(RegExp(r'[/\\]')).last;
