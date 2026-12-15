# Changelog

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
