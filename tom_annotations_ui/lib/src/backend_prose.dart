/// The sentences the annotation surfaces say about backends, forms and
/// failures: one producer, so the panel, the indicator and a host's settings
/// cannot word the same fact twice.
///
/// Each takes the [TomTexts] to read from — the module's scope, as the caller
/// holds it.
library;

import 'package:tom_annotations/tom_annotations.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_core_storage/tom_core_storage.dart';

import 'annotation_controller.dart';

/// The name of [backend] for a person.
String tomBackendLabel(TomTexts texts, TomAnnotationBackend backend) =>
    switch (backend) {
      TomAnnotationBackend.sidecar => texts.text('prose.sidecarText.label'),
      TomAnnotationBackend.githubIssues => texts.text(
        'prose.githubIssuesText.label',
      ),
    };

/// The name of [form] for a person, with the file it is under [names].
String tomCollaborationFormLabel(
  TomTexts texts,
  TomCollaborationForm form,
  TomCollaborationNames names,
) => switch (form) {
  TomCollaborationForm.kdbx => texts.text(
    'prose.encryptedFormText.label',
    params: {'file': names.kdbx},
  ),
  TomCollaborationForm.yaml => texts.text(
    'prose.plainFormText.label',
    params: {'file': names.yaml},
  ),
};

/// A backend that still holds annotations for [anchors] of this folder while
/// another serves it.
String tomOrphanedSourceMessage(
  TomTexts texts, {
  required TomAnnotationBackend backend,
  required int anchors,
}) => texts.text(
  'prose.orphanedSourceText.label',
  params: {'backend': tomBackendLabel(texts, backend), 'count': anchors},
);

/// GitHub Issues keeps annotations per repository: what a copy of [anchors]
/// covered (or, [copied] false, what it holds).
String tomIssuesExtentMessage(
  TomTexts texts, {
  required String repository,
  required int anchors,
  bool copied = true,
}) => copied
    ? texts.text(
        'prose.issuesCopiedExtentText.label',
        params: {'repository': repository, 'count': anchors},
      )
    : texts.text(
        'prose.issuesHeldExtentText.label',
        params: {'repository': repository, 'count': anchors},
      );

/// Why a retirement out of GitHub Issues was refused: the copy holds [unheld]
/// places of [repository] that nothing open in the folder holds.
String tomExtentRefusedMessage(
  TomTexts texts, {
  required String repository,
  required int unheld,
}) => texts.text(
  'prose.extentRefusedText.label',
  params: {'repository': repository, 'count': unheld},
);

/// The repository [scope] lives in (`owner/repo`), else its folder.
String tomRepositoryLabel(TomAnnotationScope scope) {
  final repo = tomGitHubRepoOf(scope);
  return repo == null ? scope.folder : '${repo.owner}/${repo.repo}';
}

/// A probe of [backend] that did not answer. The failure itself goes to the
/// diagnostics log, never into the sentence.
String tomSourceProbeFailureMessage(
  TomTexts texts,
  TomAnnotationBackend backend,
) => texts.text(
  'prose.probeFailedText.label',
  params: {'backend': tomBackendLabel(texts, backend)},
);

/// Why a folder's annotations could not be opened.
String tomAnnotationOpenFailureMessage(TomTexts texts, Object error) {
  if (error is TomAnnotationBackendUnavailable) {
    return texts.text(
      'prose.backendUnavailableText.label',
      params: {
        'backend': tomBackendLabel(texts, error.requested),
        'reason': error.reason,
      },
    );
  }
  if (error is TomUnreachableException) {
    return texts.text('prose.unreachableText.label');
  }
  if (error is TomMigrationExtentRefused) {
    return tomExtentRefusedMessage(
      texts,
      repository: error.repository,
      unheld: error.unheld.length,
    );
  }
  // The controller's own refusals: written for a reader, and only the
  // `Bad state: ` prefix is a developer's.
  if (error is StateError) return error.message;
  if (error is TomStructuredFailure) {
    final status = error.diagnosticFields['status'];
    if (status != null) {
      return texts.text(
        'prose.serviceErrorText.label',
        params: {'status': '$status'},
      );
    }
  }
  return texts.text('prose.unreadableText.label');
}

/// Which act of a migration panel failed — each leaves a different state, so
/// each is reported differently.
enum TomMigrationStep {
  /// The copy into the target backend.
  copy,

  /// The conversion of the container form.
  convert,

  /// The retirement of a migration's source.
  retire,

  /// The retirement of an orphaned source.
  retireOrphan,
}

/// What a failed migration [step] means for the user. A failure that is not
/// one of the panel's own refusals is described by the step, never by its
/// text, which was written for a developer and can quote the file it failed
/// on; the panel logs it as structure.
String tomMigrationFailureMessage(
  TomTexts texts,
  Object failure, {
  required TomMigrationStep step,
  required TomAnnotationBackend active,
}) {
  if (failure is TomAnnotationBackendUnavailable) {
    return texts.text(
      'prose.migrationUnavailableText.label',
      params: {
        'backend': tomBackendLabel(texts, failure.requested),
        'reason': failure.reason,
        'active': tomBackendLabel(texts, active),
      },
    );
  }
  if (failure is TomMigrationExtentRefused) {
    return tomExtentRefusedMessage(
      texts,
      repository: failure.repository,
      unheld: failure.unheld.length,
    );
  }
  if (failure is StateError) return failure.message;
  if (failure is ArgumentError) return '${failure.message}';
  final details = texts.text('prose.detailsLoggedText.label');
  final active_ = tomBackendLabel(texts, active);
  final reassurance = switch (step) {
    // The swap happens only after the copy returns, and the copy skips an
    // item whose id the target already holds: re-running is safe.
    TomMigrationStep.copy => texts.text(
      'prose.copyFailedText.label',
      params: {'active': active_},
    ),
    // The converter removes the source last and takes the target back out if
    // that fails; the folder is re-opened either way.
    TomMigrationStep.convert => texts.text('prose.convertFailedText.label'),
    // A retirement that failed has not happened: both copies survive.
    TomMigrationStep.retire => texts.text('prose.retireFailedText.label'),
    // This path never saw a copy, so it promises only what it observed.
    TomMigrationStep.retireOrphan => texts.text(
      'prose.retireOrphanFailedText.label',
    ),
  };
  return '$reassurance\n\n$details';
}

/// What a [notice] about a folder that opened says to the user: a D11 §4.1
/// discovery finding (both collaboration files present) is worded here from
/// its scope; any other finding was worded by whoever raised it.
String tomAnnotationNoticeMessage(TomTexts texts, TomAnnotationNotice notice) {
  final finding = notice.finding;
  if (finding.operation != tomCollaborationDiscoveryOperation) {
    return finding.message;
  }
  final names = notice.scope.names;
  return texts.text(
    'prose.bothPresentText.label',
    params: {
      'folder': notice.scope.folder,
      'kdbx': names.kdbx,
      'yaml': names.yaml,
    },
  );
}
