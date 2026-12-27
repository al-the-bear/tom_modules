# Building tom_office_host

## The executable

```sh
dart build cli -t bin/tom_office_host.dart
```

The bundle is `build/cli/<os>_<arch>/bundle/`: `bin/tom_office_host` and, in
`lib/`, the trampoline's dylib. `dart build cli` (not `dart compile exe`) is
needed because only it runs the build hook and bundles the native asset. The
office editor runs the bundle from the binaries layer.

Run from source, as the integration test does:

```sh
dart run bin/tom_office_host.dart --program /Applications/LibreOffice.app/Contents/Frameworks \
    --profile file:///tmp/office-host/manual/profile --protocol 1
```

`dart run` runs the build hook too; its "Running build hooks..." goes to
stderr, so stdout stays protocol frames only.

## Into the binaries layer

```sh
buildkit :versioner :compiler     # in tom_ai/modules/tom_office_host, on mbp
```

`buildkit.yaml` holds the `versioner:` stanza (`variable-prefix: officeHost`,
writing `lib/src/version.versioner.dart`, which `lib/src/version.dart` reads)
and a `compiler:` pipeline for `darwin-arm64` only. The pipeline:

1. runs `dart build cli -t bin/tom_office_host.dart`;
2. copies the bundle flattened into `$TOM_BINARY_PATH/darwin-arm64/`
   (`tom_binaries/tom/darwin-arm64/`, DPPK-2): `tom_office_host` and
   `libtom_office_host_lok.dylib` side by side;
3. sets the dylib's install name to
   `@executable_path/libtom_office_host_lok.dylib` (`install_name_tool -id`);
4. re-signs both ad hoc (`codesign --force --sign -`);
5. renames both into place: the copies are written as `.<name>.new` first,
   because a signed executable overwritten in place hangs every later start
   of it in the kernel;
6. runs `dart run tool/check_hello.dart <helper> --beside`: it starts the
   copied helper, expects `hello` of protocol 1, sends `close`, expects
   `closed` and exit 0, and checks that the helper loaded its trampoline from
   beside itself.

**Why the helper loads the trampoline itself.** The bundle's snapshot names
the code asset as `../lib/libtom_office_host_lok.dylib` relative to the
executable, and Dart opens it with `dlopen`. That is a path inside the
snapshot, not a Mach-O load command, so `install_name_tool -change` cannot
redirect it; flattened, the mapping points at `tom_binaries/tom/lib/`. So
`lib/src/lok/trampoline.dart` first opens `libtom_office_host_lok.dylib`
beside `Platform.resolvedExecutable` and falls back to the code-asset mapping
(`@Native`) everywhere else: `dart run`, `dart test`, the unflattened bundle.
The helper's log names where it loaded it from (`trampoline: …`).

Then commit the two files in `tom_binaries` with `/tom_push_binaries`.

## The C part

`hook/build.dart` compiles `src/lok_trampoline.c` with `native_toolchain_c`
(as `tom_ai/basics/tom_pqc` does for its vendored C), against the headers in
`third_party/libreofficekit/`, into the code asset
`package:tom_office_host/lok_trampoline.dart`. On macOS it also builds the
first spike's trampoline (`tool/spike/native/`, asset
`spike/lok_trampoline.dart`) until todo later24 removes the spike; that file
is not ported.

Per platform:

- **macOS, Linux:** C11 (`-std=c11`, `_POSIX_C_SOURCE` for `strdup` on
  glibc), `<stdatomic.h>`, exports by `visibility("default")`. The library is
  `libtom_office_host_lok.dylib` / `.so`.
- **Windows (MSVC):** compiled as C++ (`language: Language.cpp`, `/TP`),
  because `LibreOfficeKitInit.h`'s Windows branch is C++ (`reinterpret_cast`;
  it also uses `assert` without including it). The atomics are the
  Interlocked functions, the exports `extern "C" __declspec(dllexport)`. The
  library is `tom_office_host_lok.dll` (no `lib` prefix). `tom_lok_init_2`
  first adds LibreOffice's program folder to the DLL search path
  (`SetDllDirectoryW`): the DLLs `mergedlo.dll` needs are not found from a
  process started elsewhere.

The trampoline:

- exports `lok_init_2` (static inline in the header) as `tom_lok_init_2`;
- copies every callback payload (`strdup`) before LibreOfficeKit frees it, and
  hands the copy to the Dart `NativeCallable.listener`, which frees it;
- answers `DOCUMENT_PASSWORD(_TO_MODIFY)` from LibreOffice's thread with the
  answer armed before the load (`tom_lok_set_password_answer`), once per
  arming, and records what was asked (`tom_lok_password_asked`). Calling
  `setDocumentPassword` before the load crashes LibreOffice 26.8.3.1.

## The bindings

```sh
dart run ffigen --config tool/ffigen.yaml
```

It writes `lib/src/lok/lok_bindings.g.dart` (committed, excluded from
analysis): the structs, function-pointer typedefs and enums of the headers.
The headers export no functions; every call goes through the classes'
function pointers. FFIgen needs libclang (the Command Line Tools' one is
found on macOS).

## Taking in new LibreOfficeKit headers

1. Fetch `LibreOfficeKit.h`, `LibreOfficeKitEnums.h`, `LibreOfficeKitInit.h`
   and `LibreOfficeKitTypes.h` unchanged from `include/LibreOfficeKit/` of the
   release tag (`libreoffice-<version>`) into `third_party/libreofficekit/`.
2. Update `SOURCE.md` there: the tag, the commit, the date.
3. Regenerate the bindings (above).
4. Run the tests: `LOK-SLOTS-1` checks the function slots the helper checks
   against `nSize` (`LokDocumentSlot`), and `LOK-NAMES-1` the callback names
   (`LokCallbackType.names`) against the new headers; fix the tables where
   they fail.
5. Run the integration test against a LibreOffice of that version.

## Tests

```sh
testkit :test                         # all, the LibreOffice ones included
dart test -x libreoffice              # without LibreOffice
```

The integration test (`test/integration_test.dart`, tag `libreoffice`) needs
LibreOffice (`TOM_LIBREOFFICE_PROGRAM`, default where TDF's installer puts it:
the macOS application, the newest `/opt/libreoffice*/program`,
`C:\Program Files\LibreOffice\program`) and the
tom_forge sample set (`TOM_OFFICE_SAMPLES`, default the quest's
`samples/files`); without them it skips. Each helper it starts loads
LibreOffice (about 1.5–3 GB of memory with a document), so it needs free
memory: on a machine short of it, process starts stall.

## What setViewReadOnly covers

`viewReadOnly` calls LibreOfficeKit's `setViewReadOnly` on the helper's view.
The office editor sends it while it holds a document read-only that
LibreOffice holds writable (`isGuardedReadOnly`), under its own guards. What
a read-only view refuses was checked against LibreOffice 26.8.3.1 on macOS
(2026-12-08): each route on a document opened writable with the view set
read-only, the document saved to a scratch file before each route (so
`.uno:ModifiedStatus=true` names the route that changed it).

| Route | Writer | Calc | Impress |
| --- | --- | --- | --- |
| A key with a character (`key` with `charCode`) | refused | refused | — |
| Input-method text (`textInput`) | refused | — | — |
| Return, Backspace, Delete (`key` without a character) | change it | Delete changes it | — |
| `paste` | changes it | changes it | changes it |
| Editing UNO commands (`.uno:Bold`, `.uno:InsertPagebreak`, `.uno:InsertRows`, `.uno:InsertPage`, `.uno:DeletePage`, Replace All through `.uno:ExecuteSearch`) | change it | change it | change it |
| Dialog commands (`.uno:SearchDialog`, `.uno:FontDialog`, `.uno:FormatCellDialog`, `.uno:PageSetup`) | the dialog opens | the dialog opens | the dialog opens |
| A click on a check-box content control or a legacy form check box (`FORMCHECKBOX`) | toggles it | — | — |

Drags and a double click followed by typing changed nothing in the check,
but not because of the read-only view (they did not change the scratch
documents either way), so they say nothing about it. After
`viewReadOnly false` every route edits again.

So a read-only view is a second layer under the editor's guards, not a
replacement: the guards drop every route above but the click on a check box,
which the read-only view does not stop either. That gap is accepted: the
tom_forge todo `forgero7d_alhi-office-guarded-click-gap-after-view-read-only`
decided to leave it, so that a plain click keeps placing the cursor,
following a link and selecting a shape (the editor's `OE-RO-12` keeps the
click going through). `OFFICE-HOST-LO-5` keeps the typed text refused, editing back
after `false`, and the click on a check-box content control still toggling
it: it fails once a later LibreOffice refuses the click, and then this
section and Forge's `ui_authorization.md` are to be updated.

## Linux and Windows

The helper is built on each platform itself (no cross-compiling: the C part
needs that platform's compiler): Linux x64 on bigbeast (gcc / clang), Windows
x64 on legiondary01 (Visual Studio 2022 Build Tools, found by
`native_toolchain_c`). In `tom_ai/modules/tom_office_host`:

```sh
dart build cli -t bin/tom_office_host.dart
dart run tool/install_helper.dart   # copies into $TOM_BINARY_PATH/<platform>/, checks hello
```

`buildkit :compiler` runs both (the `compiler:` pipeline for `linux-x64` and
`win32-x64`). `tool/install_helper.dart` is Dart so that the step runs the
same on Windows; it installs with `tool/install_bundle.dart`, writing every
file under a new name and renaming it into place, fails when a file of the
bundle is left out or differs, then runs `tool/check_hello.dart`:

- **Windows:** flattened, `tom_office_host.exe` and `tom_office_host_lok.dll`
  side by side; the check runs with `--beside`.
- **Linux:** since Dart 3.14 `bin/tom_office_host` is a launcher and the
  program is `lib/libdartaottom_office_host.so`, which the launcher loads only
  from `../lib/` of its real folder: a flattened copy takes its first argument
  for the program. So the bundle is kept as
  `$TOM_BINARY_PATH/linux-x64/tom_office_host.bundle/{bin,lib}/`, and
  `linux-x64/tom_office_host` is a symbolic link to its executable (the
  office editor and `TomNativeBinaries` find the link; the launcher resolves
  it). The trampoline is the build hook's code asset in the same `lib/`, so
  the check runs without `--beside`. Files an earlier flattened install left
  beside the link are removed.

What Windows needs beyond the build:

- **System file locking off.** LibreOffice on Windows keeps an open
  document's file, and after a save the file saved, open with a sharing lock,
  so a save's temporary file cannot replace the original and the file reads
  as unwritable. The helper writes `UseDocumentSystemFileLocking = false`
  into a new private profile before `lok_init_2` (`writeProfileOptions`);
  LibreOffice's own `.~lock.*#` file stays.
- **A short profile path.** A profile deep in a folder tree (e.g. under a
  package's `.dart_tool`) passes `MAX_PATH` with LibreOffice's own files, and
  `lok_init_2` never returns. The launcher's profiles live under the system
  temp folder; the integration test uses it on Windows.
- **Leaving.** `exit()` runs LibreOffice's DLL detach handlers while its
  threads run and crashes after `closed`; on Windows the helper ends with
  `TerminateProcess` once its output is flushed.
- **Calls on LibreOffice's main thread.** LibreOffice's windows belong to its
  main thread ("VCL Main", started by `lok_init_2`), and Windows sends that
  thread a message whenever another thread changes one of them. A call from
  the helper's thread that touches a window (Calc's and Impress's loads do,
  through `SetWindowPos`; `.uno:SaveAs` too) deadlocks while that thread waits
  for the SolarMutex the call holds. So every LibreOfficeKit call goes through
  `tom_lok_invoke` (`lib/src/lok/ffi_lok.dart`); on Windows it queues the call,
  wakes the main thread with an empty thread message, and a `WH_GETMESSAGE`
  hook on that thread (found by its name, `GetThreadDescription`) runs the
  queue there, one call at a time; macOS and Linux call at once.
  LibreOfficeKit's `runLoop` (unipoll) is no way out in 26.8.3.1: under
  unipoll `lo_initialize` sets VCL up itself, and `runLoop`'s
  `soffice_main` then returns without running the main loop.
- **The focus.** LibreOffice dispatches a UNO command to the desktop's
  active frame, which a frame becomes when its window gets the focus; the
  document's window is real but never shown on Windows, so after a load
  `tom_lok_focus_frames` gives LibreOffice's frame windows (`SALFRAME*`) the
  focus on its main thread. Without it every `postUnoCommand` fails with
  "Failed to dispatch".
- **Dialogs are native.** LibreOffice 26.8.3.1's `paintWindow` writes nothing
  into the caller's buffer on Windows (its tiles copy their bitmap back, its
  windows do not), so the helper reports dialogs `native` and LibreOffice
  shows them on the desktop itself; input and close still go through
  LibreOfficeKit.
- **The generic call.** `tom_lok_invoke` passes up to eight integer or pointer
  arguments, all in registers on x64 and arm64, so one C signature serves
  every call. `paintPartTile` (ten arguments: Apple's arm64 packs stack
  arguments by their size) and `paintWindowDPI` (a `double`) have typed
  wrappers.
