# Changelog

## 0.1.0

Taken out of Webwork (`tom_webwork_ui`), with the anchor and the sync loop
left to the host.

### Added

- The annotation indicator's label shrinks with an ellipsis instead of overflowing a narrow status bar (webwork 06_woneb5).
- A §4.1 discovery finding (both collaboration files in a folder) is worded by this module from its scope (`prose.bothPresentText`, `tomAnnotationNoticeMessage`); `TomAnnotationNotice.wording` resolves a notice when it is shown (webwork 05d_woneb3).
- **The panel.** `TomAnnotationPanel`: comments with replies, resolution and
  quoting, anchored todos and appointments on one anchor, each write a
  `TomAnnotationEdit` recorded on the host's history; positions that no longer
  resolve shown as orphaned, never removed. A new todo is an item created
  by the identity now, its block the selected position (webwork 05a_woneb12).
- **The host.** `TomAnchorResolver` (label, whether an anchor and a position
  resolve, the text at a position, the selected position, anchor-level-only,
  jump, the subject for the host's editors), `TomAnnotationPanelHost`, and
  `TomAnnotationEditorRegistry` with `TomAnnotationTodoContext`.
- **The controller.** `TomAnnotationController`: one store per folder,
  refcounted by the files that need it, the folder given by the host's
  `scopeFor`; notices, errors, the undelivered queue, backend migration with
  the orphaned-source probe, and container conversion; a host's sync loop
  through `TomAnnotationSyncLoop`.
- **The migration panel.** `TomBackendMigrationPanel` and
  `showTomBackendMigration`, with the host's key prompt (`TomAnnotationKeyFlow`).
- **The indicator.** `TomAnnotationIndicator`, `tomAnnotationIndicatorText`
  and `reportTomAnnotationErrors`.
- **The sentences.** `tomBackendLabel`, `tomCollaborationFormLabel` and the
  other prose, read from the module's texts.
- Texts in `lib/resources/tom_annotations_ui_en.json`, authorization in
  `tom_annotations_ui_auth.json` (writes `edit`, posting a comment and moving
  annotations `external`, deleting and retiring `destructive`).
