# Changelog

## 0.4.0

- **Texts.** The engine status's tab message is an entry of
  `lib/resources/tom_pdf_pdfium_en.json` (`engine.*Message`):
  `TomPdfiumLibrary.userMessage` is a text reference of the package
  (`TomPdfText.library`), which the editor resolves under the package's
  scope at the root wherever it shows it; an application mounts the
  package's texts under its name. `message` stays the English developer
  message for the trail. The worker's own error texts go only to the trail
  (the editor words an open failure from its `PdfOpenError`).
- `kTomPdfiumPackage`.
- Tests: `i18n_coverage_test.dart`, `auth_coverage_test.dart` (no
  interactive element, no declaration), `texts_test.dart`;
  `flutter_test_config.dart` installs the package's and the editor's texts.
- The example installs the texts `buildkit :tom-resources` assembles from
  `tom_pdf_editor` and `tom_pdf_pdfium` (its `buildkit.yaml`), before its
  first widget and in its integration tests.

## 0.3.0

- **Android and iOS** (OR-13 (c)). The build hook (`hook/build.dart`)
  bundles PDFium into an Android or iOS application: the pdfium-binaries
  build of the target from the binaries layer (`tom_binaries/pdfium/
  android-arm64`, `android-x64`, `ios-arm64`, `ios-arm64-simulator`),
  checked against its `pdfium.version.json` (the bindings' release, the
  library's SHA-256). `TomPdfiumLocator` finds it there
  (`mobileLibraryPath`: `libpdfium.so` on Android, the bundle's
  `Frameworks/pdfium.framework/pdfium` on iOS). Android arm and x86 and the
  iOS simulator on x64 have no build. The iOS build needs iOS 17.
- PDFium's notices (its licence, the third-party code built into it, the
  build scripts) ship as assets and go on the application's licence page
  (`registerPdfiumLicenses`, called by `PdfiumEngine.acquire`).
- `kPdfiumBindingsTag` is in `bindings_tag.dart` (free of Flutter, for the
  hook); `library.dart` re-exports it.

## 0.2.0

- `TomPdfiumLocator` looks in the running application's bundle first:
  macOS `<App>.app/Contents/Frameworks/libpdfium.dylib`, then
  `Contents/MacOS/`; Linux beside the executable, then the bundle's `lib/`;
  Windows beside the executable. Then in the binaries layer as before. An
  application started from the Finder or the Start menu sees no
  `TOM_BINARY_PATH`, so a release carries the library in its bundle.
  `bundleFolders` replaces the bundle's folders for tests; `bundlePath` and
  `binariesPath` name the two places.
- `pdfium.version.json` is also read from a macOS bundle's
  `Contents/Resources/`.
- `platform` defaults to the running platform's folder (it was always
  `darwin-arm64`) and is nullable; `platformFolder` answers the one used.
- The lookup is `tom_basics`' `TomNativeBinaries` (`tom_basics: ^3.4.0`).

## 0.1.0

- The PDFium engine of the PDF editor as a package of its own (it was part
  of `tom_pdf_editor` 0.1.0): `PdfiumEngine` (one shared worker isolate makes
  every PDFium call; renders by priority, cancellable; documents from a path
  or from bytes; annotations and AcroForm filling through PDFium's form-fill
  environment; incremental saves with the cross-reference fix), the fix
  itself (`fixXrefInFile`, `startxrefOffset`, `xrefTypeInsertionPoint`,
  `fixXrefObject`), `TomPdfiumLocator` and `TomPdfiumLibrary`, the FFIgen
  bindings (`tool/ffigen.yaml`) over the vendored PDFium headers.
- `TomPdfiumLibrary` implements `tom_pdf_editor`'s `TomPdfEngineStatus`: a
  host answers it as `TomPdfEditorHost.engineStatus` and takes it back in
  `startEngine`.
- The engine's tests on the real library (tag `pdfium`) and the example app
  with its macOS integration tests (`example/`).
- A cancel no longer outlives its render. The worker kept every cancelled
  ticket in a set until a render with that ticket came; a cancel that
  arrived while its render ran, or after, stayed there, and dropped the next
  render sent with the same ticket (the first page of the next document
  opened on the shared engine never drew). The worker now drops a queued
  render at once and forgets a cancel that finds none; the engine sends no
  cancel for a ticket it has no render outstanding for, with a trail line
  (`cancel ticket <n>: no render outstanding, ignored`). Test
  `PDFIUM-RENDER-2`.
