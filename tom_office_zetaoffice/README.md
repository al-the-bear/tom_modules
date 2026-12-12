# tom_office_zetaoffice

The office editor's ZetaOffice route: `TomZetaOfficeView` shows one office
document in ZetaOffice — LibreOffice compiled to WebAssembly, with its full
interface — in a webview. It runs on the same host as the native office
editor (`TomOfficeEditorHost` from
[`tom_office_editor`](../tom_office_editor/)), so a shell opens a document in
either route the same way. On a desktop ZetaOffice's files are downloaded
once at run time after the user confirms and kept on the machine; in a
browser (the web route, below) the browser loads them from allotropia's CDN
after the user confirms. Nothing of ZetaOffice is bundled, hosted or
mirrored.

License: BSD-3-Clause (see [LICENSE](LICENSE)). Third-party notices:
[THIRD_PARTY.md](THIRD_PARTY.md). Not published (`publish_to: none`).

## Components

| Component | Where | What it does |
| --- | --- | --- |
| View and controller | `lib/src/view.dart`, `lib/src/controller.dart` | `TomZetaOfficeView` and `TomZetaOfficeController`: the download prompt naming the size (52.5 MB from cdn.zetaoffice.net, nothing fetched before the user says yes; a damaged cache offered again), the download's progress, the start's progress for up to three minutes (`soffice.js`'s load event, then `Module.uno_main`), ZetaOffice's full interface in an `InAppWebView`. The document is handed in with `FS.writeFile`; *Save* runs `store()` in the file's own format and *Save as copy* `storeToURL`; the page POSTs the bytes back and `TomBinaryFiles` writes them (a changed file is a conflict; a failed or unanswered save is reported and leaves the document dirty). Undo, redo and dirty through the host (`historyChanged`). Read-only at the host's request (`setReadOnly`, see below). One ZetaOffice tab at a time; a killed web content process is reported with *Reopen*. |
| Cache | `lib/src/cache.dart`, `lib/src/files.dart` | `TomZetaOfficeCache`: the files under `~/Library/Caches/tom_office_editor/zetaoffice/`, the Brotli ones kept as `<name>.br`, `zetaoffice.version` with each file's size and SHA-256 (checked at every open). `TomZetaOfficeFiles` is the interface the controller takes. |
| Server | `lib/src/serving.dart` | `TomZetaOfficeServer`: the page from `assets/zetaoffice/` and the cache through `TomLocalContentServer`, cross-origin isolated (COOP/COEP), `.br` served with `Content-Encoding: br`, the document and the save routes. |
| Web route | `lib/src/web_route.dart`, `lib/web.dart` | `TomZetaOfficeWebFiles` (ZetaOffice from the CDN, the browser's cache; the prompt records the user's yes for the page's lifetime), `TomZetaOfficeWebServing` (the host page from the application's assets, the document and its saves as blob URLs), `zetaOfficeBrowserDownload` (the file as the browser's download). |
| Storage hook | `lib/src/controller.dart` | `storage` (`tom_file_session`'s `TomDocumentStorage`, as the native office editor and the PDF editors take it): the document read and saved through the application's file system over the revision read. |
| Fakes | `lib/src/testing/fake_zetaoffice.dart` | `FakeZetaOfficeFiles`, `FakeZetaOfficeServing`, `FakeZetaOfficeChannel`. |
| Debug | `lib/src/trail.dart` | `kZetaOfficeDebug` (switchable at run time), prefix `[ZO]`. Errors are reported through `FlutterError.reportError` whether it is on or off. |

## Entry points

| Import | Holds | Platforms |
| --- | --- | --- |
| `package:tom_office_zetaoffice/tom_office_zetaoffice.dart` | `TomZetaOfficeView`, `TomZetaOfficeController`, `TomZetaOfficeCache`, `TomZetaOfficeServer`, the files, channel and serving interfaces, `kZetaOfficeDebug` | desktop (macOS: WKWebView) |
| `package:tom_office_zetaoffice/web.dart` | `TomZetaOfficeView`, `TomZetaOfficeController`, the interfaces, `TomZetaOfficeWebFiles`, `TomZetaOfficeWebServing`, `zetaOfficeBrowserDownload`, `kZetaOfficeDebug` | browser |
| `package:tom_office_zetaoffice/testing.dart` | `FakeZetaOfficeFiles`, `FakeZetaOfficeServing`, `FakeZetaOfficeChannel` | all |

## Usage

```dart
import 'package:tom_office_zetaoffice/tom_office_zetaoffice.dart';

final zeta = TomZetaOfficeController(
  host: host, // a TomOfficeEditorHost (package:tom_office_editor)
  files: TomZetaOfficeCache(),
  serving: TomZetaOfficeServer(files: host.files),
);
await zeta.prepare(); // the cache's check; the view asks before downloading
// In the tree:
TomZetaOfficeView(controller: zeta);
await zeta.save();
```

`example/` is a macOS app that opens the sample DOCX, XLSX and PPTX of the
tom_forge prototype in `TomZetaOfficeView`.

## The web route

In a browser (Webwork's FQ-4 (b)) an office file opens in ZetaOffice in an
iframe of the application's page, with the file's download as the fallback:

```dart
import 'package:tom_office_zetaoffice/web.dart';

final zeta = TomZetaOfficeController(
  host: host,
  storage: storage, // TomDocumentStorage: the file of the app's file system
  files: TomZetaOfficeWebFiles(), // cdn.zetaoffice.net/zetaoffice_latest/
  serving: TomZetaOfficeWebServing(),
  fileDownload: zetaOfficeBrowserDownload,
);
await zeta.prepare(); // asks before ZetaOffice is loaded
```

- **Only when a file is opened, after a yes.** The tab names what the
  browser will load (about 52.5 MB from cdn.zetaoffice.net, kept in the
  browser's cache) and the memory ZetaOffice needs, with *Download the file
  instead* beside it. Nothing is fetched before the yes; it is asked once per
  page. The CDN serves the files with `Cache-Control: max-age=1200`: after
  twenty minutes the browser asks it again whether they changed.
- **Never hosted or mirrored by the application** (O-4): the page loads
  `soffice.js`, `soffice.wasm` and `soffice.data` from the CDN, which sends
  `Access-Control-Allow-Origin: *` and `Cross-Origin-Resource-Policy:
  cross-origin`. `TomZetaOfficeWebFiles(cdn:)` names another address — an
  application with an agreement of its own with allotropia uses the one it was
  given.
- **The page must be cross-origin isolated**: ZetaOffice runs threads on
  `SharedArrayBuffer`. The application's web server sends
  `Cross-Origin-Opener-Policy: same-origin` and
  `Cross-Origin-Embedder-Policy: require-corp` (or `credentialless`) with
  every response, the host page under `assets/` included; without them the
  tab says so and offers the download. `flutter run` adds them with
  `--cross-origin-isolation`, `flutter drive` with `--web-header`.
- **The document** is read through the storage hook (its bytes, as a blob URL
  the page loads); a save comes back as a blob URL in the page's `saved`
  message and is written through the file system over the revision read (a
  changed file is a conflict).
- **Memory.** ZetaOffice took 2.5–3.1 GB in the desktop evaluation, against
  370–730 MB for the LibreOfficeKit editor. When it fails in use the tab says
  so and offers the file's download: a WebAssembly trap (`crashed`, `aborted`)
  or a failed allocation (`outOfMemory`), a load failure (`scriptFailed`), a
  start that does not show the document in three minutes. The iframe is of
  the application's origin and shares the browser tab's process: when the
  browser itself ends the tab for memory, the application ends with it, and
  nothing is left to report it.
- **The web application's `index.html`** loads the webview's browser script:
  `<script type="application/javascript" src="assets/packages/flutter_inappwebview_web/assets/web/web_support.js" defer></script>`.
- **The page's messages** wait in a queue until the webview's bridge is
  there (a browser installs it only once the frame has loaded).
- **Licence and terms:** zetajs (`assets/zetaoffice/zeta.js`) is MIT;
  ZetaOffice itself is the user's browser's download from allotropia. Their
  CDN is documented for getting started (the zetajs examples load it), and
  allotropia offers its use in paid packages; no published terms allow or
  forbid a third-party application loading it (the webwork quest's legal
  question L-2).

## Read-only

`setReadOnly(true)` holds the document read-only at the host's request (an
application does it while the user's authorization grades the editor
`read`); `isReadOnly` says so, `isLoadedReadOnly` whether ZetaOffice shows
it read-only, `isSwitchingReadOnly` whether the page is switching it.

- A document asked read-only before the start opens read-only (the page
  address carries `readOnly=1`).
- An open document is loaded again in the asked mode from a copy in the
  page's memory (never the file): with unsaved changes it is stored there
  in its own format first, so they stay and are saved once it is editable
  again; its undo history does not survive the switch.
- ZetaOffice loads it with `ReadOnly` and `LockEditDoc`: LibreOffice refuses
  every edit and greys out its editing commands, and *Edit Document* is
  gone. A dispatch interceptor on the document's frame refuses what
  read-only mode lets through: Replace and Replace All (`.uno:ExecuteSearch`
  with a replace command), macros (`.uno:RunMacro` and the macro dialogs,
  `macro:` and `vnd.sun.star.script:` URLs) and LibreOffice's own save
  (`.uno:Save`, `.uno:SaveAs`, `.uno:SaveAll`); their entries are greyed
  out. Copying, finding, scrolling and zooming keep working.
- `save()`, `undo()` and `redo()` are refused while it is read-only or being
  switched. A switch ZetaOffice cannot make is reported once and not asked
  again; the request still holds.

## Tests

```sh
testkit :test
cd example && flutter test integration_test/zetaoffice_test.dart -d macos
```

The web route in Chrome (needs the network and chromedriver of the installed
Chrome's version on port 4444):

```sh
cd example && flutter drive --driver=test_driver/integration_test.dart \
  --target=integration_test/web_zetaoffice_test.dart -d web-server \
  --browser-name=chrome --headless \
  --web-header=Cross-Origin-Opener-Policy=same-origin \
  --web-header=Cross-Origin-Embedder-Policy=credentialless
```

`ZETA-WEB-1` opens a DOCX the example makes, in an in-memory file system,
after the yes, edits it through UNO, saves it and reads the saved DOCX back;
`ZETA-WEB-2` ends ZetaOffice with a WebAssembly trap and downloads the file
from the failed tab; `ZETA-WEB-3` points at a release that does not exist and
offers the download. `test/web_route_test.dart` covers the same against
fakes. `flutter run -d chrome -t lib/web_main.dart --cross-origin-isolation`
shows the example in a browser (`?trail`: the debug trail).

`zetaoffice_test.dart` (example) opens report.docx, sheet.xlsx and deck.pptx
in ZetaOffice (downloading it first when the cache is empty), edits each
through UNO, saves it, checks the saved file and reopens it from the cache
with the change; letter.docx, which ZetaOffice cannot store as DOCX, must
fail to save, stay dirty and leave the file as it was. `ZO-IT-3` switches
each sample read-only (report.docx and deck.pptx with unsaved changes,
sheet.xlsx without), tries *Edit Document*, typing, deleting and *Replace
All* through ZetaOffice's dispatcher, checks that macros and LibreOffice's
own save are refused and copying and finding offered, that save is refused,
then switches it back and saves the kept and a new change.
`--dart-define=ZETA_SAMPLES=deck.pptx` runs one sample;
`--dart-define=ZETA_SNAPSHOTS=<folder>` keeps a picture of each read-only
document.
