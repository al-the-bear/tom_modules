// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Copies the `dart build cli` bundle of this machine's platform into the
/// binaries layer `$TOM_BINARY_PATH/<platform>/` (`tool/install_bundle.dart`),
/// checks that no file of the bundle was left out, and that the installed
/// helper answers `hello` (`tool/check_hello.dart`).
///
/// - **Windows:** flattened (DPPK-2), the executable and the trampoline side
///   by side; the check also asks that the helper loaded its trampoline from
///   beside itself (`--beside`).
/// - **Linux:** the bundle kept as `tom_office_host.bundle/{bin,lib}/` with
///   `tom_office_host` a link to its executable: since Dart 3.14 the
///   executable is a launcher that finds the program
///   (`lib/libdartaottom_office_host.so`) only in `../lib/`, and the
///   trampoline comes from the same `lib/` as the build hook's code asset.
///
/// The Linux and Windows steps of the `compiler:` pipeline; macOS keeps its
/// shell steps, which also set the dylib's install name and re-sign both.
///
/// ```sh
/// dart build cli -t bin/tom_office_host.dart
/// dart run tool/install_helper.dart
/// ```
library;

import 'dart:ffi';
import 'dart:io';

import 'install_bundle.dart';

void main() async {
  final binaries = Platform.environment['TOM_BINARY_PATH'];
  if (binaries == null || binaries.isEmpty) {
    stderr.writeln('install_helper: TOM_BINARY_PATH is not set');
    exit(2);
  }
  final (bundle, platform, layout) = switch (Abi.current()) {
    Abi.linuxX64 => ('linux_x64', 'linux-x64', BundleLayout.kept),
    Abi.linuxArm64 => ('linux_arm64', 'linux-arm64', BundleLayout.kept),
    Abi.windowsX64 => ('windows_x64', 'win32-x64', BundleLayout.flattened),
    Abi.macosArm64 => ('macos_arm64', 'darwin-arm64', BundleLayout.flattened),
    final abi => throw UnsupportedError('no helper build for $abi'),
  };
  final sep = Platform.pathSeparator;
  final root = 'build${sep}cli$sep$bundle${sep}bundle';
  final exe = Platform.isWindows ? 'tom_office_host.exe' : 'tom_office_host';
  if (!File('$root${sep}bin$sep$exe').existsSync()) {
    stderr.writeln(
      'install_helper: $root${sep}bin$sep$exe is missing '
      '(dart build cli?)',
    );
    exit(1);
  }
  final target = '$binaries$sep$platform';
  for (final path in installBundle(
    bundleRoot: root,
    targetDir: target,
    exe: exe,
    layout: layout,
  )) {
    stdout.writeln('install_helper: $path');
  }
  final missing = missingFromInstall(
    bundleRoot: root,
    targetDir: target,
    exe: exe,
    layout: layout,
  );
  if (missing.isNotEmpty) {
    stderr.writeln(
      'install_helper: FAILED: not installed from $root: '
      '${missing.join(', ')}',
    );
    exit(1);
  }
  final installed = layout == BundleLayout.kept
      ? '$target$sep${keptBundleName(exe)}${sep}bin$sep$exe'
      : '$target$sep$exe';
  if (!Platform.isWindows) Process.runSync('chmod', ['+x', installed]);
  final check = await Process.start(Platform.resolvedExecutable, [
    'run',
    'tool${sep}check_hello.dart',
    '$target$sep$exe',
    if (layout == BundleLayout.flattened) '--beside',
  ], mode: ProcessStartMode.inheritStdio);
  exit(await check.exitCode);
}
