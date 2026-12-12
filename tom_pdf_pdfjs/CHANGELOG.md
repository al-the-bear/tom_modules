# Changelog

## Unreleased

- **The web route** (OR-13 (c)). The view runs in a browser: pdf.js and
  Forge's files are the application's own assets, the document a blob URL
  of its bytes, a save handed back by the page as a blob URL and written
  through the host's save rules (`TomPdfJsWebContent`). In a browser only
  the `components` mode runs (the generic viewer's pages are made when
  asked for). Dart's calls reach the page there as posted messages: the
  iframe's `eval` is refused by the page's Content-Security-Policy, which
  stays as it is.
- **`TomPdfJsContent`** delivers pdf.js and the document:
  `TomPdfJsContent.platform()` (the default: the local content server on a
  desktop, `TomPdfJsServedContent` in `package:tom_pdf_pdfjs/io.dart`; the
  application's assets in a browser) or `TomPdfJsOfflineContent` (widget
  tests). `TomPdfJsController(content:)` replaces `server:` and
  `testBaseUri:`; `documentUri` is the URI of the last open (`null` before
  it), `saveUri` is gone (the content's `saveTarget`); the site of a served
  content is `controller.site` from `io.dart`.
- **Storage hook.** `TomPdfJsController(storage:)` takes a
  `TomDocumentStorage`, as the PDFium editor does.
- The components page finds the pdf.js tree from its `pdfjs` parameter
  (default two folders up, as the local server serves it); pdf.js's viewer
  stylesheet is linked by `components.mjs`. The bridge's `save('blob')`
  answers `saved` with a blob URL of the bytes.
- pdf.js's notices go on the application's licence page
  (`registerPdfJsLicenses`, called by `start`); pdf.js ships no `NOTICE`
  file.
- `TomPdfJsController.setReadOnly(readOnly, tooltip:)`: the host's read-only
  request can start and end while the document is open, keeping unsaved
  changes in the page; a page loaded read-only is loaded anew when it ends.
  `hostReadOnly` is a getter now, `readOnlyTooltip` the text the components
  toolbar shows on the tools, undo and redo it greys out.
- The bridge's `setReadOnly(on, tooltip)`: the page takes no annotation or
  form edit. pdf.js's own read-only start only keeps its annotation editor
  off and leaves form fields editable, so a file that cannot be written
  could be changed through its form fields (a save was refused): the page
  is now told after every load while read-only. pdf.js's editors and tool
  buttons take no pointer, form fields no click, key or inserted text,
  pdf.js's own undo, redo and delete keys are dropped. Its styles are
  `pdfjs_forge/read_only.css`, linked by every page (viewer.html's CSP
  refuses an inline style).
- `canUndo` and `canRedo` are false while read-only; `undo` and `redo` are
  refused.
- Tests PDFJS-RO-1, PDFJS-RO-2, PDFJS-BRIDGE-3, PDFJS-SITE-1 and
  PDFJS-SITE-2 extended; `PDFJS-MAC-RO-<mode>` and `PDFJS-MAC-RO2-<mode>`
  against pdf.js 6.5.438 in each mode.

## 0.1.0

- The vendored pdf.js `third_party/pdfjs/6.5.438/build/` (`pdf.mjs`, its worker,
  sandbox and renderer, byte-identical to the release zip) is in the package:
  the `.gitignore` rule `build/` hid it, so a fresh clone had a viewer that
  never started. The rule is `/build/` now; `PDFJS-VENDOR-1` checks the files.

- The pdf.js view of the PDF editor as a package of its own (it was part of
  `tom_pdf_editor` 0.1.0, `pdfjs.dart`): `TomPdfJsView`,
  `TomPdfJsController`, `TomPdfJsChannel` in the modes `integrated`, `full`
  and `components`, pdf.js 6.5.438 (legacy build, vendored unmodified but for
  its Liberation Sans fonts, the OFL 2.1.5 release) with Forge's own files
  (`assets/pdfjs_forge/`), served by `TomLocalContentServer`; saves through
  `TomBinaryFiles` with the conflict banner; the content-process recovery.
- The assets are `packages/tom_pdf_pdfjs/...` (`kPdfJsAssets`,
  `kPdfJsForgeAssets`); `tool/pdfjs_assets.py` keeps the asset list.
- `testing.dart`: `FakePdfJsChannel`.
- The example app (`example/`) with the view's macOS integration tests.
