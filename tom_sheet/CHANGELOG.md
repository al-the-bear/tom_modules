# Changelog

## Unreleased

### Added

- **CSV** (webwork 07_woneb12): `SheetCsvCodec`, a sheet read from and written to comma-separated values (RFC 4180), the format the sheet's Forge adapter opens.

## 0.1.0

Taken out of Webwork (`tom_webwork_core`, `tom_webwork_structure`), with an
embedded cell's object left to the host.

### Added

- **The sheet.** `Sheet`, `SheetColumn`, `SheetRow`; row heights
  (`heightOf`, `embeddedRowFactor`), `write`, `setRowHeight`,
  `setColumnWidth`, `copy`.
- **The codec.** `SheetCodec`, `SheetEmbeddedCodec`,
  `SheetColumnKeyException`.
- **Row and column operations.** `SheetShift`, `SheetAxis`.
- **Cell operations.** `SheetClip`, `sheetFillWrites` with `SheetFill`,
  `sheetClearWrites`, `sheetShiftFormula`, `SheetCellMover`,
  `sheetMoveCell`.
