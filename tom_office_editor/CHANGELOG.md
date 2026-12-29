# Changelog

## 0.11.1

- The password host interfaces (`TomOfficePasswords`, `TomOfficePasswordKeeper`, `TomOfficePasswordPlace`) are the package `tom_office_passwords` now, which the editor depends on and exports as before: a host implements them without the editor (`tom_office_secrets`).

## 0.11.0

- **A keeper that offers to save after the open** (`TomOfficePasswordKeeper.offersAfterOpen`, a password manager's way, such as the Tom Secrets Manager's): its prompt names the place without the checkbox (`TomOfficePasswordRequest.offersAfterOpen`), and once the document opened with a password the user typed, a bar asks "Save the password of … in …?" (`TomOfficeEditorController.passwordSaveOffer`): *Save* hands each typed password to `remember` (`savePasswords`), *Never for this file* calls the new `TomOfficePasswordKeeper.neverFor` (`neverSavePasswords`), *Not now* closes it (`dismissPasswordSaveOffer`). No bar for the host's own password, a keeper that offers in the prompt, or a file without a place. The bar's texts and grades are in the resource files (`passwordOffer`; *Save* tagged `secret`).
- **A hook after a save**: `TomOfficePasswordKeeper.saved(document)` is called once a save of the document has been written (`save`, *Keep mine*), so a keeper that names a file by its content can re-key; a failure is reported and the save stands. Every keeper implements `offersAfterOpen`, `neverFor` and `saved`.

## 0.10.0

- **A host that remembers a protected file's password** (`TomOfficePasswordKeeper`, beside `TomOfficePasswords`): when the controller's `passwords` is one, the password prompt names where the file is kept (`TomOfficePasswordPlace`: its headline and document, `TomOfficePasswordRequest.place`) and offers *Remember in this document*; the password the user typed is handed to `remember` once it opened the file. A remembered password that did not fit asks again with a note and *Replace the remembered password*, ticked (`TomOfficePasswordRequest.rememberedDidNotFit`). A host whose `placeOf` answers null for a file offers nothing for it. `answerPassword` takes `remember`; `TomOfficePasswordPanel` takes `onAnswerRemembered`.

## 0.9.0

- The detection view words a damaged copy's failing check from `LibreOfficeInstallation.reasonCode` with the install help's texts (`libreOfficeReasonText` of `tom_tool_installer_ui`, a new dependency); the detector's `reason` stays the developer message for logs.

- **Texts and grades through resource files** (the workspace guidelines
  `i18n.md` and `ui_authorization.md`): every user-visible text is an entry
  of `lib/resources/tom_office_editor_en.json`, every interactive element is
  declared in `lib/resources/tom_office_editor_auth.json`. The widgets are
  Tom widgets (`TomStatefulWidget`; their constructors are no longer
  `const`) that read their words and grades under the scope they are
  constructed in; one constructed outside a scope named `tom_office_editor`
  reads the package's own at the root (`tomOfficeEditorScope`,
  `tomOfficeEditorScopeFor`; `TomOfficeEditorTexts.inPackageScope` and
  `atRoot` construct in it). The controller captures its scope the same way
  (`TomOfficeEditorController.texts`): `error`, `untestedNotice` and
  `stopDescription` are resolved when read, notices when they are handed
  out, and LibreOffice's own messages stay as they are (`TomOfficeText`, the
  controller's text reference).
- **The editor's grade** (`editor.officeEditor`): `none` draws nothing;
  below `full` the document is held read-only
  (`TomOfficeEditorController.setAuthorizationReadOnly`,
  `authorizationReadOnly`, the reason `TomOfficeReadOnlyReason.notPermitted`
  saying "You may not change this"), and the ribbon's changing controls and
  the bars' changing buttons are inactive with that tooltip; viewing,
  selecting, copying, finding and saving a copy keep working.
- **Every control grades itself**: a ribbon tab, control or colour arrow,
  a bar's button, the find bar's buttons, the status line's selects, the
  password panel's field and buttons, and the detection view's buttons —
  `none` leaves it out, below `full` it is inactive under the not-permitted
  tooltip. *Choose LibreOffice…* is `detection.chooseLibreOfficeButton`: a
  host passes `onChooseLibreOffice` and need not withhold it.
- The detection view words detection's states itself (its own texts, not
  `libreOfficeStateMessage`); a damaged copy's reason is the failing check's
  output, shown as it is. The *untested version* notice is the package's own
  text (`untested.untestedVersionText`).
- The ribbon model names elements: `RibbonControl.tomId` replaces `label`,
  `RibbonColour.menuTomId` the arrow's tooltip, `RibbonGroup.tomId` and
  `RibbonTab.tomId` their captions, and `RibbonTab.id` is the tab's stable
  key (`ribbon-tab-home`, lower case); a choice's fixed entries are
  `RibbonEntry` (`kLineSpacings`, `kSlideLayouts`).
- `officeReadOnlyMessage` takes the `texts` to word it in.
- The storage hook is `tom_file_session`'s `TomDocumentStorage`, shared
  with the PDF editors: `TomOfficeStorage` and `tomOfficeStorageOf` are
  gone (`tomDocumentStorageOf`, re-exported from `io.dart`, gives a local
  file system's file its path).
- Runs on Linux x64 and Windows x64 with the helper built there. The file's
  writability is taken before the helper opens it (LibreOffice on Windows
  holds an open document with a sharing lock), and `TomOfficeProcessLauncher`
  removes a helper's profile after its exit (its whole folder after a clean
  one). A window the helper reports `native` (LibreOffice's dialogs on
  Windows) is tracked but neither painted nor shown over the document:
  LibreOffice shows it on the desktop.
- **Storage hook, working copy, recovery copy, password from the host.**
  `TomOfficeEditorController` takes `storage` (`TomOfficeStorage`: a file of
  the application's file system, with its local path when it has one),
  `deviceFiles` (`TomOfficeDeviceFiles`; `TomOfficeDeviceFolder` in
  `io.dart`), `passwords` (`TomOfficePasswords`) and `recoveryInterval`. A
  file without a local path is edited on a working copy and saved back
  through the file system with the revision read; a refused write is a
  conflict. While the document has unsaved changes a recovery copy is written
  without taking ownership (`writeRecovery`); after a helper stop or on the
  next open it is offered (`recovery`, `restoreRecovery`, `discardRecovery`),
  and it goes after a save or a close (`close(keepRecovery: true)` keeps it).
  The host's password is tried before the user is asked and the host is told
  whether it fitted; `typedPasswords` returns what the user typed. The
  *untested version* notice shows in the first editor of a LibreOffice
  version newer than the tested one. Needs `tom_office_host` 0.6.0 (protocol
  0.7.0, `save` with `takeOwnership`).
- **LibreOffice detection and install moved to `tom_tool_installer`** (pure
  Dart, `tom_ai/basics`) and its install help to `tom_tool_installer_ui`:
  `TomLibreOfficeTool`, `LibreOfficeInstallation`, `TomLibreOfficeDetector`,
  `installRouteAvailability` and `libreOfficeStateMessage` come from there
  (re-exported here, `io.dart` the detector and the route availability);
  `TomLibreOfficeInstallHelp` is `tom_tool_installer_ui`'s.
  `compareLibreOfficeVersions` is `compareToolVersions`, the install run
  types are `TomInstallResult`, `TomInstallRun`, `TomInstallRunController`
  and `TomInstallRouteRunner`. The editor no longer depends on `crypto`.
- `TomOfficeEditorController.setReadOnly` changes the host's read-only
  request while the document is open (`readOnlyRequested` reads it; the
  constructor's `readOnly` is its first value). The edit guards follow at
  once and `readOnlyReason` answers `host` first. A document without unsaved
  changes is loaded again in the requested mode, so LibreOffice itself
  refuses edits (its dialogs, dragging text) or takes them again, and the
  part shown stays; one with unsaved changes stays loaded, its input dropped
  and saving refused, its changes there again when the request ends. A
  request that changes while the document loads or saves is applied when it
  is open.
- A document loaded read-only at the host's request is no longer reported
  `locked` once the request ends.
- A read-only document LibreOffice holds writable (`isGuardedReadOnly`: one
  with unsaved changes when `setReadOnly` came, one opened with a password
  or from a file that cannot be written) is held by the editor's guards
  beyond its input: LibreOffice's windows other than tooltips are closed
  when they open and take no input, the commands that open a dialog are
  refused (`allowsCommand`), a press on the text selection, a selected
  shape or where LibreOffice's pointer is no text pointer only clicks (a
  drag from it is dropped), a press on a cell's fill handle is dropped, and
  Find & Replace opens the editor's own find bar (`findText`:
  `.uno:ExecuteSearch` with the find command only, `SEARCH_NOT_FOUND`
  shown). Selecting text or cells by dragging works as before.
- While a document is `isGuardedReadOnly` the controller asks the helper
  for LibreOffice's view read-only too (`viewReadOnly`, LibreOfficeKit's
  `setViewReadOnly`), and editable again when it no longer is: when the
  request starts or ends, when such a document opens (a password, a file
  that cannot be written) and after a save. A second layer under the
  guards: LibreOffice 26.8.3.1 then refuses typed text, but a click on a
  form field or a content control's check box still toggles it (accepted:
  a plain click goes through, so placing the cursor, following a link and
  selecting a shape keep working; `OE-RO-12` keeps it so). A
  LibreOffice without the call answers `viewReadOnlyUnavailable` and is not
  asked again; the guards hold the document alone. `FakeOfficeHelperChannel`
  takes `viewReadOnlyAvailable`.
- In a read-only document the context menu and the ribbon grey out what
  `allowsCommand` refuses.
- The mouse pointer follows `MOUSE_POINTER`'s CSS names (`pointer`,
  `col-resize`, `n-resize`, `crosshair`, …) besides VCL's.

## 0.8.0

- `TomOfficeProcessLauncher.findHelper` looks in the running application's
  bundle first, then in the binaries layer (`binaryPath` or
  `TOM_BINARY_PATH`) as before: macOS `<App>.app/Contents/MacOS/`, then
  `Contents/Frameworks/`; Linux and Windows beside the application's
  executable. An application started from the Finder or the Start menu sees
  no `TOM_BINARY_PATH`, so a release carries the helper (and its trampoline,
  beside it) in its bundle. `bundleFolders` and `environment` replace the
  process's for tests; `helperFileName` names the helper per platform.
- The lookup and the platform folder names (`binariesPlatformFolder`) are
  `tom_basics`' `TomNativeBinaries` (`tom_basics: ^3.4.0`).

## 0.7.0

- `TomOfficeProcessLauncher.findHelper` looks in the binaries layer's own
  Windows folder `win32-x64` (it looked in `windows-x64`, so the helper was
  never found on Windows); the folder names come from
  `binariesPlatformFolder` (`darwin-arm64`, `linux-x64`, `win32-x64`).
- Checked on real hosts (bigbeast Ubuntu 24.04, a Fedora 43 container,
  legiondary01 Windows 11): on Windows the detector reads the installer's
  `UNO\InstallPath` registry keys (`programFoldersInRegQuery`, source
  `registry`) and survives non-UTF-8 tool output (a German `reg.exe`);
  winget's app execution alias counts as present (`installExecutableExists`);
  the winget route accepts the package and source agreements; the PPA route
  offers 26.8.3.1. On Linux `soffice --version` stays the version source.
- The LibreOffice tool descriptor, `TomLibreOfficeTool.standard`
  (`lib/src/detection/libreoffice_tool.dart`, no `dart:io`): per platform
  (`TomToolPlatform`) the minimum version (macOS and Windows 26.8.3.1,
  Linux 26.8.0: DPLD-4), the search locations, the files a program folder
  must hold, the warnings (Linux: no Snap or Flatpak; the program folder at
  `/opt/libreoffice<x.y>/program`) and the install routes
  (`TomInstallRoute`: argv commands, elevation, steps, the package manager
  it needs, the version it delivers): Homebrew's cask; winget and
  Chocolatey; TDF's `.deb` and `.rpm` archives as managed downloads
  (`TomManagedDownload`, checked against the published `.sha256`) and apt
  with `ppa:libreoffice/ppa` through `pkexec`; the download page
  `kLibreOfficeDownloadPage` as the by-hand route on each.
- `TomLibreOfficeInstallHelp`: what is missing (not found, too old, the
  path set unusable, damaged) and why, the platform's routes, a
  confirmation naming the commands and the elevation, the run's streamed
  output and end (`TomLibreOfficeInstallRun`,
  `TomLibreOfficeInstallRunController`; the host runs the commands through
  `onInstall`), the download page (`onOpenDownloadPage`) and *Check again*.
- `TomLibreOfficeDetector` detects on Linux and Windows too: program
  folders from the descriptor (`/opt/libreoffice*/program`,
  `/usr/lib/libreoffice/program`, `/usr/lib64/libreoffice/program`;
  `C:\Program Files\LibreOffice\program`) and `soffice` on `PATH`; a
  folder counts only with `soffice` and `libmergedlo.so` (`soffice.exe`,
  `mergedlo.dll`); the version from `soffice --version` under a private
  profile (on Windows checked against `version.ini`). It uses the
  platform's minimum (`platform`, `tool`, `programFolderPatterns`); the
  macOS defaults now come from the descriptor.
- `LibreOfficeInstallation`: `programFolder`, `sofficeExecutable`,
  `minimumVersion` (set on `tooOld`, shown in the message),
  `isUnusableSetting`.
- `io.dart`: `installRouteAvailability`, which routes' package managers are
  on `PATH`.

## 0.6.0

- The ZetaOffice route moved to its own package, `tom_office_zetaoffice`
  (one route per package): `package:tom_office_editor/zetaoffice.dart` is
  now `package:tom_office_zetaoffice/tom_office_zetaoffice.dart`, the
  ZetaOffice fakes left `testing.dart` for
  `package:tom_office_zetaoffice/testing.dart`, `assets/zetaoffice/` went
  with it. This package no longer depends on `flutter_inappwebview`.
- `example/`: the *ZetaOffice* switch and `zetaoffice_test.dart` moved to
  `tom_office_zetaoffice/example`.

## 0.5.0

- *Save as copy* of a password-protected document: the warning offers
  *Save with password* (the default) and *Save without password*;
  `TomOfficeEditorController.saveAsCopy` takes `keepPassword` (DPOE-3).

## 0.4.1

- ZetaOffice: a bridge call the page does not answer (its event loop
  stalled, e.g. while the window cannot be seen) no longer hangs the caller:
  `TomZetaOfficeChannel.call` gives up after ten seconds, so `save()` and the
  others reach their own timeouts.
- `TomZetaOfficeChannel.snapshot` and the controller's test hooks for the
  office evaluation: `exportPdfForTest` (the document as ZetaOffice's PDF
  export), `runInPageForTest` and `pageMessagesForTest` (measuring scripts in
  the page), `snapshotForTest` (the webview's image).

## 0.4.0

- ZetaOffice in the webview (`package:tom_office_editor/zetaoffice.dart`):
  `TomZetaOfficeView` and `TomZetaOfficeController` — the download prompt
  with the size, the cache with checksums and `zetaoffice.version`
  (`TomZetaOfficeCache`), the page and the cached files served cross-origin
  isolated with Brotli (`TomZetaOfficeServer`), the start's progress for up to
  three minutes, ZetaOffice's full interface, save with `store()` and *Save
  as copy* with `storeToURL` through the POST route and `TomBinaryFiles`, a
  failed or unanswered save reported and the document left dirty, undo, redo
  and dirty through the host, one tab at a time, a killed content process
  reported; trail `[ZO]`.
- `testing.dart`: `FakeZetaOfficeFiles`, `FakeZetaOfficeServing`,
  `FakeZetaOfficeChannel`.
- Vendors zetajs's `zeta.js` (MIT) in `assets/zetaoffice/`.

## 0.3.0

- LibreOffice's dialogs as windows (`TomOfficeDialogLayer`): overlays of the
  reported size, painted by `paintWindow`, modal, draggable, a combo box's
  list at its position; mouse, keys and typed characters back to the
  window; the controller's `windows`, `windowMouse`, `windowKey`,
  `windowText`, `closeWindow`. The core's closing of every dialog is gone.
- The dialog switch: `dialogMode`, `setDialogMode`, `jsonDialogsAvailable`
  (the helper's refusal keeps the tab with windows); *Dialogs: LibreOffice
  windows / Forge forms* in the status line.
- Fix: text committed by the input method is sent as the composition and its
  end; `end` alone inserted nothing in LibreOffice 26.8.3.1, so typing in the
  document was lost (a new `libreoffice`-tagged test guards it).
- Takes protocol 0.4.0 (window position, size, title, cursor visibility).

## 0.2.0

- The ribbon (`TomOfficeRibbon`, shown by `TomOfficeEditor` unless
  `showRibbon: false`): tabs and controls per document type, commands with
  their `STATE_CHANGED` state, dropdowns from `getCommandValues`, colour split
  buttons with the colour picker, keyboard traversal, *Insert image*, Cmd+F
  for Find & Replace.
- `TomOfficeEditorHost.pickImage` (breaking for hosts: implement it).
- The controller: `stateOf`, `isEnabled`, `isChecked`, `applyColour`,
  `recentColours`, `fonts`, `styles`, `find`, `insertImage`, `lastWindow`; a
  dialog's notice names what the helper sent; the trail names each `uno`
  command (never its arguments).
- The fake helper answers `getCommandValues` with scripted `values`.

## 0.1.0

- `TomOfficeEditor` and `TomOfficeEditorController`: one office document
  served by the LibreOfficeKit helper over protocol 1 — tiles with the tile
  cache, LibreOffice's caret, selection, cell cursor and pointer, scrolling
  and zoom, keys, input-method text, the mouse, the context menu, copy and
  paste; opening with passwords, read-only documents, saving through
  `TomBinaryFiles` with the conflict choices, CSV with explicit filter
  options, external changes, undo, redo and dirty from LibreOffice's state,
  the helper stopping (crash or hang), the spreadsheet's formula line,
  headers and sheet tabs, the slide strip, debug mode (`[OE]`).
- `io.dart`: `TomLibreOfficeDetector` (macOS search, *Auto-detect*, the
  states and the cross-check) and `TomOfficeProcessLauncher` (helper start,
  staged shutdown, clean-up of dead helpers).
- `testing.dart`: a fake helper channel and launcher.
