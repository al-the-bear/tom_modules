# tom_board

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> This package is BSD-3-Clause licensed.

A kanban board over any item store: the board's definition (columns by
condition or manual order, pins, milestones), the projection that puts the
cards into its columns, and the planning of a drop. Pure Dart: no Flutter, no
storage. The widget is [`tom_board_ui`](../tom_board_ui/).

## Overview

- **The board** (`Board`) is a list of columns and a default sort. A
  `BoardColumn` is a **condition** column — the cards its `match:` condition
  selects, in its sort or the board's, else in source order — or a **manual**
  one, the cards pinned to it in their order, optionally with a
  `BoardMilestone`. A pin is a `BoardAnchor`, written `#<record>[!<item>]`;
  an anchor is pinned in at most one manual column (`Board.pin` moves it,
  `checkAnchorsUnique` refuses a board that pins one twice).
- **The item source** (`BoardSource`, `InMemoryBoardSource`) is a list of
  `BoardRecord`s: a record has an id, a title, labels, the facets a condition
  reads off it (`lookup`), and its items (`BoardItem`, a `TomItem` from
  `tom_todo_model` with the host's tag of where it is stored). An item is
  read by the schema's property names (`boardItemProperty`), then by its
  record's facets.
- **The projection** (`BoardProjection.build`) computes the cards each column
  shows now: a manual column its pins, a pin naming nothing as a placeholder;
  a condition column the records (when its condition names no item facet) or
  the items it selects, minus every card pinned in a manual column; a
  condition that names nothing shows nothing. It is recomputed on every
  render, so a relative `due` window needs no refresh. A host answers sort
  keys of its own through `sortValue`.
- **A drop** onto a condition column means "make this item match":
  `BoardDrop.plan` derives a single-valued `status` or `priority` from the
  condition, checks the item as it would then be, and answers a
  `BoardDropPlan` — the change to make, or a `BoardDropRefusal` (with an
  English developer message for a log). It changes nothing: the host applies
  the plan where the item is stored.

- **The kanban body** (Webwork D8 §5) is read and written here, so every
  application that edits a board document writes the same body:
  `BoardCodec` (`boardFromContent`, `contentFromBoard`: `sort`, `columns`,
  each column `name, match, manual, milestone, sort, order`, with the body's
  refusals), `boardMatchGrammar` (the facets `type`, `category`, `status`,
  `priority`, `due` and `tag`; `due: overdue` only on open items),
  `BoardMatchKey`, `BoardSortKeys` (`headline`, `due`, `priority`,
  `created`, `updated`, each with its direction), and a pin written `#<id>`
  (`boardEncodeAnchor`, `boardAnchorNamesItem`).

Conditions are written in `tom_query`'s match grammar (`MatchGrammar`,
`MatchCondition`, `MatchSortKey`); `boardMatchGrammar` is the board body's,
and a host may state other facets of its own.

## Usage

```dart
final grammar = MatchGrammar([
  MatchValueFacet('status', item: true),
  MatchDateFacet('due', item: true),
]);
final board = Board(columns: [
  BoardColumn.condition(name: 'Open', match: grammar.parse({'status': 'not-started'})),
  BoardColumn.manual(name: 'Today'),
]);
final projection = BoardProjection.build(
  board: board,
  source: InMemoryBoardSource([
    BoardRecord(id: 'groceries', title: 'Groceries', items: [
      BoardItem(TomItem(id: 'milk', headline: 'Milk')),
    ]),
  ]),
);
```

## License

BSD 3-Clause. See [LICENSE](LICENSE).
