# tom_pdf_pdfium

The PDFium engine of the PDF editor (`tom_pdf_editor`): `PdfiumEngine`, one
worker isolate shared by every PDF tab that makes every PDFium call over FFI,
the cross-reference fix applied to its saves, `TomPdfiumLocator`, which
finds the PDFium library in the application's bundle or the binaries layer,
and the build hook that bundles PDFium into Android and iOS applications.
`TomPdfEditor` and its controller come from `tom_pdf_editor`; a host gives
them this engine through `TomPdfEditorHost`.

The library itself is not in this package: a desktop release carries it in
its bundle, a development machine has it in the binaries layer
(`tom_binaries/pdfium/<platform>/`), and an Android or iOS application gets
it from the binaries layer through the build hook when it is built. No
webview; the only assets are PDFium's notices.

License: BSD-3-Clause (see [LICENSE](LICENSE)); PDFium is BSD-3-Clause, with
the third-party parts listed in [THIRD_PARTY.md](THIRD_PARTY.md). Not
published (`publish_to: none`).

## Components

| Component | Where | What it does |
| --- | --- | --- |
| Engine | `lib/src/pdfium_engine.dart`, `lib/src/pdfium_worker.dart`, `lib/src/xref_fix.dart` | `PdfiumEngine` (`tom_pdf_editor`'s `TomPdfEngine`), one worker isolate shared by every PDF tab that makes every PDFium call (PDFium is not thread-safe): renders by priority with cancelling, pages and text pages in a window of 12, search page by page, incremental saves with the cross-reference fix (`/Type/XRef` inserted when PDFium leaves it out, so macOS Preview opens the file). |
| Forms | `lib/src/pdfium_worker.dart` | AcroForm text fields, checkboxes and radio buttons are filled through PDFium's form-fill environment (`FPDFDOC_InitFormFillEnvironment`, the `FFI_Invalidate` callback `NativeCallable.isolateLocal` on the worker isolate, `FORM_OnAfterLoadPage` / `FORM_OnBeforeClosePage` following the page window, the focused field's page kept open). In the Select tool a click on a field goes to `FORM_OnLButtonDown` / `Up`; typed text to `FORM_OnChar`; Backspace, Delete, arrows, Home, End, Return and Tab (Shift+Tab) to `FORM_OnKeyDown`; Cmd+A selects the field's text; Cmd+Z first undoes the typing inside the focused field (`FORM_Undo`). The focus is released (`FORM_ForceToKillFocus`) when the editor loses the focus, an annotation tool is chosen, Escape, undo, redo or save. Pages `FFI_Invalidate` names are rendered again with `FPDF_FFLDraw`. Each committed change — a text field's text when it loses the focus, a checkbox or radio button at the click — is one history entry beside the annotations; undo sets the value back (`FORM_SetFocusedAnnot`, `FORM_SelectAllText`, `FORM_ReplaceSelection`; a click for a button). A radio group that had no button on cannot go back to none (PDFium has no call for it): that undo says so. Combo boxes, list boxes, push buttons and signature fields are drawn, not filled; no JavaScript runs. Encrypted documents are not filled (DPPF-3). The history is the editor's: `tom_pdf_editor`'s `TomPdfEditorController` keeps it. |
| Locator | `lib/src/locator.dart`, `lib/src/library.dart` | `TomPdfiumLocator`: the library in the application's bundle, else `tom_binaries/pdfium/<platform>/libpdfium.dylib` from `TOM_BINARY_PATH`'s parent (see *Where the library is looked for*), refused when its `pdfium.version.json` names another release than the bindings (*PDFium not found*, *PDFium version mismatch*); it answers a `TomPdfiumLibrary`, the editor's `TomPdfEngineStatus` (`kPdfiumBindingsTag` the release the bindings were made for). |
| Bindings | `lib/src/pdfium_bindings.g.dart`, `tool/ffigen.yaml`, `third_party/pdfium/include/` | our own FFIgen bindings (DPPF-1) from the pinned release's headers, only the functions used; the headers are the same for every platform's build. |
| Build hook | `hook/build.dart` | Android and iOS (OR-13 (c)): the target's pdfium-binaries build from `tom_binaries/pdfium/` (`android-arm64`, `android-x64`, `ios-arm64`, `ios-arm64-simulator`; found from this package's folder, a hook sees no `TOM_BINARY_PATH`), refused unless its `pdfium.version.json` names `kPdfiumBindingsTag` and its library has the SHA-256 recorded there; bundled as a dynamic library, `libpdfium.so` among the APK's native libraries, `pdfium.framework` in the iOS bundle. Nothing for a desktop, nor for Android arm and x86 or the iOS simulator on x64 (no build). The iOS build needs iOS 17. |
| Notices | `lib/src/licenses.dart`, `third_party/pdfium/licenses/` | PDFium's licence, the licences of the third-party code built into it (the union of the platforms' builds) and the build scripts' licence, as assets; `registerPdfiumLicenses` puts them on Flutter's licence page once, `PdfiumEngine.acquire` calls it. |
| Texts | `lib/resources/` | The engine status's tab message (`TomPdfiumLibrary.userMessage`) is a text reference of the package (`tom_pdf_pdfium_en.json`, `engine.*Message`), which the editor resolves under the package's scope at the root: an application mounts the package's texts under its name. `message` is the English developer message for the trail. |
| Debug | `lib/src/pdfium_trail.dart` | the engine's start and end on the editor's `[PE]` trail (`kPdfEditorDebug`). |

## Entry points

| Import | Holds | Platforms |
| --- | --- | --- |
| `package:tom_pdf_pdfium/tom_pdf_pdfium.dart` | `PdfiumEngine`, `fixXrefInFile` and the cross-reference fix's parts, `TomPdfiumLocator`, `TomPdfiumLibrary`, `TomPdfiumProblem`, `kPdfiumBindingsTag`, `registerPdfiumLicenses` | macOS, Linux, Windows, Android, iOS (`dart:ffi`, `dart:io`) |

## Dependencies

Flutter, `ffi`, `tom_basics` (the bundle-then-binaries lookup,
`native_binaries.dart`), `tom_pdf_editor` by path; `hooks`, `code_assets` and
`crypto` for the build hook.

## Where the library is looked for

On **Android and iOS** `TomPdfiumLocator().locate()` answers the library the
build hook bundled (`mobileLibraryPath`): `libpdfium.so`, which Android's
linker finds by name, or `<App>.app/Frameworks/pdfium.framework/pdfium`;
usable when it opens. On a desktop it takes the first of these that exists:

1. **The running application's bundle**, found from
   `Platform.resolvedExecutable`. macOS:
   `<App>.app/Contents/Frameworks/libpdfium.dylib`, then `Contents/MacOS/`.
   Linux: beside the executable, then the bundle's `lib/` (`libpdfium.so`).
   Windows: beside the executable (`pdfium.dll`). An application started from
   the Finder or the Start menu sees no shell variable, so a release carries
   the library here.
2. **The binaries layer**: `<binaries root>/pdfium/<platform>/<file>`, the
   root being `binariesRoot` or the parent of `$TOM_BINARY_PATH`, the
   platform folder `platform` or the running one (`darwin-arm64`,
   `linux-x64`, `win32-x64`). `flutter run` and `flutter test` reach this
   step.

`libraryPath` replaces both. The release tag is read from
`pdfium.version.json` beside the library, or — in a macOS bundle, which keeps
non-code files out of `Contents/Frameworks/` — from `Contents/Resources/`.
`bundleFolders` and `environment` stand in for the process's, for tests on
fake folders.

## Usage

```dart
import 'package:tom_pdf_editor/tom_pdf_editor.dart';
import 'package:tom_pdf_pdfium/tom_pdf_pdfium.dart';

class MyPdfHost implements TomPdfEditorHost {
  // filePath, name, authorName, files, notice, openLink, historyChanged ...
  @override
  TomPdfiumLibrary get engineStatus => const TomPdfiumLocator().locate();
  @override
  Future<TomPdfEngine> startEngine(TomPdfiumLibrary library) =>
      PdfiumEngine.acquire(library.path!);
}
```

The example app (`example/`) is a complete host for macOS, Android and iOS:
a file named by `TOM_PDF_FILE` on a desktop, else a sample PDF through an
in-memory file system; its integration tests run on each. Building, taking in a PDFium release and the tests:
`_agent_guidelines/build.md` in this package.
