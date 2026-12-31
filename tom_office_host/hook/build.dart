// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Builds the helper's C part (`src/lok_trampoline.c`) against the vendored
/// LibreOfficeKit headers. Nothing of LibreOffice is linked: the trampoline
/// loads it at runtime through `lok_init_2`.
library;

import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';
import 'package:logging/logging.dart';
import 'package:native_toolchain_c/native_toolchain_c.dart';

void main(List<String> args) async {
  await build(args, (input, output) async {
    if (!input.config.buildCodeAssets) return;
    final os = input.config.code.targetOS;
    final logger = Logger.detached('tom_office_host')
      ..level = Level.INFO
      ..onRecord.listen((record) => print(record.message));
    await CBuilder.library(
      name: 'tom_office_host_lok',
      assetName: 'lok_trampoline.dart',
      sources: ['src/lok_trampoline.c'],
      includes: ['third_party/libreofficekit'],
      // LibreOfficeKitInit.h's Windows branch is C++: MSVC compiles the
      // file as C++ (/TP).
      language: os == OS.windows ? Language.cpp : Language.c,
      std: os == OS.windows ? null : 'c11',
      flags: [if (os != OS.windows) '-fvisibility=hidden'],
    ).run(input: input, output: output, logger: logger);
  });
}
