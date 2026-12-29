# Changelog

## Unreleased

### Added

- **The kanban body** (webwork 07_woneb25, moved from Webwork's core so Forge's board adapter reads a board as Webwork does): `BoardCodec`, `boardMatchGrammar`, `BoardMatchKey`, `BoardSortKeys`, `boardEncodeAnchor`, `boardAnchorNamesItem`.

## 0.1.0

Taken out of Webwork (`tom_webwork_core`), generalised over any item store.

### Added

- **The board.** `Board`, `BoardColumn` (condition or manual), `BoardAnchor`,
  `BoardMilestone`; pinning that moves an anchor, and the check that an
  anchor is pinned once.
- **The item source.** `BoardSource`, `InMemoryBoardSource`, `BoardRecord`,
  `BoardItem`, `boardItemProperty`; an item answers its types under
  `BoardItemKeys.type`, by their wire names.
- **The projection.** `BoardProjection`, `BoardColumnProjection`, `BoardCard`
  with `BoardCardKind`, `boardSortValue`.
- **Drop planning.** `BoardDrop.plan`, `BoardDropPlan`, `BoardDropRefusal`.
