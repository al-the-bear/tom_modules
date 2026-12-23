# Changelog

## 0.4.0

- **Texts and grades through resource files.** Every word the tab shows is
  an entry of `lib/resources/tom_office_zetaoffice_en.json`, read by an id
  relative to the package (the workspace guideline `i18n.md`); the view's
  buttons are declared in `lib/resources/tom_office_zetaoffice_auth.json`
  (`download.loadButton` and `download.downloadButton` tagged `external`,
  `file.downloadButton` and `file.downloadInsteadButton` `export`,
  `processGone.reopenButton`, `failed.tryAgainButton`) and graded: `none`
  leaves a button out, below `full` it is inactive under the tooltip
  *You may not change this*.
- **Where the words are read.** `TomZetaOfficeView` is a Tom widget and its
  constructor is no longer `const`; it and `TomZetaOfficeController` read
  under the scope they are constructed in when its id is
  `tom_office_zetaoffice` (a host's mount), else under the package's scope
  at the root (`tomOfficeZetaOfficeScope`, `tomOfficeZetaOfficeScopeFor`).
  `TomOfficeZetaOfficeTexts.inPackageScope` and `.atRoot` construct them
  there; `TomOfficeZetaOfficeGrades.grade` reads a grade beside the texts.
- **Messages as references.** The controller keeps its error and status
  line as text references and resolves them when read (`error`,
  `statusText` still answer a `String`); notices are resolved when they are
  handed to the host. `zetaOfficeReason` takes the `TomTexts` to read in
  (default: the package's scope at the root). Sizes and durations are
  parameters formatted by the entries; the cache's damage reason stays its
  diagnostic, shown as a parameter.
- The example installs the texts `buildkit :tom-resources` assembles
  (`example/buildkit.yaml`) before its first widget.

## 0.3.0

- **The web route** (FQ-4 (b)), `package:tom_office_zetaoffice/web.dart`:
  ZetaOffice in an iframe of the application's page, loaded by the browser
  from allotropia's CDN after the user agrees (`TomZetaOfficeWebFiles`; the
  prompt names the size, the browser's cache and the memory), the host page
  from the application's assets and the document and its saves as blob URLs
  (`TomZetaOfficeWebServing`). The page must be cross-origin isolated.
- **The file's download as the fallback**: `TomZetaOfficeController(
  fileDownload:)`, `offersDownload`, `downloadFile`; the tab offers it on the
  prompt and when ZetaOffice fails (`zetaOfficeBrowserDownload` in a
  browser).
- **ZetaOffice ending in use** is reported: the page sends `error` with
  `crashed`, `aborted` (a WebAssembly trap, `Module.onAbort`) or
  `outOfMemory`; the tab fails with the reason and drops the unsaved state.
  `scriptFailed` names the address ZetaOffice could not be loaded from,
  `notIsolated` the headers the server must send.
- **Storage hook**: `TomZetaOfficeController(storage:)`
  (`TomDocumentStorage`); `filePath`, `documentFiles`, `name`.
- `TomZetaOfficeServing.start` takes the document's `access`;
  `TomZetaOfficeServer` no longer takes `files`. `takeSaved` hands on the
  bytes a `saved` message carries as a blob. `TomZetaOfficeFiles.keptByBrowser`.
  `kZetaOfficeAssets` is in `files.dart`.
- The page's messages wait in a queue until the webview's bridge is there (a
  browser installs it only once the frame has loaded: a `notIsolated` or
  `scriptFailed` said before that was lost).
- Example: `lib/web_main.dart` (a DOCX it makes, an in-memory file system),
  the web platform, `integration_test/web_zetaoffice_test.dart`.

## 0.2.0

- Read-only at the host's request: `TomZetaOfficeController.setReadOnly`,
  `isReadOnly`, `isLoadedReadOnly`, `isSwitchingReadOnly`. The page loads
  the document with `ReadOnly` and `LockEditDoc` (at the start through
  `readOnly=1`, an open one again from a copy in the page's memory with its
  unsaved changes), and a dispatch interceptor refuses Replace, Replace All,
  macros and LibreOffice's own save. `save`, `undo` and `redo` are refused
  while read-only.
- Test hook `probeReadOnlyForTest`; integration test `ZO-IT-3` (Writer, Calc,
  Impress); unit tests `ZO-17` to `ZO-19`.

## 0.1.0

- Initial release: the ZetaOffice route of the office editor, out of
  `tom_office_editor` 0.5.0 unchanged in behaviour.
  `package:tom_office_zetaoffice/tom_office_zetaoffice.dart`:
  `TomZetaOfficeView` and `TomZetaOfficeController` (the download prompt
  with the size, the start's progress, ZetaOffice's full interface, save
  with `store()` and *Save as copy* with `storeToURL` through
  `TomBinaryFiles`, undo, redo and dirty through the office editor's
  `TomOfficeEditorHost`), `TomZetaOfficeCache`, `TomZetaOfficeServer`, the
  files, channel and serving interfaces, the trail `kZetaOfficeDebug`.
- `testing.dart`: `FakeZetaOfficeFiles`, `FakeZetaOfficeServing`,
  `FakeZetaOfficeChannel`.
- `assets/zetaoffice/`: the host page and zetajs's `zeta.js` (MIT).
- `example/`: a macOS app opening the samples in ZetaOffice, with its
  integration test.
