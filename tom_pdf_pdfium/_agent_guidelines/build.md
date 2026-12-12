# Building and testing tom_pdf_pdfium

## PDFium

The library is not in this package. It lives in the binaries layer,
`tom_binaries/pdfium/<platform>/`: `darwin-arm64` (`libpdfium.dylib`,
re-signed ad hoc), `android-arm64` and `android-x64` (`libpdfium.so`),
`ios-arm64` and `ios-arm64-simulator` (`libpdfium.dylib`), each with
`LICENSE`, `licenses/` and `pdfium.version.json` (the release tag, the
asset's and the library's SHA-256, the build arguments). On a desktop
`TomPdfiumLocator` finds it from `TOM_BINARY_PATH`'s parent and refuses a
library whose version file names another release than `kPdfiumBindingsTag`
(`lib/src/bindings_tag.dart`). For Android and iOS the build hook
(`hook/build.dart`) bundles the target's build into the application, after
the same check and the library's SHA-256; it finds the binaries layer from
this package's folder (`../../../tom_binaries/pdfium/`), since a hook runs
with a filtered environment.

## Taking in a PDFium release

All of these together, in one change:

1. Download the release's `pdfium-mac-arm64.tgz`, `pdfium-android-arm64.tgz`,
   `pdfium-android-x64.tgz`, `pdfium-ios-device-arm64.tgz` and
   `pdfium-ios-simulator-arm64.tgz` from
   [pdfium-binaries](https://github.com/bblanchon/pdfium-binaries/releases)
   (the variants without V8 and XFA) and check each SHA-256 against the
   digest GitHub records for the asset
   (`gh api repos/bblanchon/pdfium-binaries/releases/tags/<tag>`).
2. In the binaries layer, per platform folder: replace the library (the
   macOS one re-signed: `codesign -s - -f libpdfium.dylib`; the mobile ones
   as published, the application's build signs them), `LICENSE`,
   `licenses/`, and update `pdfium.version.json` (tag, version, asset and
   library SHA-256, build arguments from the archive's `args.gn`, date).
   Push with `/tom_push_binaries`.
3. Here: replace `third_party/pdfium/licenses/` with the union of the
   archives' `licenses/` and their `LICENSE` as `pdfium-binaries.txt`, and
   update `kPdfiumLicenses` (`lib/src/licenses.dart`); check that no licence
   names an LGPL or GPL part that is built in (L-4).
4. Here: replace `third_party/pdfium/include/` with the archive's `include/`
   (leave out `fpdfview.h.orig`), update `third_party/pdfium/SOURCE.md` and
   `LICENSE` (the archive's `licenses/pdfium.txt`).
5. Regenerate the bindings (below) and set `kPdfiumBindingsTag` to the new
   tag.
6. Run every test, the `pdfium` ones included. `PDFIUM-SAVE-1` shows whether
   the new PDFium still needs the cross-reference fix (when it writes
   `/Type /XRef` itself, the fix is a no-op).

## The bindings

```sh
dart run ffigen --config tool/ffigen.yaml
```

It writes `lib/src/pdfium_bindings.g.dart` (committed, excluded from
analysis): only the functions `tool/ffigen.yaml` lists, as a class over a
`DynamicLibrary` (the library is opened at runtime from the locator's path).
A new call means adding it to the list and regenerating. FFIgen needs
libclang (the Command Line Tools' one is found on macOS).

## Tests

```sh
testkit :test                   # all, the PDFium ones included
flutter test -x pdfium          # without PDFium
```

- `test/units_test.dart`: the cross-reference fix, the locator and the
  library as the editor's engine status, without the library.
- `test/mobile_test.dart`: where the locator looks on Android and iOS, what
  the build hook bundles for which target, the binaries layer's mobile
  builds against their version files, and the notices registered for the
  licence page. The editor
  widget's own tests run against the fake engine in `tom_pdf_editor`.
- `test/integration/` (tag `pdfium`): the engine and the controller on the
  real library over the tom_forge sample set (`TOM_PDF_SAMPLES` overrides the
  folder); they skip where either is missing. On macOS `PDFIUM-SAVE-1` also
  opens the saved files with PDFKit (Preview's engine), with and without the
  cross-reference fix. `PDF-ANNOT-1` creates, changes and removes
  annotations, saves incrementally (the original bytes a prefix of the
  saved file), reopens and has PDFKit list them. `PDF-FORM-1` (engine) and
  `PDF-REAL-5` (controller) fill `pdf-form`'s text fields and checkboxes,
  undo, redo, save, reopen and have PDFKit read the values.
- Chrome's viewer cannot be screenshotted headless (the PDF plugin does not
  draw there); to check a saved file in it, start Chrome with
  `--remote-debugging-port` and take `Page.captureScreenshot` over the
  DevTools protocol.

## The example app

`example/` is the editor on the real library, for macOS, Android and iOS.
Without `TOM_PDF_FILE` (always on a phone) it opens a sample PDF it makes
(`buildSamplePdf`) through an in-memory file system and the storage hook:

```sh
cd example
TOM_PDF_FILE=/path/to/a.pdf flutter run -d macos
flutter test integration_test -d macos   # the samples: open, scroll, zoom, search, copy
flutter test integration_test/memory_fs_test.dart -d <simulator or emulator id>
```

`PDF-MEM-1` opens the sample through an in-memory file system, annotates it
and saves it back through it, on whichever device it runs: macOS, the iOS
simulator (arm64) and an Android emulator (arm64) are where it was run. An
Apple-silicon Mac runs no x64 Android image: `flutter build apk
--target-platform android-x64` and `unzip -l` show that APK carries
`lib/x86_64/libpdfium.so`; `flutter build ios --no-codesign` that the device
build carries `pdfium.framework`. The iOS deployment target is 17.0, the one
the pdfium-binaries iOS build is made for.

It is unsandboxed like `tom_forge_app`: the App Sandbox blocks loading
PDFium from the binaries layer.
