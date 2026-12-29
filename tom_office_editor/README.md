# tom_office_editor

A Flutter widget that shows and edits one office document (DOCX, XLSX, PPTX,
the OpenDocument formats, and the older `.doc`, `.xls`, `.ppt`, `.rtf`,
`.csv`) with the installed LibreOffice. LibreOffice runs in a helper process,
`tom_office_host` (`tom_ai/modules/tom_office_host`), one per document,
speaking protocol 1 (`tom_office_protocol`); everything LibreOffice renders
arrives as tiles, and everything it should do leaves as a protocol message. A
controller beside the widget is what a host drives: open, save, undo, redo,
the dirty state, external changes. The document is a file of the
application's own file system (the storage hook): a file without a path on
this machine is edited on a device-local working copy and saved back through
the file system.

License: BSD-3-Clause (see [LICENSE](LICENSE)). LibreOffice is not bundled; the
user installs it. Not published (`publish_to: none`). Runs on macOS arm64,
Linux x64 and Windows x64; on Windows LibreOffice shows its dialogs on the
desktop itself (the helper reports them `native`), the editor draws them on
macOS and Linux.

The other route, ZetaOffice — LibreOffice compiled to WebAssembly, in a
webview — is the package [`tom_office_zetaoffice`](../tom_office_zetaoffice/);
it runs on the same host interface (`TomOfficeEditorHost`). Third-party
notices: [THIRD_PARTY.md](THIRD_PARTY.md).

## Components

| Component | Where | What it does |
| --- | --- | --- |
| Editor | `lib/src/widgets/office_editor.dart` | `TomOfficeEditor`: the view for each state (loading with LibreOffice's progress, detection's state, the masked password question, *LibreOffice stopped* with *Reopen* (and *Restore unsaved changes* when a recovery copy was kept), *could not be opened*), the *untested version* bar (*OK* dismisses it), the password save bar of a keeper that offers after the open (*Save*, *Never for this file*, *Not now*), the recovery bar (*Restore*, *Discard*) when a recovery copy is found on open, the read-only bar with *Save as copy* (for a password-protected document after a warning: *Save with password*, the default, or *Save without password*), the conflict banner (*Keep mine* after a confirmation, *Take theirs*, *Save as copy*), the editor's own find bar (*Find*, next and previous match, *Not found*; Find & Replace opens it in a document held read-only with unsaved changes), the deleted-file bar, a spreadsheet's formula line, row and column headers and sheet tabs, a presentation's slide strip with thumbnails, the zoom (50–300 % and *fit width*) and save state. It hands the controller's notices to the host. |
| View | `lib/src/widgets/document_view.dart` | `TomOfficeDocumentView`: the document as 256 × 256 tiles (twice the pixels at device pixel ratio 2), visible ones first and one ring around them, other zooms' tiles shown scaled until the new ones arrive; LibreOffice's caret (blinking), text selection with drag handles, a shape's frame, the cell cursor and the mouse pointer; scrolling in Flutter (two scroll controllers), `view` sent after each scroll or zoom; Cmd + / − / 0, Ctrl + wheel and pinch zoom. Input while focused: keys without text as VCL key codes, text through the platform's input method (`DeltaTextInputClient`: composing text as `textInput input`, the commit as `textInput end`, the caret rectangle reported for the candidate window), mouse clicks with their count and buttons, hover moves at most every 50 ms, the right click and LibreOffice's context menu (every entry; in a read-only document those `allowsCommand` refuses are greyed out), copy, cut and paste (text). Cmd+S, Cmd+Z, Shift+Cmd+Z, Cmd+W and Cmd+F are left to the shell. |
| Ribbon | `lib/src/ribbon/` | `TomOfficeRibbon` above the document: the tabs Home, Insert, Layout, Data, Review and View with the controls of the document type (`officeRibbonTabs`), only commands that work in LibreOfficeKit (the first spike's item 9 and its retest: `.uno:InsertSymbol`, the footer with its page style, `.uno:Color` for the font colour, super- and subscript while a cell is edited, Impress's paragraph, list and colour commands in a text's edit mode). A command button shows `STATE_CHANGED` (`true` checked, `disabled` disabled); the font, size and paragraph-style dropdowns are filled from `getCommandValues`; font colour, highlighting and background colour are split buttons with the colour picker (LibreOffice's Standard palette, recent colours, *Automatic*, *Custom colour…* opening the properties dialog whose page holds *Pick…*). Tab and the arrow keys move between the controls; *Insert image* asks the host (`pickImage`); Cmd+F opens Find & Replace. A dialog a command opens is closed with a notice naming it until the dialog part shows them. |
| Dialogs | `lib/src/widgets/dialog_layer.dart` | `TomOfficeDialogLayer` over the document: LibreOffice's dialogs as windows (window mode, DPLH-4). A `windowOpened` becomes an overlay of the reported size, modal (a barrier under it), centred and draggable by its title bar (whose close button sends `windowClose`); a child window (a combo box's list) sits at its `position` in its parent. Its pixels come by `paintWindow` and are asked again on `invalidate` and `size_changed` (one paint at a time per window); LibreOffice's text cursor is drawn on them. Mouse, keys and typed characters go back as `windowMouse` and `windowKey`. *Dialogs: LibreOffice windows / Forge forms* in the status line sends `dialogMode` (a host's tab menu calls `setDialogMode`); a tab starts with windows. LibreOffice's desktop build has no JSON dialogs: the helper refuses `json`, the tab stays with windows and says so, and a `JSDIALOG` would only be counted. |
| Controller | `lib/src/controller.dart` | `TomOfficeEditorController`: opening (detection must be `found`; the revision taken before `open` and after `opened`, a file changed during the load reopened), passwords (three attempts, never stored or logged), read-only documents (the host's request — `setReadOnly` changes it while the document is open: one without unsaved changes is loaded again in the requested mode, keeping the part shown; one with unsaved changes stays loaded with its input dropped and saving refused; while LibreOffice holds such a document writable (`isGuardedReadOnly`, also a password-protected one) LibreOffice's windows are closed and take no input, the commands that open a dialog are refused and greyed out (`allowsCommand`), a drag from the selection, a selected shape, a cell's fill handle or where the pointer is no text pointer is dropped (released in place it clicks), find runs in the find bar (`findText`), and the helper is asked for LibreOffice's view read-only (`viewReadOnly`: LibreOffice 26.8.3.1 then refuses typed text, not a click on a form check box; a plain click goes through, so such a click can toggle it, an accepted gap) — a file that cannot be written, another LibreOffice's lock, a cancelled password to modify, a password-protected file: DPOE-3), tiles (requests coalesced per tile, decoded with `decodeImageFromPixels`), the repaint after the editor's own input (LibreOffice 26.8.3.1 sends no `INVALIDATE_TILES` for edits: the visible tiles are marked stale at the next cursor, state, cell or size callback, or 100 ms after the input), saving (a temporary target beside the file, `save` in the file's own format, `TomBinaryFiles.replace` over an unchanged original, else the conflict), CSV with explicit filter options both ways, the storage hook (`TomDocumentStorage`: the file read through the application's file system and its revision taken; without a local path a working copy in `TomOfficeDeviceFiles`, each save written by the helper to a save target there and its bytes written back through the file system with the revision read, a refused write a conflict with *Keep mine* and *Take theirs*, no merge), the recovery copy (`writeRecovery`: every `recoveryInterval`, one minute by default, while the document has unsaved changes, the helper writes a copy without taking ownership (`save` with `takeOwnership: false`) to a staged target that then replaces the last one; after a helper stop, and on the next open of the file, `recovery` offers it; `restoreRecovery` opens it in place of the file, unsaved until saved; it goes after a save, *Take theirs*, `discardRecovery` and `close` (`close(keepRecovery: true)` keeps it)), the host's password (`TomOfficePasswords`: asked once per kind before the user, told whether it fitted; the user's typed password that opened the document is `typedPasswords`, in memory only), the *untested version* notice (`untestedNotice`, the descriptor's sentence for a LibreOffice newer than the tested version, in the first editor of the process with that version), external changes (`checkExternal`), undo, redo and dirty from `STATE_CHANGED` (`.uno:Undo`, `.uno:Redo`, `.uno:ModifiedStatus`), the helper stopping (a crash, or a hang: no `pong` in 20 s), a dialog closed with a notice until the dialog part shows them. |
| Host | `lib/src/host.dart` | `TomOfficeEditorHost`: the file, its access (`TomBinaryFiles`), the helper launcher, notices, links (`HYPERLINK_CLICKED`), history changes, the image picker of *Insert image* (`pickImage`). |
| Storage | `lib/src/storage/office_storage.dart` | The storage hook is `tom_file_session`'s `TomDocumentStorage` (a file system, a URI, the local path when it has one; `tomDocumentStorageOf` in `io.dart` sets the local path for a local file system), shared with the PDF editors. Here: `TomOfficeDeviceFiles` (working copies, save targets, recovery copies, per document), `TomOfficeRecoveryCopy`, `TomOfficePasswords`, `TomOfficePasswordKeeper` and `TomOfficePasswordPlace` (from `tom_office_passwords`, exported here; a keeper keeps a password where the file belongs: the prompt names `TomOfficePasswordPlace` and offers *Remember in this document*; a remembered password that no longer fits asks again and offers to replace it; a keeper that `offersAfterOpen` gets no checkbox but the save bar after the open, with *Save*, *Never for this file* (`neverFor`) and *Not now*; `saved` is called once a save of the document has been written), `TomOfficeTypedPassword` (its `toString` hides the password). |
| Device folder | `lib/src/io/device_folder.dart` | `TomOfficeDeviceFolder`: the device files in a folder (`TomOfficeDeviceFolder.temporary()`: under the system's temporary folder), one sub-folder per document named by a hash of its id, which it records. |
| Tiles | `lib/src/tiles/tile_cache.dart` | `TileCache`: least recently used, bounded by memory (256 MiB), keyed by part, zoom, column and row; invalidation by twip rectangle. |
| Callbacks | `lib/src/callbacks.dart` | The callback payloads as LibreOffice 26.8.3.1 sends them, parsed: rectangles, selections, the cell cursor, `INVALIDATE_TILES`, `STATE_CHANGED`, the context menu, links, command results. |
| LibreOffice detection and install | `tom_tool_installer`, `tom_tool_installer_ui` | The editor takes LibreOffice's descriptor (`TomLibreOfficeTool.standard`: the tested version per platform, 26.8.3.1 on macOS and Windows, 26.8.0 on Linux, a newer one used with an *untested version* notice), detection's answer (`LibreOfficeInstallation`) and the detector (`TomLibreOfficeDetector`, through `io.dart`) from `tom_tool_installer`, and re-exports them. The install help (`TomLibreOfficeInstallHelp`) and the confirmation every install needs are `tom_tool_installer_ui`'s; the route runner (`TomRouteInstaller`) is `tom_tool_installer`'s `io.dart`. |
| Launcher | `lib/src/io/process_launcher.dart` | `TomOfficeProcessLauncher`: starts `tom_office_host` (found with `findHelper` in the application's bundle, then in `$TOM_BINARY_PATH/<os>-<arch>/`: see *Where the helper is looked for*) with the program folder and a private profile under `<temp>/office-host/<pid>-<n>/`; `close` sends `close`, then SIGTERM after 5 s, SIGKILL after 2 s more. `cleanUp` removes what dead helpers left: profiles, the `.~lock.<name>#` file naming a dead helper's profile, the temporary files of an interrupted save. |
| Fake helper | `lib/src/testing/fake_helper.dart`, `lib/src/testing/fake_device_files.dart` | `FakeOfficeHelperChannel` (fixed tiles, scripted callbacks, passwords, saves, a crash or a hang) and `FakeOfficeHelperLauncher` in the first, `FakeOfficeDeviceFiles` (the device files in memory) in the second. |
| Debug | `lib/src/office_editor_trail.dart` | `kOfficeEditorDebug` (switchable at run time), prefix `[OE]`: state changes, every message by type and id (tiles summarised once a second), callback types, input as kind and key code (text by its length), save steps and conflicts, the helper's exit and stderr, focus changes; the heartbeat and the `FlutterError` intercept while on. Errors are reported through `FlutterError.reportError` whether it is on or off. |

## Entry points

| Import | Holds | Platforms |
| --- | --- | --- |
| `package:tom_office_editor/tom_office_editor.dart` | the widget, controller, host, the storage hook, tile cache, the helper channel interface; LibreOffice's descriptor and detection's answer (re-exported from `tom_tool_installer`) | all (no `dart:io`) |
| `package:tom_office_editor/io.dart` | `TomOfficeProcessLauncher`, `TomBinaryFileAccess`, `TomOfficeDeviceFolder`, `tomDocumentStorageOf` (re-exported from `tom_file_session`); `TomLibreOfficeDetector` and `installRouteAvailability` (re-exported from `tom_tool_installer`) | desktop (`dart:io`) |
| `package:tom_office_editor/testing.dart` | `FakeOfficeHelperChannel`, `FakeOfficeHelperLauncher`, `FakeOfficeDeviceFiles` | all |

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

A file of the application's file system, with working and recovery copies
and the application's passwords:

```dart
final controller = TomOfficeEditorController(
  host: host,
  storage: tomDocumentStorageOf(fileSystem, uri), // local path when it has one
  deviceFiles: TomOfficeDeviceFolder(appDataFolder),
  passwords: myPasswords, // optional
);
await controller.open();
// After the open, offer to remember a typed password (a keeper that
// offersAfterOpen gets the editor's own save bar instead):
for (final typed in controller.typedPasswords) { /* ... */ }
// An orderly close ends the unsaved changes (saved or discarded):
await controller.close();
```

The install help, when detection does not answer `found`, is
`tom_tool_installer_ui`'s `TomLibreOfficeInstallHelp`, with
`tom_tool_installer`'s `TomRouteInstaller` running the route the user
confirmed (see those packages' READMEs).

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
testkit :test                       # widget, payload and tile tests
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
Installing LibreOffice is `tom_tool_installer`'s.
