// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Copies the `dart build cli` bundle of this machine's platform into the
/// binaries layer, flattened (DPPK-2): the executable and the trampoline side
/// by side in `$TOM_BINARY_PATH/<platform>/`, written as `.<name>.new` and
/// renamed into place, then checks that the copy answers `hello` and loads
/// its trampoline from beside itself (`tool/check_hello.dart --beside`).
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

void main() async {
  final binaries = Platform.environment['TOM_BINARY_PATH'];
  if (binaries == null || binaries.isEmpty) {
    stderr.writeln('install_helper: TOM_BINARY_PATH is not set');
    exit(2);
  }
  final (bundle, platform) = switch (Abi.current()) {
    Abi.linuxX64 => ('linux_x64', 'linux-x64'),
    Abi.linuxArm64 => ('linux_arm64', 'linux-arm64'),
    Abi.windowsX64 => ('windows_x64', 'win32-x64'),
    Abi.macosArm64 => ('macos_arm64', 'darwin-arm64'),
    final abi => throw UnsupportedError('no helper build for $abi'),
  };
  final sep = Platform.pathSeparator;
  final root = 'build${sep}cli$sep$bundle${sep}bundle';
  final exe = Platform.isWindows ? 'tom_office_host.exe' : 'tom_office_host';
  final lib = Platform.isWindows
      ? 'tom_office_host_lok.dll'
      : Platform.isMacOS
      ? 'libtom_office_host_lok.dylib'
      : 'libtom_office_host_lok.so';
  final target = Directory('$binaries$sep$platform')
    ..createSync(recursive: true);
  for (final (from, name) in [
    ('$root${sep}bin$sep$exe', exe),
    ('$root${sep}lib$sep$lib', lib),
  ]) {
    final source = File(from);
    if (!source.existsSync()) {
      stderr.writeln('install_helper: $from is missing (dart build cli?)');
      exit(1);
    }
    // A new file renamed into place: an executable overwritten in place
    // can hang every later start of it (macOS), or be refused while it
    // runs (Windows).
    final staged = source.copySync('${target.path}$sep.$name.new');
    staged.renameSync('${target.path}$sep$name');
    stdout.writeln('install_helper: ${target.path}$sep$name');
  }
  if (!Platform.isWindows) {
    Process.runSync('chmod', ['+x', '${target.path}$sep$exe']);
  }
  final check = await Process.start(Platform.resolvedExecutable, [
    'run',
    'tool${sep}check_hello.dart',
    '${target.path}$sep$exe',
    '--beside',
  ], mode: ProcessStartMode.inheritStdio);
  exit(await check.exitCode);
}
