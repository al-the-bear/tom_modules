/// Annotations on anything a host can name: comments, anchored todos and
/// appointments, kept per **anchor** — an opaque string the host chooses and
/// the module never interprets — in one store per folder.
///
/// The model ([TomComment], [TomAnnotatedTodo], [TomAnnotationEnvelope],
/// [TomAnchorAnnotations], [TomCollaboration]), the store contract
/// ([TomAnnotationStore]) with its reversible edits ([TomAnnotationEdit]), the
/// plaintext sidecar store ([TomSidecarAnnotationStore]) with its journal and
/// three-way merge, the container codec, backend selection and migration, and
/// the `collaboration` settings group. The GitHub Issues backend is in
/// `github.dart`.
library;

export 'src/annotation.dart';
export 'src/annotation_edit.dart';
export 'src/annotation_journal.dart';
export 'src/annotation_merge.dart';
export 'src/annotation_store.dart';
export 'src/backend_selection.dart';
export 'src/collaboration.dart';
export 'src/collaboration_container.dart';
export 'src/collaboration_settings.dart';
export 'src/comment.dart';
export 'src/container_codec.dart';
export 'src/sidecar_store.dart';
export 'src/collaboration_sync_unit.dart';
