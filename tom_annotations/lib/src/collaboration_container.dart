/// D11 §4.1 discovery and §4.2 creation for the folder's collaboration
/// container — the part that is the same whichever form the container takes.
///
/// Deliberately **KDBX-free**. Deciding *which* container a folder has is a
/// question about file names and heads; only opening the encrypted one needs
/// the KDBX layer (`tom_kdbx_store`). Keeping the decision on this side of the seam is what lets a
/// plaintext-only build discover an encrypted sidecar and say so, instead of
/// being unable to name the situation at all.
library;

import 'package:tom_basics/diagnostics.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'annotation.dart';
import 'internal.dart';

/// Every name an annotation store writes under, derived from one
/// [namespace] the host chooses: the collaboration file names, the history
/// layout, the journal directory, and the labels and markers of the GitHub
/// Issues backend.
///
/// The module never picks a namespace itself. A host's documents and its
/// collaboration files belong together — Webwork's are `*.webwork.*` — and
/// two hosts in one process keep their annotations apart by keeping their
/// names apart. The names are a stored format: a host changes its namespace
/// only by migrating what is stored under the old one.
class TomCollaborationNames {
  /// The token every name is built from, e.g. `webwork`.
  final String namespace;

  const TomCollaborationNames(this.namespace);

  /// The encrypted form (D11 §2.2). Wins discovery when both exist —
  /// encryption is the stronger guarantee.
  String get kdbx => 'collaboration.$namespace.kdbx';

  /// The plaintext form (D11 §2.1).
  String get yaml => 'collaboration.$namespace.yaml';

  /// The extension of a plaintext history snapshot.
  String get yamlExtension => '.$namespace.yaml';

  /// Where a replaced plaintext sidecar is snapshotted, mirroring the bundle
  /// convention (D1 §5.5).
  ///
  /// Written on exactly two paths, per D11 §2.1: a **medium-backed** save whose
  /// content actually changed, and §5 **retirement** — which is the one path
  /// the encrypted form uses too, storing the container's bytes under a
  /// `.kdbx` name. The encrypted form has no *per-save* counterpart, because
  /// KDBX keeps a bucket's prior versions inside the entry (D11 §2.2); the D28
  /// sync push has none either, because a synced container is versioned by the
  /// backend it syncs to.
  static const historyDir = '.history/collaboration';

  /// What a D11 §5 **retirement** snapshot carries before its extension, as
  /// in `<stamp>.retired.<namespace>.yaml`.
  ///
  /// A retirement snapshot is what a mis-targeted migration is recovered
  /// from, so the D11 §2.1 retention rule never removes one. The name is how
  /// the rule knows which it is looking at.
  static const retiredMarker = '.retired';

  /// The suffix that marks an encrypted **document** of the host — what
  /// D11 §4.2 looks for when it decides the default form for a folder that has
  /// no collaboration file yet.
  String get encryptedDocumentSuffix => '.$namespace.kdbx';

  /// The dot-prefixed directory a journal keeps its queues under.
  String get journalDirectory => '.$namespace';

  /// The label every issue of the GitHub Issues backend carries.
  String get issueLabel => '$namespace:annotations';

  /// The prefix of the per-anchor issue label.
  String get anchorLabelPrefix => '$namespace:s:';

  /// The key of the marker that names an issue's anchor in its body.
  String get anchorMarkerKey => '$namespace:section:';

  /// The key of the marker a retired issue carries instead.
  String get retiredAnchorMarkerKey => '$namespace:retired-section:';

  /// The opening line of the fenced block an issue body keeps its todos and
  /// appointments in.
  String get fenceOpen => '```$namespace-collaboration';

  /// The field naming a comment's id in an issue comment's marker.
  String get commentField => '$namespace:comment';

  /// The field naming the GitHub comment a comment was read from.
  String get gitHubCommentField => '$namespace:github-comment';

  @override
  bool operator ==(Object other) =>
      other is TomCollaborationNames && other.namespace == namespace;

  @override
  int get hashCode => namespace.hashCode;

  @override
  String toString() => 'TomCollaborationNames($namespace)';
}

/// The operation name a D11 §4.1 discovery finding is logged under.
const tomCollaborationDiscoveryOperation = 'collaboration.discover';

/// Which container form a folder's collaboration file takes (D11 §2).
///
/// **Declaration order is the D11 §4.1 precedence**, so `values` *is* the rule
/// rather than a list that has to be kept in step with one.
enum TomCollaborationForm {
  kdbx,
  yaml;

  /// The file name this form takes under [names].
  String fileNameIn(TomCollaborationNames names) => switch (this) {
    kdbx => names.kdbx,
    yaml => names.yaml,
  };

  /// Whether the form encrypts at rest (D11 §2.2 only).
  bool get isEncrypted => this == TomCollaborationForm.kdbx;

  /// The locator of this form's file in [scope]'s folder.
  String locatorIn(TomAnnotationScope scope) =>
      joinLocator(scope.folder, fileNameIn(scope.names));
}

/// What D11 §4.1 found in one folder.
///
/// [bothPresent] is carried as a flag rather than left implicit in [warnings]
/// because the two have different jobs: a caller branches on the flag, a person
/// reads the message. Deriving the branch by matching on a rendered sentence is
/// how a diagnostic quietly becomes load-bearing.
class TomCollaborationDiscovery {
  final TomAnnotationScope scope;

  /// The forms whose file exists in the folder.
  final Set<TomCollaborationForm> present;

  TomCollaborationDiscovery({
    required this.scope,
    required Set<TomCollaborationForm> present,
  }) : present = Set.unmodifiable(present);

  /// The form that wins D11 §4.1 precedence, or null when the folder has none.
  TomCollaborationForm? get form {
    for (final candidate in TomCollaborationForm.values) {
      if (present.contains(candidate)) return candidate;
    }
    return null;
  }

  bool get exists => form != null;

  /// Both canonical files exist — a D3 §7.1 diagnostic warning. The KDBX file
  /// wins and the two are **never** merged (D11 §4.1).
  bool get bothPresent => present.length > 1;

  /// The locator of the winning file, or null when the folder has none.
  String? get locator => form?.locatorIn(scope);

  /// D3 §7.1 findings — the log form and the sentence, from one producer.
  ///
  /// Both halves, because this is read by two things that must not disagree: a
  /// snack bar shows [TomDiagnosticNotice.message] and a diagnostics sink
  /// keeps [TomDiagnosticNotice.fields]. Handing the sink the sentence
  /// instead would put a rendered string where D3 §7.1 requires data.
  List<TomDiagnosticNotice> get warnings => bothPresent
      ? [
          TomDiagnosticNotice(
            operation: tomCollaborationDiscoveryOperation,
            fields: {
              'folder': scope.folder,
              'present': [for (final form in present) form.name]..sort(),
              'using': form!.name,
              'ignored': [
                for (final candidate in TomCollaborationForm.values)
                  if (candidate != form && present.contains(candidate))
                    candidate.name,
              ],
            },
            message:
                'Folder ${scope.folder} holds both '
                '${scope.names.kdbx} and '
                '${scope.names.yaml}. The encrypted file is in '
                'use; the plaintext one is ignored and will not receive new '
                'annotations. Convert or remove one of them.',
          ),
        ]
      : const [];

  @override
  String toString() =>
      'TomCollaborationDiscovery(${scope.folder}: '
      '${form?.name ?? 'none'}${bothPresent ? ', both present' : ''})';
}

/// Looks for the folder's collaboration file (D11 §4.1).
///
/// Two head reads, not a directory listing: a head read is the one operation
/// every [TomStorage] backend answers cheaply for a named path, and the
/// question here is exactly "does this path exist".
Future<TomCollaborationDiscovery> tomDiscoverCollaboration({
  required TomStorage storage,
  required TomAnnotationScope scope,
}) async {
  final present = <TomCollaborationForm>{};
  for (final form in TomCollaborationForm.values) {
    if (await storage.headOf(form.locatorIn(scope)) != null) {
      present.add(form);
    }
  }
  return TomCollaborationDiscovery(scope: scope, present: present);
}

/// The form the folder's collaboration file takes, creating nothing (D11 §4.2).
///
/// The form is chosen **once, at creation**, so an existing file always wins:
/// changing form afterwards is the explicit conversion action, never a
/// consequence of a setting being edited or a KDBX document being added.
///
/// For a folder that has none, [configured] — the D3 §1 per-storage-location
/// setting — decides; failing that, the default is KDBX when the folder holds
/// **any** KDBX document, because those users have already opted into
/// encryption.
/// Returns the [TomCollaborationDiscovery] alongside the chosen form, not
/// just the form. The discovery is computed here either way, and it carries the
/// D11 §4.1 **both-present** warning — a folder holding two collaboration files
/// has annotations split across them with one silently ignored, which is
/// precisely the kind of thing a caller must be able to pass on. Returning only
/// the form made that warning uncomputable at every call site and unreachable
/// from this one (`woneprpc13`).
Future<TomCollaborationChoice> tomCollaborationFormFor({
  required TomStorage storage,
  required TomAnnotationScope scope,
  TomCollaborationForm? configured,
}) async {
  final found = await tomDiscoverCollaboration(storage: storage, scope: scope);
  final existing = found.form;
  if (existing != null) {
    return TomCollaborationChoice(form: existing, discovery: found);
  }
  if (configured != null) {
    return TomCollaborationChoice(form: configured, discovery: found);
  }
  return TomCollaborationChoice(
    form: await tomFolderHoldsEncryptedDocument(storage: storage, scope: scope)
        ? TomCollaborationForm.kdbx
        : TomCollaborationForm.yaml,
    discovery: found,
  );
}

/// The D11 §4.2 form choice plus the D11 §4.1 discovery it was made from.
///
/// Two fields rather than one because they answer different questions: [form]
/// is what to build, [discovery] is what the folder actually holds. A caller
/// that only builds reads the first; a caller that also reports reads both, and
/// neither has to re-run the storage reads to get the other.
class TomCollaborationChoice {
  final TomCollaborationForm form;
  final TomCollaborationDiscovery discovery;

  const TomCollaborationChoice({required this.form, required this.discovery});

  /// D3 §7.1 findings for this folder — see
  /// [TomCollaborationDiscovery.warnings].
  List<TomDiagnosticNotice> get warnings => discovery.warnings;

  @override
  String toString() => 'TomCollaborationChoice(${form.name}, $discovery)';
}

/// Whether [scope]'s folder holds at least one encrypted document of the host
/// ([TomCollaborationNames.encryptedDocumentSuffix]).
///
/// A folder that does not exist yet holds nothing — that is not an error, it is
/// the first-annotation-in-a-new-folder case D11 §4.2 is written for.
Future<bool> tomFolderHoldsEncryptedDocument({
  required TomStorage storage,
  required TomAnnotationScope scope,
}) async {
  final List<TomStorageEntry> entries;
  try {
    entries = await storage.list(scope.folder);
  } on TomContainerNotFoundException {
    return false;
  }
  return entries.any(
    (entry) =>
        entry.isFile &&
        entry.name.toLowerCase().endsWith(
          scope.names.encryptedDocumentSuffix,
        ) &&
        entry.name != scope.names.kdbx,
  );
}
