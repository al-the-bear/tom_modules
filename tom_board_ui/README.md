# tom_board_ui

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> This package is BSD-3-Clause licensed.

The kanban board widget over [`tom_board`](../tom_board/): its columns and
cards, moving a card by drag or menu, column management and the condition
editor over a match grammar. The host owns the board's storage and the items'
writes; the widget plans, asks and reports through callbacks and changes
nothing itself.

## Overview

- **`TomBoardView`** renders a `BoardProjection` the host makes on every
  build. Dragging a card onto a manual column pins it (`onEditBoard`); onto a
  condition column it is planned with `BoardDrop.plan` and, when the item can
  be made to match, handed to `onApplyDrop`; a refusal is reported in words
  (`onRefuse`, default a notice). A drop back into its own condition column
  says why nothing moves.
- **Column management** — add, rename, convert between manual and
  condition-driven, delete, sort, reorder by dragging the header, edit the
  condition, pin a record — goes through `onEditBoard(label, edit)`: the host
  loads its board, runs `edit` and stores it, as one write named `label`.
- **The condition editor** (`showTomBoardConditionEditor`) is the grammar as
  chips: one row per `TomBoardFacetRow`, a conjunction over the rows and a
  disjunction within one. A date facet offers the date keywords; a window
  authored elsewhere is shown and kept.
- **The pin picker**, the column-name, delete, convert and move dialogs are
  public too, for a host that offers them elsewhere.
- **A host's own parts**: `dragOf` (a drag that is also something else, such
  as a transfer another list accepts — `BoardCardDrag` is an interface),
  `cardMenuEntries`, `onCardMenu`, `onFocusCard`, `toolbar`, `wrapColumns`
  (a drop zone for drags from elsewhere), `recordLeading`, `itemBadges`
  (default `TomTodoBadges`), and `TomBoardController.moveCard`.

## Texts and authorization

The widget reads its texts by id under the scope it is constructed in, from
`lib/resources/tom_board_ui_en.json`, and declares its interactive elements in
`lib/resources/tom_board_ui_auth.json` (the workspace guidelines `i18n.md` and
`ui_authorization.md`). An application mounts the package under the scope it
constructs the board in (`buildkit :tom-resources`) and installs the assembled
file before the first widget.

The column actions, the dialogs that change a board and moving a card are
tagged `edit`. `card.moveMenuItem` governs moving: below `full` no card is
dragged and "Move to…" is not offered, so a `read` board shows its columns and
moves nothing.

## License

BSD 3-Clause. See [LICENSE](LICENSE).
