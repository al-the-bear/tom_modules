# Changelog

## 0.1.0

Taken out of Webwork (`tom_webwork_spreadsheets`), with the section left to
the host.

### Added

- **The grid.** `TomSheetGrid` with `TomSheetGridState`,
  `TomSheetGridController`; `TomSheetCellView`, `TomSheetRowHeader`,
  `tomSheetGridStyle`.
- **The editor.** `TomSheetEditor`, `TomSheetMemoryEditor`.
- **The formula bar.** `TomSheetFormulaBar`.
- **The clipboard.** `TomSheetClipboard`, `TomSheetTextClipboard`,
  `TomSheetSystemClipboard`.
- **Commands.** `TomSheetCommand`, `tomSheetShiftCommands`,
  `tomSheetShiftFor`, `showTomSheetFormulaAsDart`.
- **Texts and authorization** in `lib/resources/`.

### Fixed

- A row-divider drag on a sheet with no row heights of its own ended after
  its first move: an editable grid now gives every row its height, so the
  fork's list does not switch layout under the pointer.
