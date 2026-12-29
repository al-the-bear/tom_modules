// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The tests' `office-credential-tsm`: tsm's own helper
/// (`tsmOfficeCredential` of tom_secrets_tsm) under a launcher of its own,
/// compiled once per run and talking to the conformance suite's fake
/// service through `TSM_RUNTIME_DIR`.
library;

import 'dart:io';

import 'package:tom_secrets_tsm/tom_secrets_tsm.dart';

Future<void> main(List<String> arguments) async {
  final code = await tsmOfficeCredential(arguments, TsmIo.system());
  await stdout.flush();
  await stderr.flush();
  exit(code);
}
