# Third-party components

| Component | Where | Licence | How it is used |
| --- | --- | --- | --- |
| PDFium (PDFium 159.0.8152.0, pdfium-binaries `chromium/8152`) — headers | [`third_party/pdfium/include/`](third_party/pdfium/SOURCE.md) | BSD-3-Clause ([text](third_party/pdfium/LICENSE)) | unmodified; FFIgen reads them into `lib/src/pdfium/pdfium_bindings.g.dart` |
| PDFium — the library | the binaries layer, `tom_binaries/pdfium/<platform>/`: `darwin-arm64/libpdfium.dylib`, `android-arm64/` and `android-x64/libpdfium.so`, `ios-arm64/` and `ios-arm64-simulator/libpdfium.dylib` (each with its `pdfium.version.json`: asset and library SHA-256) | BSD-3-Clause, with the third-party code built into it under permissive licences (FreeType under its FTL, HarfBuzz, ICU, libjpeg-turbo, OpenJPEG, libpng, zlib, Little CMS, abseil, …; Android also Catapult, cpu_features, libunwind): one text each in the platform folder's `licenses/` | not in this package; on a desktop `TomPdfiumLocator` finds it, on Android and iOS the build hook bundles it into the application |
| pdfium-binaries build scripts | `tom_binaries/pdfium/<platform>/LICENSE` | MIT (Benoît Blanchon) | the scripts that built the library; nothing of them is in this package |
| The notices | [`third_party/pdfium/licenses/`](third_party/pdfium/licenses/) | the texts themselves, unmodified (FreeType's is Latin-1, as published) | the union of the platforms' `licenses/` and the build scripts' `LICENSE` (`pdfium-binaries.txt`), shipped as assets and put on the application's licence page by `registerPdfiumLicenses` |

Nothing built into the PDFium library is copyleft, on any platform (the GPL
texts in ICU's licence file are for ICU's Autoconf scripts, which are not
built in; FreeType is taken under its FTL, whose credit line is its
notice). In particular the iOS build, which is signed into one application
with everything else, contains no LGPL part (legal L-4 in the webwork
quest). Forge's licence audit covers the package.

The Dart packages it depends on are listed with their licences by
`flutter pub deps`; all are permissive (BSD-3-Clause, MIT, Apache-2.0).
