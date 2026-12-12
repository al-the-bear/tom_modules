// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The exports of the helper's C part (`src/lok_trampoline.c`), built by the
/// package's build hook.
///
/// Where the dylib is found:
///
/// 1. **Beside the executable** ([kTrampolineFileName]): the helper
///    as it lies in the binaries layer, where the `dart build cli` bundle is
///    flattened into one folder (DPPK-2).
/// 2. **Otherwise through Dart's code-asset mapping** (`@Native`): under
///    `dart run` and `dart test` (the hook's output), and in the unflattened
///    bundle, whose snapshot names the dylib as `../lib/<name>` relative to
///    the executable.
///
/// The mapping is a path in the snapshot, not a Mach-O load command, so
/// `install_name_tool` cannot redirect it; hence the first step.
@DefaultAsset('package:tom_office_host/lok_trampoline.dart')
library;

import 'dart:ffi';
import 'dart:io';

import 'lok_bindings.g.dart';

/// The trampoline's file name on this platform, as the build hook names it:
/// `libtom_office_host_lok.dylib` (macOS), `libtom_office_host_lok.so`
/// (Linux), `tom_office_host_lok.dll` (Windows).
final kTrampolineFileName = Platform.isWindows
    ? 'tom_office_host_lok.dll'
    : Platform.isMacOS
    ? 'libtom_office_host_lok.dylib'
    : 'libtom_office_host_lok.so';

/// The Dart listener's native signature: type, the payload copy (freed by
/// Dart with [tomLokFree]), its length, and the tag given to
/// `registerCallback`.
typedef TomLokListenerNative =
    Void Function(Int32, Pointer<Char>, Int64, IntPtr);

typedef _InitN = Pointer<LibreOfficeKit> Function(Pointer<Char>, Pointer<Char>);
typedef _SetListenerN =
    Void Function(Pointer<NativeFunction<TomLokListenerNative>>);
typedef _CallbackPointerN = LibreOfficeKitCallback Function();
typedef _FreeN = Void Function(Pointer<Void>);
typedef _SetPasswordN = Void Function(Pointer<LibreOfficeKit>, Pointer<Char>);
typedef _AskedN = Int Function();
typedef _InvokeN =
    Int64 Function(
      Pointer<Void>,
      Int64,
      Int64,
      Int64,
      Int64,
      Int64,
      Int64,
      Int64,
      Int64,
      Int64,
      Int64,
    );
typedef _InvokeD =
    int Function(
      Pointer<Void>,
      int,
      int,
      int,
      int,
      int,
      int,
      int,
      int,
      int,
      int,
    );
typedef _PaintDpiN =
    Void Function(
      Pointer<Void>,
      Pointer<LibreOfficeKitDocument>,
      UnsignedInt,
      Pointer<UnsignedChar>,
      Int,
      Int,
      Int,
      Int,
      Double,
    );
typedef _PaintPartTileN =
    Void Function(
      Pointer<Void>,
      Pointer<LibreOfficeKitDocument>,
      Pointer<UnsignedChar>,
      Int,
      Int,
      Int,
      Int,
      Int,
      Int,
      Int,
      Int,
    );
typedef _PaintPartTileD =
    void Function(
      Pointer<Void>,
      Pointer<LibreOfficeKitDocument>,
      Pointer<UnsignedChar>,
      int,
      int,
      int,
      int,
      int,
      int,
      int,
      int,
    );
typedef _PaintDpiD =
    void Function(
      Pointer<Void>,
      Pointer<LibreOfficeKitDocument>,
      int,
      Pointer<UnsignedChar>,
      int,
      int,
      int,
      int,
      double,
    );

@Native<_InitN>(symbol: 'tom_lok_init_2')
external Pointer<LibreOfficeKit> _init2(Pointer<Char> a, Pointer<Char> b);

@Native<_SetListenerN>(symbol: 'tom_lok_set_listener')
external void _setListener(
  Pointer<NativeFunction<TomLokListenerNative>> listener,
);

@Native<_CallbackPointerN>(symbol: 'tom_lok_callback_pointer')
external LibreOfficeKitCallback _callbackPointer();

@Native<_FreeN>(symbol: 'tom_lok_free')
external void _free(Pointer<Void> pointer);

@Native<_SetPasswordN>(symbol: 'tom_lok_set_password_answer')
external void _setPassword(Pointer<LibreOfficeKit> kit, Pointer<Char> pw);

@Native<_AskedN>(symbol: 'tom_lok_password_asked')
external int _asked();

@Native<_AskedN>(symbol: 'tom_lok_focus_frames')
external int _focusFrames();

@Native<_InitN>(symbol: 'tom_lok_init_loop')
external Pointer<LibreOfficeKit> _initLoop(Pointer<Char> a, Pointer<Char> b);

@Native<_InvokeN>(symbol: 'tom_lok_invoke')
external int _invoke(
  Pointer<Void> fn,
  int a0,
  int a1,
  int a2,
  int a3,
  int a4,
  int a5,
  int a6,
  int a7,
  int a8,
  int a9,
);

@Native<_PaintPartTileN>(symbol: 'tom_lok_invoke_paint_part_tile')
external void _invokePaintPartTile(
  Pointer<Void> fn,
  Pointer<LibreOfficeKitDocument> doc,
  Pointer<UnsignedChar> buffer,
  int part,
  int mode,
  int canvasWidth,
  int canvasHeight,
  int x,
  int y,
  int w,
  int h,
);

@Native<_PaintDpiN>(symbol: 'tom_lok_invoke_paint_dpi')
external void _invokePaintDpi(
  Pointer<Void> fn,
  Pointer<LibreOfficeKitDocument> doc,
  int windowId,
  Pointer<UnsignedChar> buffer,
  int x,
  int y,
  int w,
  int h,
  double scale,
);

/// Where the trampoline was loaded from: the path beside the executable, or
/// `null` for Dart's code-asset mapping.
String? get trampolineSource => _Trampoline.instance.source;

/// The trampoline's exports, resolved once.
final class _Trampoline {
  _Trampoline._(this.source, DynamicLibrary? lib)
    : init2 = lib == null
          ? _init2
          : lib.lookupFunction<
              _InitN,
              Pointer<LibreOfficeKit> Function(Pointer<Char>, Pointer<Char>)
            >('tom_lok_init_2'),
      setListener = lib == null
          ? _setListener
          : lib.lookupFunction<
              _SetListenerN,
              void Function(Pointer<NativeFunction<TomLokListenerNative>>)
            >('tom_lok_set_listener'),
      callbackPointer = lib == null
          ? _callbackPointer
          : lib.lookupFunction<
              _CallbackPointerN,
              LibreOfficeKitCallback Function()
            >('tom_lok_callback_pointer'),
      free = lib == null
          ? _free
          : lib.lookupFunction<_FreeN, void Function(Pointer<Void>)>(
              'tom_lok_free',
            ),
      setPassword = lib == null
          ? _setPassword
          : lib.lookupFunction<
              _SetPasswordN,
              void Function(Pointer<LibreOfficeKit>, Pointer<Char>)
            >('tom_lok_set_password_answer'),
      asked = lib == null
          ? _asked
          : lib.lookupFunction<_AskedN, int Function()>(
              'tom_lok_password_asked',
            ),
      focusFrames = lib == null
          ? _focusFrames
          : lib.lookupFunction<_AskedN, int Function()>('tom_lok_focus_frames'),
      initLoop = lib == null
          ? _initLoop
          : lib.lookupFunction<
              _InitN,
              Pointer<LibreOfficeKit> Function(Pointer<Char>, Pointer<Char>)
            >('tom_lok_init_loop'),
      invoke = lib == null
          ? _invoke
          : lib.lookupFunction<_InvokeN, _InvokeD>('tom_lok_invoke'),
      invokePaintPartTile = lib == null
          ? _invokePaintPartTile
          : lib.lookupFunction<_PaintPartTileN, _PaintPartTileD>(
              'tom_lok_invoke_paint_part_tile',
            ),
      invokePaintDpi = lib == null
          ? _invokePaintDpi
          : lib.lookupFunction<_PaintDpiN, _PaintDpiD>(
              'tom_lok_invoke_paint_dpi',
            );

  static final instance = _load();

  static _Trampoline _load() {
    final beside =
        '${File(Platform.resolvedExecutable).parent.path}'
        '${Platform.pathSeparator}$kTrampolineFileName';
    if (File(beside).existsSync()) {
      return _Trampoline._(beside, DynamicLibrary.open(beside));
    }
    return _Trampoline._(null, null);
  }

  final String? source;
  final Pointer<LibreOfficeKit> Function(Pointer<Char>, Pointer<Char>) init2;
  final void Function(Pointer<NativeFunction<TomLokListenerNative>>)
  setListener;
  final LibreOfficeKitCallback Function() callbackPointer;
  final void Function(Pointer<Void>) free;
  final void Function(Pointer<LibreOfficeKit>, Pointer<Char>) setPassword;
  final int Function() asked;
  final int Function() focusFrames;
  final Pointer<LibreOfficeKit> Function(Pointer<Char>, Pointer<Char>) initLoop;
  final _InvokeD invoke;
  final _PaintPartTileD invokePaintPartTile;
  final _PaintDpiD invokePaintDpi;
}

/// `lok_init_2`, which the header defines static inline.
Pointer<LibreOfficeKit> tomLokInit2(
  Pointer<Char> installPath,
  Pointer<Char> userProfileUrl,
) => _Trampoline.instance.init2(installPath, userProfileUrl);

/// Sets the Dart listener every callback is handed to.
void tomLokSetListener(
  Pointer<NativeFunction<TomLokListenerNative>> listener,
) => _Trampoline.instance.setListener(listener);

/// The callback to register with LibreOfficeKit.
LibreOfficeKitCallback tomLokCallbackPointer() =>
    _Trampoline.instance.callbackPointer();

/// Frees a payload copy.
void tomLokFree(Pointer<Void> pointer) => _Trampoline.instance.free(pointer);

/// Arms the answer to the next password request (`nullptr`: cancel).
void tomLokSetPasswordAnswer(
  Pointer<LibreOfficeKit> kit,
  Pointer<Char> password,
) => _Trampoline.instance.setPassword(kit, password);

/// The password kinds asked for since the last arming (see the C source).
int tomLokPasswordAsked() => _Trampoline.instance.asked();

/// Starts LibreOfficeKit as [tomLokInit2]; on Windows every later
/// [tomLokInvoke] then runs on LibreOffice's main thread (a message hook
/// there). `nullptr` when it did not load.
Pointer<LibreOfficeKit> tomLokInitLoop(
  Pointer<Char> installPath,
  Pointer<Char> userProfileUrl,
) => _Trampoline.instance.initLoop(installPath, userProfileUrl);

/// Calls the LibreOfficeKit function [fn] with [args] (integers and pointer
/// addresses, at most eight, so all are passed in registers) and answers its result as a 64-bit integer; on
/// Windows on LibreOffice's thread.
int tomLokInvoke(Pointer<NativeFunction> fn, [List<int> args = const []]) {
  assert(args.length <= 8, 'at most eight arguments');
  int at(int i) => i < args.length ? args[i] : 0;
  return _Trampoline.instance.invoke(
    fn.cast(),
    at(0),
    at(1),
    at(2),
    at(3),
    at(4),
    at(5),
    at(6),
    at(7),
    at(8),
    at(9),
  );
}

/// `paintWindowDPI` through [tomLokInvoke]'s path (its last argument is a
/// double).
void tomLokInvokePaintDpi(
  Pointer<NativeFunction> fn,
  Pointer<LibreOfficeKitDocument> doc,
  int windowId,
  Pointer<UnsignedChar> buffer,
  int x,
  int y,
  int w,
  int h,
  double scale,
) => _Trampoline.instance.invokePaintDpi(
  fn.cast(),
  doc,
  windowId,
  buffer,
  x,
  y,
  w,
  h,
  scale,
);

/// `paintPartTile` through [tomLokInvoke]'s path (ten arguments).
void tomLokInvokePaintPartTile(
  Pointer<NativeFunction> fn,
  Pointer<LibreOfficeKitDocument> doc,
  Pointer<UnsignedChar> buffer,
  int part,
  int mode,
  int canvasWidth,
  int canvasHeight,
  int x,
  int y,
  int w,
  int h,
) => _Trampoline.instance.invokePaintPartTile(
  fn.cast(),
  doc,
  buffer,
  part,
  mode,
  canvasWidth,
  canvasHeight,
  x,
  y,
  w,
  h,
);

/// On Windows, gives LibreOffice's frame windows the focus, so that the
/// document's frame is the desktop's active frame and `postUnoCommand` has a
/// target; answers how many it found (0 elsewhere, -1 before init).
int tomLokFocusFrames() => _Trampoline.instance.focusFrames();
