# Changelog

## 0.1.0

Taken out of Webwork (`tom_webwork_todos`), over `tom_board` instead of
Webwork's documents and sections.

### Added

- **The board widget.** `TomBoardView` with `TomBoardController`,
  `BoardCardDrag` and `BoardCardDragData`, `TomBoardCardMenuEntry`.
- **The dialogs.** `showTomBoardConditionEditor` with `TomBoardFacetRow`,
  `showTomBoardPinPicker`, `showTomBoardColumnNameDialog`,
  `showTomBoardDeleteColumnDialog`, `showTomBoardConvertColumnDialog`,
  `showTomBoardMoveDialog`.
- **Texts and authorization.** `lib/resources/tom_board_ui_en.json` and
  `tom_board_ui_auth.json`, with both coverage tests.
