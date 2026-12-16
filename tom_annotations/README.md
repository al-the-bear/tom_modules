# tom_annotations

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> This package is BSD-3-Clause licensed.

Annotations on anything a host can name: comments, anchored todos and
appointments, kept per **anchor** — a string the host chooses and the module
never interprets — in one store per folder. Pure Dart: no Flutter. The GitHub
Issues backend is behind `github.dart`, the one entry point that takes an HTTP
stack.

## Overview

- **Anchors are the host's.** A store keeps a bucket of annotations per anchor
  (`TomAnchorAnnotations`): its comments, its todos and its appointments. Webwork
  anchors on a section's UUID; a file host can anchor on a path or a line
  (`docs/notes.md#L12`). An annotation may also carry a position inside its
  anchor (`blockId` on a todo and a comment), which the module keeps and
  does not read either.
- **Names are the host's too.** `TomCollaborationNames` builds every name the
  module writes from one namespace: `collaboration.<namespace>.yaml` and
  `.kdbx`, the journal directory `.<namespace>/`, the issue labels
  `<namespace>:annotations` and `<namespace>:s:<anchor>`, the issue markers and
  the fenced `<namespace>-collaboration` block. Two hosts in one folder keep
  their annotations apart by their names. A `TomAnnotationScope` is a folder
  and the names; `TomAnnotationScope.forDocument` finds the folder of a file,
  bundle directory or `git:` locator.
- **The model.** `TomComment` (a thread reply names its parent, a resolved
  comment keeps its text), `TomAnnotatedTodo` (the `TomItem` itself in the
  todo-file form, its author, editor and times its own, plus `blockId`),
  appointments
  (`CalendarAppointment`), and `TomCollaboration`, a folder's file, with its
  deterministic YAML codec (`TomCollaborationCodec`).
- **The store** (`TomAnnotationStore`): load, read an anchor's bucket, nine
  mutators, flush, retire, and a synchronous change stream. Each mutation is
  reversible through `TomAnnotationEdit`, which a host records on its own undo
  history. `TomAnnotationStoreBase` holds the in-memory state, the dirty set,
  the per-item three-way merge (`tomMergeAnnotations`, newest edit wins, the
  loser kept as a `TomAnnotationConflict`) and the offline journal
  (`TomMediumAnnotationJournal`: one file per entry, two writers never collide).
- **The sidecar** (`TomSidecarAnnotationStore`) keeps a folder's annotations in
  `collaboration.<namespace>.yaml` over any `TomBundleMedium`, with bounded
  history under `.history/collaboration/`. The container codecs
  (`TomCollaborationContainerCodec`) turn either form into a `TomCollaboration`
  and back; the encrypted form is a host's (Webwork's is KDBX).
- **Discovery and selection.** `tomDiscoverCollaboration` finds the folder's
  file and reports when both forms are present; `tomCollaborationFormFor`
  decides the form of a new one; `tomResolveAnnotationBackend` decides between
  the sidecar and GitHub Issues from the folder and the settings
  (`TomCollaborationSettings`, the `collaboration` settings group).
  `tomMigrateAnnotations` copies a folder between backends and
  `tomRetireMigrationSource` retires the old one.
- **Sync.** `TomCollaborationSyncUnit` is a folder's collaboration file as a
  `tom_core_sync` unit: pull, merge, compare-and-swap push.
- **GitHub Issues** (`package:tom_annotations/github.dart`):
  `TomGitHubIssueAnnotationStore` keeps one issue per anchor — its comments as
  the issue's comments, its todos and appointments in a fenced block of the
  body — and `TomIssueFormat` writes and reads the labels, the marker and the
  block.

## Example

```dart
import 'package:tom_annotations/tom_annotations.dart';
import 'package:tom_core_storage/tom_core_storage.dart';

Future<void> main() async {
  const names = TomCollaborationNames('forge');
  final store = TomSidecarAnnotationStore(
    medium: TomMemoryBundleMedium(),
    scope: TomAnnotationScope.forDocument('/repo/docs/notes.md', names: names),
  );
  await store.load();
  await store.addComment(
    'docs/notes.md#L12',
    TomComment(
      id: 'c0000000-0000-4000-8000-000000000001',
      created: DateTime.now(),
      author: 'alexis',
      body: 'Typo here.',
    ),
  );
  await store.flush(); // writes collaboration.forge.yaml
}
```

## License

BSD-3-Clause. See [LICENSE](LICENSE).
