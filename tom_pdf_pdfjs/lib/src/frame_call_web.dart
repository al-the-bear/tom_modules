// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// In a browser the webview is an iframe, and running a script in it is
/// its `eval`, which the pdf.js page's Content-Security-Policy refuses (no
/// `unsafe-eval`). The call is posted to the iframe instead, as
/// `{forgeCall, args}`, which the page's bridge takes from its own origin
/// only. False when the iframe is not there (not loaded yet).
Future<bool> postFrameCall(
  String? iframeId,
  String function,
  List<Object?> args,
) async {
  if (iframeId == null) return false;
  final element = web.document.getElementById(iframeId);
  if (element == null || !element.isA<web.HTMLIFrameElement>()) return false;
  final frame = (element as web.HTMLIFrameElement).contentWindow;
  if (frame == null) return false;
  frame.postMessage(
    {'forgeCall': function, 'args': args}.jsify(),
    web.window.location.origin.toJS,
  );
  return true;
}
