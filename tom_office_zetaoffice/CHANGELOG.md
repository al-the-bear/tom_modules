# Changelog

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
