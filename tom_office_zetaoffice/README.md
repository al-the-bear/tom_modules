# tom_office_zetaoffice

The office editor's ZetaOffice route: `TomZetaOfficeView` shows one office
document in ZetaOffice — LibreOffice compiled to WebAssembly, with its full
interface — in a webview. It runs on the same host as the native office
editor (`TomOfficeEditorHost` from
[`tom_office_editor`](../tom_office_editor/)), so a shell opens a document in
either route the same way. ZetaOffice's files are downloaded once at run time
after the user confirms and kept on the machine; nothing of ZetaOffice is
bundled.

License: BSD-3-Clause (see [LICENSE](LICENSE)). Third-party notices:
[THIRD_PARTY.md](THIRD_PARTY.md). Not published (`publish_to: none`).

## Components

| Component | Where | What it does |
| --- | --- | --- |
| View and controller | `lib/src/view.dart`, `lib/src/controller.dart` | `TomZetaOfficeView` and `TomZetaOfficeController`: the download prompt naming the size (52.5 MB from cdn.zetaoffice.net, nothing fetched before the user says yes; a damaged cache offered again), the download's progress, the start's progress for up to three minutes (`soffice.js`'s load event, then `Module.uno_main`), ZetaOffice's full interface in an `InAppWebView`. The document is handed in with `FS.writeFile`; *Save* runs `store()` in the file's own format and *Save as copy* `storeToURL`; the page POSTs the bytes back and `TomBinaryFiles` writes them (a changed file is a conflict; a failed or unanswered save is reported and leaves the document dirty). Undo, redo and dirty through the host (`historyChanged`). Read-only at the host's request (`setReadOnly`, see below). One ZetaOffice tab at a time; a killed web content process is reported with *Reopen*. |
| Cache | `lib/src/cache.dart`, `lib/src/files.dart` | `TomZetaOfficeCache`: the files under `~/Library/Caches/tom_office_editor/zetaoffice/`, the Brotli ones kept as `<name>.br`, `zetaoffice.version` with each file's size and SHA-256 (checked at every open). `TomZetaOfficeFiles` is the interface the controller takes. |
| Server | `lib/src/serving.dart` | `TomZetaOfficeServer`: the page from `assets/zetaoffice/` and the cache through `TomLocalContentServer`, cross-origin isolated (COOP/COEP), `.br` served with `Content-Encoding: br`, the document and the save routes. |
| Fakes | `lib/src/testing/fake_zetaoffice.dart` | `FakeZetaOfficeFiles`, `FakeZetaOfficeServing`, `FakeZetaOfficeChannel`. |
| Debug | `lib/src/trail.dart` | `kZetaOfficeDebug` (switchable at run time), prefix `[ZO]`. Errors are reported through `FlutterError.reportError` whether it is on or off. |

## Entry points

| Import | Holds | Platforms |
| --- | --- | --- |
| `package:tom_office_zetaoffice/tom_office_zetaoffice.dart` | `TomZetaOfficeView`, `TomZetaOfficeController`, `TomZetaOfficeCache`, `TomZetaOfficeServer`, the files, channel and serving interfaces, `kZetaOfficeDebug` | desktop (macOS: WKWebView) |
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
