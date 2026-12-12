// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// [LokRuntime], [LokOffice] and [LokDocument] over the FFI bindings and the
/// C trampoline.
library;

import 'dart:async';
import 'dart:ffi';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'lok_api.dart';
import 'lok_bindings.g.dart';
import 'trampoline.dart';

/// The slots of the calls the helper checks against the class's `nSize`
/// before calling (0-based among the function pointers, as the headers order
/// them; the test `LOK-SLOTS-1` checks them against the header).
abstract final class LokDocumentSlot {
  static const paste = 19;
  static const paintPartTile = 32;
  static const paintWindow = 35;
  static const postWindow = 36;
  static const postWindowKeyEvent = 37;
  static const postWindowMouseEvent = 38;
  static const postWindowExtTextInputEvent = 40;
  static const paintWindowDPI = 42;
  static const setViewReadOnly = 71;
}

/// Whether function-pointer [slot] lies inside a class of [nSize] bytes
/// (`nSize` itself first, then 8-byte pointers).
bool lokHasSlot(int nSize, int slot) => 8 + 8 * (slot + 1) <= nSize;

Pointer<Char> _str(String s, Arena arena) =>
    s.toNativeUtf8(allocator: arena).cast();

String? _take(Pointer<Char> p) {
  if (p == nullptr) return null;
  final text = p.cast<Utf8>().toDartString();
  malloc.free(p);
  return text;
}

/// The runtime over the trampoline. One per process: the trampoline has one
/// listener.
final class FfiLokRuntime implements LokRuntime {
  /// The runtime; [init] installs the listener.
  FfiLokRuntime();

  final _callbacks = StreamController<LokCallback>.broadcast(sync: true);
  NativeCallable<TomLokListenerNative>? _listener;

  @override
  Stream<LokCallback> get callbacks => _callbacks.stream;

  @override
  int get passwordAsked => tomLokPasswordAsked();

  void _onCallback(int type, Pointer<Char> payload, int length, int tag) {
    var text = '';
    if (payload != nullptr) {
      text = payload.cast<Utf8>().toDartString(length: length);
      tomLokFree(payload.cast());
    }
    _callbacks.add(LokCallback(type, text));
  }

  @override
  LokOffice? init(String program, String profileUrl) {
    _listener ??= NativeCallable<TomLokListenerNative>.listener(_onCallback);
    tomLokSetListener(_listener!.nativeFunction);
    return using((arena) {
      final kit = tomLokInitLoop(_str(program, arena), _str(profileUrl, arena));
      if (kit == nullptr) return null;
      tomLokInvoke(kit.ref.pClass.ref.registerCallback, [
        kit.address,
        tomLokCallbackPointer().address,
        0,
      ]);
      return FfiLokOffice._(kit);
    });
  }

  /// Closes the listener, which otherwise keeps the isolate alive.
  void close() {
    tomLokSetListener(nullptr);
    _listener?.close();
    _listener = null;
  }
}

/// The 32-bit C `int` in the low half of [tomLokInvoke]'s result.
int _int(int result) => result.toSigned(32);

/// The C `bool` / `unsigned char` in the low byte of the result.
bool _bool(int result) => result & 0xff != 0;

/// The office over FFI. Every call goes through [tomLokInvoke], which on
/// Windows runs it on LibreOffice's own thread.
final class FfiLokOffice implements LokOffice {
  FfiLokOffice._(this._kit);

  final Pointer<LibreOfficeKit> _kit;

  LibreOfficeKitClass get _c => _kit.ref.pClass.ref;

  @override
  String get versionInfo =>
      _take(
        Pointer.fromAddress(tomLokInvoke(_c.getVersionInfo, [_kit.address])),
      ) ??
      '';

  @override
  void setOptionalFeatures(int features) =>
      tomLokInvoke(_c.setOptionalFeatures, [_kit.address, features]);

  @override
  void armPasswordAnswer(String? password) => using(
    (a) => tomLokSetPasswordAnswer(
      _kit,
      password == null ? nullptr : _str(password, a),
    ),
  );

  @override
  LokDocument? load(String path, String optionsJson) => using((arena) {
    final doc = Pointer<LibreOfficeKitDocument>.fromAddress(
      tomLokInvoke(_c.documentLoadWithOptions, [
        _kit.address,
        _str(Uri.file(path).toString(), arena).address,
        _str(optionsJson, arena).address,
      ]),
    );
    if (doc == nullptr) return null;
    tomLokInvoke(doc.ref.pClass.ref.registerCallback, [
      doc.address,
      tomLokCallbackPointer().address,
      1,
    ]);
    // Windows: the document's frame becomes the active frame, the target of
    // every UNO command (a no-op elsewhere).
    tomLokFocusFrames();
    return FfiLokDocument(doc.address);
  });

  @override
  String? lastError() =>
      _take(Pointer.fromAddress(tomLokInvoke(_c.getError, [_kit.address])));

  /// Called on the helper's own thread, never through [tomLokInvoke]: it
  /// ends LibreOffice's main loop and waits for its thread, which from that
  /// thread itself (Windows' route) would never return.
  @override
  void destroy() =>
      _c.destroy.asFunction<void Function(Pointer<LibreOfficeKit>)>()(_kit);
}

/// A document over FFI, by its address (so a second isolate can post a UNO
/// command to it).
final class FfiLokDocument implements LokDocument {
  /// The document at [address].
  FfiLokDocument(this.address);

  /// The `LibreOfficeKitDocument*`.
  final int address;

  Pointer<LibreOfficeKitDocument> get _doc => Pointer.fromAddress(address);

  LibreOfficeKitDocumentClass get _c => _doc.ref.pClass.ref;

  bool _has(int slot) => lokHasSlot(_c.nSize, slot);

  int _call(Pointer<NativeFunction> fn, [List<int> args = const []]) =>
      tomLokInvoke(fn, [address, ...args]);

  @override
  int get documentType => _int(_call(_c.getDocumentType));

  @override
  int get parts => _int(_call(_c.getParts));

  @override
  int get part => _int(_call(_c.getPart));

  @override
  set part(int value) => _call(_c.setPart, [value]);

  @override
  String partName(int part) =>
      _take(Pointer.fromAddress(_call(_c.getPartName, [part]))) ?? '';

  @override
  int get tileMode => _int(_call(_c.getTileMode));

  @override
  (int, int) get size => using((a) {
    final w = a<Long>();
    final h = a<Long>();
    _call(_c.getDocumentSize, [w.address, h.address]);
    return (w.value, h.value);
  });

  @override
  void initializeForRendering(String argumentsJson) => using(
    (a) => _call(_c.initializeForRendering, [_str(argumentsJson, a).address]),
  );

  @override
  void setClientZoom(int tilePxW, int tilePxH, int tileTwW, int tileTwH) =>
      _call(_c.setClientZoom, [tilePxW, tilePxH, tileTwW, tileTwH]);

  @override
  void setClientVisibleArea(int x, int y, int w, int h) =>
      _call(_c.setClientVisibleArea, [x, y, w, h]);

  @override
  Uint8List paintTile(int part, int pxW, int pxH, int x, int y, int w, int h) {
    final buffer = calloc<Uint8>(pxW * pxH * 4);
    try {
      if (_has(LokDocumentSlot.paintPartTile)) {
        tomLokInvokePaintPartTile(
          _c.paintPartTile,
          _doc,
          buffer.cast(),
          part,
          0,
          pxW,
          pxH,
          x,
          y,
          w,
          h,
        );
      } else {
        _call(_c.paintTile, [buffer.address, pxW, pxH, x, y, w, h]);
      }
      return Uint8List.fromList(buffer.asTypedList(pxW * pxH * 4));
    } finally {
      calloc.free(buffer);
    }
  }

  @override
  void postKeyEvent(int type, int charCode, int keyCode) =>
      _call(_c.postKeyEvent, [type, charCode, keyCode]);

  @override
  bool postExtTextInput(int type, String text) {
    if (!_has(LokDocumentSlot.postWindowExtTextInputEvent)) return false;
    postWindowExtTextInput(0, type, text);
    return true;
  }

  @override
  void postMouseEvent(
    int type,
    int x,
    int y,
    int count,
    int buttons,
    int mods,
  ) => _call(_c.postMouseEvent, [type, x, y, count, buttons, mods]);

  @override
  void setTextSelection(int type, int x, int y) =>
      _call(_c.setTextSelection, [type, x, y]);

  @override
  void setGraphicSelection(int type, int x, int y) =>
      _call(_c.setGraphicSelection, [type, x, y]);

  @override
  void resetSelection() => _call(_c.resetSelection);

  @override
  String? textSelection(String mimeType) => using((a) {
    final used = a<Pointer<Char>>();
    final text = _take(
      Pointer.fromAddress(
        _call(_c.getTextSelection, [_str(mimeType, a).address, used.address]),
      ),
    );
    if (used.value != nullptr) malloc.free(used.value);
    return text;
  });

  @override
  bool paste(String mimeType, String data) {
    if (!_has(LokDocumentSlot.paste)) return false;
    return using((a) {
      final bytes = data.toNativeUtf8(allocator: a);
      return _bool(
        _call(_c.paste, [
          _str(mimeType, a).address,
          bytes.address,
          bytes.length,
        ]),
      );
    });
  }

  @override
  bool setViewReadOnly(bool readOnly) {
    if (!_has(LokDocumentSlot.setViewReadOnly)) return false;
    final view = _int(_call(_c.getView));
    _call(_c.setViewReadOnly, [view, readOnly ? 1 : 0]);
    return true;
  }

  @override
  Future<void> postUnoCommand(String command, String argumentsJson) {
    final address = this.address;
    return Isolate.run(
      () => FfiLokDocument(address)._postUno(command, argumentsJson),
    );
  }

  void _postUno(String command, String argumentsJson) => using(
    (a) => _call(_c.postUnoCommand, [
      _str(command, a).address,
      _str(argumentsJson, a).address,
      1,
    ]),
  );

  @override
  String? commandValues(String command) => using(
    (a) => _take(
      Pointer.fromAddress(
        _call(_c.getCommandValues, [_str(command, a).address]),
      ),
    ),
  );

  @override
  bool saveAs(String path, String format, String filterOptions) => using(
    (a) =>
        _int(
          _call(_c.saveAs, [
            _str(Uri.file(path).toString(), a).address,
            _str(format, a).address,
            _str(filterOptions, a).address,
          ]),
        ) !=
        0,
  );

  @override
  Uint8List paintWindow(
    int windowId,
    int x,
    int y,
    int w,
    int h,
    double dpiScale,
  ) {
    final buffer = calloc<Uint8>(w * h * 4);
    try {
      if (dpiScale != 1.0 && _has(LokDocumentSlot.paintWindowDPI)) {
        tomLokInvokePaintDpi(
          _c.paintWindowDPI,
          _doc,
          windowId,
          buffer.cast(),
          x,
          y,
          w,
          h,
          dpiScale,
        );
      } else {
        _call(_c.paintWindow, [windowId, buffer.address, x, y, w, h]);
      }
      return Uint8List.fromList(buffer.asTypedList(w * h * 4));
    } finally {
      calloc.free(buffer);
    }
  }

  @override
  void postWindow(int windowId, int action) => using(
    (a) => _call(_c.postWindow, [windowId, action, _str('', a).address]),
  );

  @override
  void postWindowKeyEvent(int windowId, int type, int charCode, int keyCode) =>
      _call(_c.postWindowKeyEvent, [windowId, type, charCode, keyCode]);

  @override
  void postWindowMouseEvent(
    int windowId,
    int type,
    int x,
    int y,
    int count,
    int buttons,
    int mods,
  ) => _call(_c.postWindowMouseEvent, [
    windowId,
    type,
    x,
    y,
    count,
    buttons,
    mods,
  ]);

  @override
  void postWindowExtTextInput(int windowId, int type, String text) => using(
    (a) => _call(_c.postWindowExtTextInputEvent, [
      windowId,
      type,
      _str(text, a).address,
    ]),
  );

  @override
  void destroy() => _call(_c.destroy);
}
