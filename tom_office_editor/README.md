# tom_office_editor

A Flutter widget that shows and edits one office document (DOCX, XLSX, PPTX,
the OpenDocument formats, and the older `.doc`, `.xls`, `.ppt`, `.rtf`,
`.csv`) with the installed LibreOffice. LibreOffice runs in a helper process,
`tom_office_host` (`tom_ai/modules/tom_office_host`), one per document,
speaking protocol 1 (`tom_office_protocol`); everything LibreOffice renders
arrives as tiles, and everything it should do leaves as a protocol message. A
controller beside the widget is what a host drives: open, save, undo, redo,
the dirty state, external changes.

License: BSD-3-Clause (see [LICENSE](LICENSE)). LibreOffice is not bundled; the
user installs it. Not published (`publish_to: none`).

The other route, ZetaOffice — LibreOffice compiled to WebAssembly, in a
webview — is the package [`tom_office_zetaoffice`](../tom_office_zetaoffice/);
it runs on the same host interface (`TomOfficeEditorHost`). Third-party
notices: [THIRD_PARTY.md](THIRD_PARTY.md).

## Components

| Component | Where | What it does |
| --- | --- | --- |
| Editor | `lib/src/widgets/office_editor.dart` | `TomOfficeEditor`: the view for each state (loading with LibreOffice's progress, detection's state, the masked password question, *LibreOffice stopped* with *Reopen*, *could not be opened*), the read-only bar with *Save as copy* (for a password-protected document after a warning: *Save with password*, the default, or *Save without password*), the conflict banner (*Keep mine* after a confirmation, *Take theirs*, *Save as copy*), the editor's own find bar (*Find*, next and previous match, *Not found*; Find & Replace opens it in a document held read-only with unsaved changes), the deleted-file bar, a spreadsheet's formula line, row and column headers and sheet tabs, a presentation's slide strip with thumbnails, the zoom (50–300 % and *fit width*) and save state. It hands the controller's notices to the host. |
| View | `lib/src/widgets/document_view.dart` | `TomOfficeDocumentView`: the document as 256 × 256 tiles (twice the pixels at device pixel ratio 2), visible ones first and one ring around them, other zooms' tiles shown scaled until the new ones arrive; LibreOffice's caret (blinking), text selection with drag handles, a shape's frame, the cell cursor and the mouse pointer; scrolling in Flutter (two scroll controllers), `view` sent after each scroll or zoom; Cmd + / − / 0, Ctrl + wheel and pinch zoom. Input while focused: keys without text as VCL key codes, text through the platform's input method (`DeltaTextInputClient`: composing text as `textInput input`, the commit as `textInput end`, the caret rectangle reported for the candidate window), mouse clicks with their count and buttons, hover moves at most every 50 ms, the right click and LibreOffice's context menu (every entry; in a read-only document those `allowsCommand` refuses are greyed out), copy, cut and paste (text). Cmd+S, Cmd+Z, Shift+Cmd+Z, Cmd+W and Cmd+F are left to the shell. |
| Ribbon | `lib/src/ribbon/` | `TomOfficeRibbon` above the document: the tabs Home, Insert, Layout, Data, Review and View with the controls of the document type (`officeRibbonTabs`), only commands that work in LibreOfficeKit (the first spike's item 9 and its retest: `.uno:InsertSymbol`, the footer with its page style, `.uno:Color` for the font colour, super- and subscript while a cell is edited, Impress's paragraph, list and colour commands in a text's edit mode). A command button shows `STATE_CHANGED` (`true` checked, `disabled` disabled); the font, size and paragraph-style dropdowns are filled from `getCommandValues`; font colour, highlighting and background colour are split buttons with the colour picker (LibreOffice's Standard palette, recent colours, *Automatic*, *Custom colour…* opening the properties dialog whose page holds *Pick…*). Tab and the arrow keys move between the controls; *Insert image* asks the host (`pickImage`); Cmd+F opens Find & Replace. A dialog a command opens is closed with a notice naming it until the dialog part shows them. |
| Dialogs | `lib/src/widgets/dialog_layer.dart` | `TomOfficeDialogLayer` over the document: LibreOffice's dialogs as windows (window mode, DPLH-4). A `windowOpened` becomes an overlay of the reported size, modal (a barrier under it), centred and draggable by its title bar (whose close button sends `windowClose`); a child window (a combo box's list) sits at its `position` in its parent. Its pixels come by `paintWindow` and are asked again on `invalidate` and `size_changed` (one paint at a time per window); LibreOffice's text cursor is drawn on them. Mouse, keys and typed characters go back as `windowMouse` and `windowKey`. *Dialogs: LibreOffice windows / Forge forms* in the status line sends `dialogMode` (a host's tab menu calls `setDialogMode`); a tab starts with windows. LibreOffice's desktop build has no JSON dialogs: the helper refuses `json`, the tab stays with windows and says so, and a `JSDIALOG` would only be counted. |
| Controller | `lib/src/controller.dart` | `TomOfficeEditorController`: opening (detection must be `found`; the revision taken before `open` and after `opened`, a file changed during the load reopened), passwords (three attempts, never stored or logged), read-only documents (the host's request — `setReadOnly` changes it while the document is open: one without unsaved changes is loaded again in the requested mode, keeping the part shown; one with unsaved changes stays loaded with its input dropped and saving refused; while LibreOffice holds such a document writable (`isGuardedReadOnly`, also a password-protected one) LibreOffice's windows are closed and take no input, the commands that open a dialog are refused and greyed out (`allowsCommand`), a drag from the selection, a selected shape, a cell's fill handle or where the pointer is no text pointer is dropped (released in place it clicks), find runs in the find bar (`findText`), and the helper is asked for LibreOffice's view read-only (`viewReadOnly`: LibreOffice 26.8.3.1 then refuses typed text, not a click on a form check box; a plain click goes through, so such a click can toggle it, an accepted gap) — a file that cannot be written, another LibreOffice's lock, a cancelled password to modify, a password-protected file: DPOE-3), tiles (requests coalesced per tile, decoded with `decodeImageFromPixels`), the repaint after the editor's own input (LibreOffice 26.8.3.1 sends no `INVALIDATE_TILES` for edits: the visible tiles are marked stale at the next cursor, state, cell or size callback, or 100 ms after the input), saving (a temporary target beside the file, `save` in the file's own format, `TomBinaryFiles.replace` over an unchanged original, else the conflict), CSV with explicit filter options both ways, external changes (`checkExternal`), undo, redo and dirty from `STATE_CHANGED` (`.uno:Undo`, `.uno:Redo`, `.uno:ModifiedStatus`), the helper stopping (a crash, or a hang: no `pong` in 20 s), a dialog closed with a notice until the dialog part shows them. |
| Host | `lib/src/host.dart` | `TomOfficeEditorHost`: the file, its access (`TomBinaryFiles`), the helper launcher, notices, links (`HYPERLINK_CLICKED`), history changes, the image picker of *Insert image* (`pickImage`). |
| Tiles | `lib/src/tiles/tile_cache.dart` | `TileCache`: least recently used, bounded by memory (256 MiB), keyed by part, zoom, column and row; invalidation by twip rectangle. |
| Callbacks | `lib/src/callbacks.dart` | The callback payloads as LibreOffice 26.8.3.1 sends them, parsed: rectangles, selections, the cell cursor, `INVALIDATE_TILES`, `STATE_CHANGED`, the context menu, links, command results. |
| Detection | `lib/src/io/detector.dart`, `lib/src/detection/installation.dart` | `TomLibreOfficeDetector`. macOS: the user's path (its state, no fallback), `/Applications`, `~/Applications`, Spotlight (the newest usable copy); *Auto-detect* (`autoDetect`) adds `PATH`, the installation folders one level down (`LibreOffice*.app`, `LibreOfficeDev*.app`, `Collabora Office*.app`), Homebrew casks and MacPorts. A copy is read from `Info.plist` without starting anything, checked for its parts, the minimum version, the architecture (`lipo`), the signature (`codesign --verify`), quarantine (`xattr`, `spctl`), and cross-checked with `soffice --headless --version` under a private profile (15 s). Linux and Windows: the program folders of the descriptor (`/opt/libreoffice*/program`, `/usr/lib/libreoffice/program`, `/usr/lib64/libreoffice/program`; `C:\Program Files\LibreOffice\program`) and `soffice` on `PATH`; a folder counts only when it holds `soffice` and `libmergedlo.so` (`soffice.exe` and `mergedlo.dll`), its version is what `soffice --version` reports (on Windows checked against `version.ini`). The minimum is the platform's: 26.8.3.1 on macOS and Windows (DPLD-1), 26.8.0 on Linux (DPLD-4). States: `found`, `missing`, `tooOld`, `damaged`, `quarantined`. |
| Tool descriptor | `lib/src/detection/libreoffice_tool.dart` | `TomLibreOfficeTool.standard`: per platform the minimum version, the search locations, the program files, the warnings (Linux: no Snap or Flatpak; the program folder at `/opt/libreoffice<x.y>/program`) and the install routes with their commands, elevation, steps, package manager and the version each delivers — macOS `brew install --cask libreoffice`; Windows `winget install --id TheDocumentFoundation.LibreOffice -e` (the installer raises UAC) and `choco install libreoffice-fresh -y` (an elevated shell); Linux TDF's `.deb` / `.rpm` archive as a managed download (`download.documentfoundation.org/libreoffice/stable/<version>/…`, checked against the published `<file>.sha256`, installed with `pkexec dpkg -i` / `pkexec rpm -Uvh`) and apt with `ppa:libreoffice/ppa` through `pkexec`; the download page as the by-hand route. `installRouteAvailability` (`io.dart`) says which routes' package managers are on `PATH`. |
| Install help | `lib/src/widgets/install_help.dart`, `lib/src/detection/install_run.dart` | `TomLibreOfficeInstallHelp`: what is missing (not found, too old with the found version and the minimum, the path set unusable, damaged) and why, the platform's warnings and routes, a confirmation naming the commands and the elevation before a route runs, the run's output as it streams and its end (`TomLibreOfficeInstallRun`, built by the host with `TomLibreOfficeInstallRunController`), the download page and *Check again*. The host runs the commands (`onInstall`) and opens the link (`onOpenDownloadPage`). |
| Launcher | `lib/src/io/process_launcher.dart` | `TomOfficeProcessLauncher`: starts `tom_office_host` (found with `findHelper` in the application's bundle, then in `$TOM_BINARY_PATH/<os>-<arch>/`: see *Where the helper is looked for*) with the program folder and a private profile under `<temp>/office-host/<pid>-<n>/`; `close` sends `close`, then SIGTERM after 5 s, SIGKILL after 2 s more. `cleanUp` removes what dead helpers left: profiles, the `.~lock.<name>#` file naming a dead helper's profile, the temporary files of an interrupted save. |
| Fake helper | `lib/src/testing/fake_helper.dart` | `FakeOfficeHelperChannel` (fixed tiles, scripted callbacks, passwords, saves, a crash or a hang) and `FakeOfficeHelperLauncher`. |
| Debug | `lib/src/office_editor_trail.dart` | `kOfficeEditorDebug` (switchable at run time), prefix `[OE]`: state changes, every message by type and id (tiles summarised once a second), callback types, input as kind and key code (text by its length), save steps and conflicts, the helper's exit and stderr, focus changes; the heartbeat and the `FlutterError` intercept while on. Errors are reported through `FlutterError.reportError` whether it is on or off. |

## Entry points

| Import | Holds | Platforms |
| --- | --- | --- |
| `package:tom_office_editor/tom_office_editor.dart` | the widget, controller, host, tile cache, detection's answer, the tool descriptor, the install help, the helper channel interface | all (no `dart:io`) |
| `package:tom_office_editor/io.dart` | `TomLibreOfficeDetector`, `installRouteAvailability`, `TomOfficeProcessLauncher`, `TomBinaryFileAccess` | desktop (`dart:io`) |
| `package:tom_office_editor/testing.dart` | `FakeOfficeHelperChannel`, `FakeOfficeHelperLauncher` | all |

## Usage

```dart
import 'package:tom_office_editor/io.dart';
import 'package:tom_office_editor/tom_office_editor.dart';

final installation = await TomLibreOfficeDetector().detect();
final controller = TomOfficeEditorController(
  host: MyOfficeHost(
    filePath: path,
    files: TomBinaryFileAccess(),
    helper: TomOfficeProcessLauncher(
      installation: installation,
      helperExecutable: TomOfficeProcessLauncher.findHelper()!,
    ),
  ),
);
await controller.open();
// In the tree:
TomOfficeEditor(controller: controller);
// The shell's commands:
await controller.save();
controller.undo();
await controller.checkExternal(); // when the window regains focus
```

The install help, when detection does not answer `found`:

```dart
TomLibreOfficeInstallHelp(
  installation: installation,
  routeAvailability: installRouteAvailability(
    TomLibreOfficeTool.standard.routes(TomToolPlatform.current!),
  ),
  onInstall: (route) {
    final run = TomLibreOfficeInstallRunController();
    // Run route.commands (a managed download: fetch route.download, check
    // its SHA-256, unpack, then route.commandsWith(packages)), feeding
    // run.add(output) and ending with run.finish(exitCode).
    return run.run;
  },
  onOpenDownloadPage: openInBrowser,
  onCheckAgain: detectAgain,
);
```

`example/` is a macOS app that opens the sample DOCX, XLSX and PPTX of the
tom_forge prototype; its integration test opens, edits, saves and reopens each.

### Where the helper is looked for

`TomOfficeProcessLauncher.findHelper()` answers the first of these that
exists, or `null` (the lookup is `tom_basics`' `TomNativeBinaries`):

1. **The running application's bundle**, found from
   `Platform.resolvedExecutable`. macOS: `<App>.app/Contents/MacOS/tom_office_host`,
   then `Contents/Frameworks/`. Linux and Windows: beside the application's
   executable (`tom_office_host`, `tom_office_host.exe`). An application
   started from the Finder or the Start menu sees no shell variable, so a
   release carries the helper here.
2. **The binaries layer**: `<binaries>/<platform>/tom_office_host`, the
   binaries being `binaryPath` or `$TOM_BINARY_PATH` and the platform folder
   `darwin-arm64`, `linux-x64` or `win32-x64` (`binariesPlatformFolder`).
   `flutter run`, `flutter test` and `dart test` reach this step.

The helper loads its trampoline `libtom_office_host_lok.dylib` from beside
itself, so a macOS bundle carries both in `Contents/MacOS/` (the trampoline
`.so` / `.dll` beside the helper on Linux and Windows), both signed.
`bundleFolders` replaces the bundle's folders and `environment` the process
environment, for tests on fake folders.

## Tests

```sh
testkit :test                       # widget, detection, payload and tile tests
testkit :test --test-args="-x libreoffice"   # without the real helper
cd example && flutter test integration_test/samples_test.dart -d macos
cd example && flutter test integration_test/ribbon_test.dart -d macos
cd example && flutter test integration_test/dialogs_test.dart -d macos
```

`ribbon_test.dart` formats each sample through the ribbon (text: font, size,
bold, colour, alignment, list, paragraph style; sheet: sort, bold, background,
currency; slides: new slide, layout, colour, alignment), saves it and checks
the saved file. `dialogs_test.dart` opens Character, Paragraph, Page Style,
Find & Replace, Format Cells, the colour dialog, the Chart Wizard and Insert
Table from the ribbon, checks each is painted and takes input, and closes it.

The `libreoffice`-tagged tests start the real helper from the binaries layer
against the installed LibreOffice and skip themselves where either is missing.

## Not yet in this package

JSON dialogs as Flutter forms: LibreOffice's desktop build sends none.
Detection on Linux and Windows is tested with fake folders only; the
Windows registry keys (`HKLM\SOFTWARE\LibreOffice`) are not read yet.
Running a route (downloading, checking the hash, starting the package
manager) is the host's.
