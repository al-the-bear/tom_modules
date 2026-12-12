// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Outside a browser a call goes through the webview's script evaluation.
Future<bool> postFrameCall(
  String? iframeId,
  String function,
  List<Object?> args,
) async => false;
