# Changelog

## 0.8.0

- `windowOpened` gains `native` (default `false`): the window is the
  system's own, shown by LibreOffice on the desktop and not to be painted by
  the editor (LibreOfficeKit on Windows paints no window into the caller's
  buffer). A header without it is not native.

## 0.7.0

- `save` gains `takeOwnership` (default `true`): `false` writes a copy and
  leaves the document where it is and still modified (the editor's recovery
  copy). A header without it takes ownership as before.

## 0.6.0

- New message `viewReadOnly` (`OfficeViewReadOnly`, code 39, Forge →
  helper): makes the document's view read-only inside LibreOffice
  (LibreOfficeKit's `setViewReadOnly`) while the document stays loaded
  writable, or editable again. A helper older than this refuses the frame
  as an unknown type and exits, so the editor and the helper are built
  together.

## 0.5.0

- `save` gains `keepPassword` (default `true`): for a document opened with a
  password, `false` writes the file unencrypted. A header without it keeps
  the password.

## 0.4.0

- `windowOpened` gains `x` and `y`, a child window's position in its parent
  (a combo box's list, say); `windowChanged` gains `width` and `height`
  (`size_changed`), `title` (`title_changed`) and `visible`
  (`cursor_visible`). A header without them reads as `null`.

## 0.3.0

- `open` gains `filterOptions`, the import filter's options (a CSV file's
  separator, quote, encoding and first line); a header without it reads as
  empty.

## 0.2.0

- `opened` gains `readOnly` (a header without it reads as false) and
  `lockedBy` (who holds the lock file that made the document read-only).

## 0.1.0

- Protocol 1 between the office editor and `tom_office_host`: a sealed
  message class for every row of the protocol table (start, open, password,
  tiles, input, selection, UNO commands and their values, view, parts,
  callbacks, saving, dialogs as windows and as JSON, ping, shutdown, errors)
  and the clipboard messages `copy`, `clipboard` and `paste`.
- `OfficeProtocolCodec`: frames of a 4-byte big-endian length, a 1-byte type,
  a one-line JSON header ended by a line feed, and the raw pixel bytes of
  `tile` and `windowPixels`; `OfficeFrameReader` for frames split across
  reads; `checkHello` for the protocol number.
- `kOfficeProtocolVersion = 1`.
