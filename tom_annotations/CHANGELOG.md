# Changelog

## 0.1.0

Taken out of Webwork (`tom_webwork_core`), with the anchor left to the host.

### Added

- **The model.** `TomComment`, `TomAnnotatedTodo` (the `TomItem` itself in
  the todo-file form, its author, `edited_by`, created and updated its own,
  plus `blockId`; webwork 05a_woneb12), appointments (`tom_calendar_model`),
  the per-anchor bucket `TomAnchorAnnotations` and the folder file
  `TomCollaboration` with its codec.
- **The names.** `TomCollaborationNames`: every file name, journal directory,
  issue label and marker built from one namespace the host chooses.
- **The scope.** `TomAnnotationScope`: a folder and the names, and
  `TomAnnotationScope.forDocument` for the folder of a file.
- **The store.** `TomAnnotationStore` with its change stream,
  `TomAnnotationStoreBase`, the reversible edits (`TomAnnotationEdit`), the
  offline journal (`TomMemoryAnnotationJournal`, `TomMediumAnnotationJournal`),
  the three-way merge (`tomMergeAnnotations`), the plaintext sidecar store
  (`TomSidecarAnnotationStore`) and the container codecs.
- **Discovery, selection and migration.** `tomDiscoverCollaboration`,
  `tomCollaborationFormFor`, `tomResolveAnnotationBackend`,
  `tomMigrateAnnotations` with retirement, and the `collaboration` settings
  group (`TomCollaborationSettings`).
- **Sync.** `TomCollaborationSyncUnit`: a folder's collaboration file as a
  `tom_core_sync` unit.
- **GitHub Issues** (`github.dart`): `TomGitHubIssueAnnotationStore` and the
  issue format `TomIssueFormat`.
