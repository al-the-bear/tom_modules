// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:flutter/foundation.dart';

// ============================================================
// DEBUG MODE SWITCH — tool installer UI (tom_tool_installer_ui)
// ============================================================
// true  → event trail enabled
// false → no trail (errors are reported either way)
//
// KEEP THIS FLAG. Switchable at run time (a host or a test sets it).
// ============================================================
bool kToolInstallerDebug = false;

/// Logs a timestamped event (no-op while [kToolInstallerDebug] is false).
///
/// Filter the output with the prefix: `flutter run 2>&1 | grep '\[TI'`.
void toolInstallerTrail(String event) {
  if (!kToolInstallerDebug) return;
  final now = DateTime.now();
  final ts =
      '${now.hour.toString().padLeft(2, '0')}'
      ':${now.minute.toString().padLeft(2, '0')}'
      ':${now.second.toString().padLeft(2, '0')}'
      '.${now.millisecond.toString().padLeft(3, '0')}';
  debugPrint('[TI $ts] $event');
}

/// Reports [error] through [FlutterError.reportError], whether the trail is
/// on or off, and logs it to the trail.
void toolInstallerReport(Object error, StackTrace stack, String context) {
  toolInstallerTrail('ERROR $context: $error');
  FlutterError.reportError(
    FlutterErrorDetails(
      exception: error,
      stack: stack,
      library: 'tom_tool_installer_ui',
      context: ErrorDescription(context),
    ),
  );
}
