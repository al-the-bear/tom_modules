# Building and testing tom_pdf_pdfjs

## pdf.js

The vendored pdf.js is `third_party/pdfjs/<version>/` (`pdfjs.version.json`
records the archives and their SHA-256). Taking in a new release:

1. Download `pdfjs-<version>-legacy-dist.zip` (the legacy build: the modern
   one needs ES2026 APIs macOS 15's WebKit lacks) and the npm tarball
   `pdfjs-dist-<version>.tgz`; check their SHA-256 / `integrity`.
2. Replace the folder: the zip's `LICENSE`, `build/` and `web/` without the
   `.map` files; `components/` from the tarball's `legacy/web/pdf_viewer.mjs`,
   `pdf_viewer.css`, `images/` and its `LICENSE`. Update the version file and
   `kPdfJsVersion` (`lib/src/controller.dart`).
   Then re-apply the recorded deviation: pdf.js's GPL Liberation Sans in
   `web/standard_fonts/` are replaced by the OFL Liberation Sans 2.x
   (`deviations` in `pdfjs.version.json`: the archive, its SHA-256 and each
   font's); `PDFJS-LIC-1` fails while a GPL text is in the folder.
3. `buildkit :pipeline pdfjs-assets` writes the asset folders into
   `pubspec.yaml` (`buildkit :pipeline pdfjs-assets-check` fails while they
   are out of date; the D4rt step `tool/steps/pdfjs_assets.dart`).
4. `hostPage` checks that `web/viewer.html` still has the two lines it adds
   beside; run every test, `PDFJS-SITE-1` and the example's
   `integration_test/pdfjs_test.dart` included.

Forge's own files (`assets/pdfjs_forge/`): `options.js` (the viewer's
options), `bridge.mjs` (the bridge and its test hooks), `generic.mjs` (the
bridge on the generic viewer), `integrated.css`, `components.html` /
`.mjs` / `.css`.

## Tests

```sh
flutter test                    # the view against FakePdfJsChannel
```

`test/pdfjs_test.dart`: the content site, the host pages, the bridge both
ways and the save path against the fake channel and the real local server,
`PDFJS-STORE-1` the storage hook over an in-memory file system;
`PDFJS-LIC-1` checks the vendored folder's licences. `test/licenses_test.dart`:
the notices registered for the licence page, every licence file listed.

## The example app

`example/` is the pdf.js view in a window, or in a browser over a sample PDF
in an in-memory file system:

```sh
cd example
TOM_PDF_FILE=/path/to/a.pdf TOM_PDF_VIEW=integrated flutter run -d macos
flutter test integration_test/pdfjs_test.dart -d macos   # all three modes
flutter test integration_test/pdfjs_content_process_test.dart -d macos
flutter run -d chrome                    # the web route; `?trail` in the address: the debug trail
```

The browser's test (`PDFJS-WEB-1`: the sample opens, is saved back as a blob
through the file system and reopened) runs through `flutter drive` with a
chromedriver of the installed Chrome's version listening on port 4444
(`npx @puppeteer/browsers install chromedriver@<version>` into the root's
`ztmp/`, started by hand):

```sh
flutter drive --driver=test_driver/integration_test.dart \
  --target=integration_test/web_memory_test.dart -d web-server \
  --browser-name=chrome --headless
```

`flutter build web` puts pdf.js under `assets/packages/tom_pdf_pdfjs/`, with
every licence file beside what it covers; the web server must serve `.mjs`
as JavaScript (module scripts refuse another type).

It is unsandboxed like `tom_forge_app` and may act as a server (the local
content server). `integration_test/pdfjs_test.dart` reads the saved files
back with PDFium, so the example (only it, as a dev dependency) takes
`tom_pdf_pdfium` and the integration tests need the library in the binaries
layer.
