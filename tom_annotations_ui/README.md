# tom_annotations_ui

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> This package is BSD-3-Clause licensed.

The UI of [`tom_annotations`](../tom_annotations/): the annotation panel on an
anchor the host resolves, the controller that keeps one store per folder
open, the panel that moves a folder's annotations between backends and
converts its collaboration file, and the indicator of changes not yet
delivered. Forge-free; the host is reached only through the interfaces this
package declares.

## Overview

- **The panel** (`TomAnnotationPanel`) shows the comments, anchored todos and
  appointments on one anchor and is where a comment is written: a new comment,
  a reply, an edit, a quote of the text it anchors on, resolution (which
  collapses a comment and keeps it) and deletion. Each write is a
  `TomAnnotationEdit` the panel hands the host to record on its own history,
  so undo reverses it in order with the host's changes. A write that cannot be
  delivered is reported to the host and stands locally.
- **The host** gives the panel what only it knows (`TomAnnotationPanelHost`):
  the store, the author, the clock, its todo row and appointment editor
  (`TomAnnotationEditorRegistry`), its history, and its anchors
  (`TomAnchorResolver`): a label, whether an anchor and a position inside it
  still resolve, the text at a position, the position the user has selected,
  whether an anchor takes anchor-level annotations only, and a jump to it. An
  annotation whose position no longer resolves is shown as orphaned, never
  removed.
- **The controller** (`TomAnnotationController`) keeps one store per folder,
  refcounted by the files that need it; the host says which folder a file is
  in (`scopeFor`, which carries the host's `TomCollaborationNames`), builds the
  stores (`TomAnnotationStoreFactory`) and, when it syncs, adopts each
  folder's collaboration file into its loop (`TomAnnotationSyncLoop`). It
  reports folders that could not be opened, notices, and the undelivered
  queue; migrates a folder between backends and retires the old copy; finds
  copies a finished switch left behind; and converts the collaboration file
  between its forms.
- **The migration panel** (`TomBackendMigrationPanel`,
  `showTomBackendMigration`) is the operator's view of all of that for one
  folder, with the host's key prompt around a conversion into the encrypted
  form (`TomAnnotationKeyFlow`).
- **The indicator** (`TomAnnotationIndicator`) shows changes saved locally and
  not yet delivered, and retries them when selected;
  `reportTomAnnotationErrors` shows the folders that could not be opened.

## Texts and authorization

Texts are in `lib/resources/tom_annotations_ui_en.json` and declarations in
`tom_annotations_ui_auth.json`; an application mounts the package under the
scope `tom_annotations_ui` and constructs its components there (writes are
`edit`, posting a comment and moving annotations `external`, deleting and
retiring `destructive`). The words a host uses for its anchors can be laid
over with the application's overrides file.

## License

BSD-3-Clause. See [LICENSE](LICENSE).
