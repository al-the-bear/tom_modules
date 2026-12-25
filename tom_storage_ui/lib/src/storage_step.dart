/// One storage step — open, create, save, convert — run through the
/// access-token step and reported the same way whichever it was.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_basics/diagnostics.dart';
import 'package:tom_credentials_ui/tom_credentials_ui.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

/// Which storage step ran.
enum TomStorageStep {
  open,
  create,
  save,

  /// A copy written to a new place or in another kind (save as).
  convert,
}

/// What a host says about a failed step: the notice to show and log, and
/// whether trying again can end differently.
class TomStorageFailure {
  const TomStorageFailure({required this.notice, required this.retryable});

  /// The sentence a person reads and the event the log keeps, from one
  /// producer.
  final TomDiagnosticNotice notice;

  /// Whether doing the same thing again can end differently — the backend
  /// did not answer, or asked to wait. A fact about what is stored meets the
  /// same fact again, and an offer to try again would be one that cannot be
  /// kept.
  final bool retryable;
}

/// Turns what [step] met on [locator] into its report.
typedef TomStorageFailureReport =
    TomStorageFailure Function(
      Object error, {
      required String locator,
      required TomStorageStep step,
    });

/// Runs [action] inside the access-token step and reports whatever else it
/// meets.
///
/// Returns null when there is no result: the user declined a prompt, or the
/// step failed and was reported.
///
/// [tokens] is the host's token keeper: a remote step that needs a token, or
/// whose token was refused, asks for one, keeps it and runs again. [around]
/// wraps the step in a host's own prompts outside the token step — a key for
/// an encrypted file, which a remote file must be fetched to be found to
/// need — and answers null when the user declined one. [failure] turns what
/// the step met into the report; [log] records it.
///
/// **A dialog, not a notice.** The user asked for a file and there is none;
/// a snack bar is for something that happened beside what they were doing.
/// "Try again" is offered only where [TomStorageFailure.retryable] says it
/// can help, and repeats [action].
///
/// An exception that is a defect and not an outcome — anything that is not
/// an [Exception] or a [StateError] — is not caught. Texts are read under
/// the scope this is called in.
Future<T?> runTomStorageStep<T>(
  BuildContext context, {
  required TomStorageStep step,
  required String locator,
  required Future<T> Function() action,
  required TomTokenKeeper? tokens,
  required TomStorageFailureReport failure,
  Future<T?> Function(Future<T?> Function() step)? around,
  void Function(TomDiagnosticNotice notice)? log,
}) async {
  final scope = TomScope.current;
  while (true) {
    final Object error;
    try {
      Future<T?> tokenStep() => tokens == null
          ? action()
          // The token prompt is tom_credentials_ui's: made in that package's
          // root-level scope, where an application mounts its texts.
          : tomCredentialsUiScope.runInScope(
              () =>
                  withTomTokenFlow<T>(context, keeper: tokens, action: action),
            );
      return await (around == null ? tokenStep() : around(tokenStep));
    } on Exception catch (e) {
      error = e;
    } on StateError catch (e) {
      // What a codec raises for a file whose parts disagree.
      error = e;
    }
    final report = failure(error, locator: locator, step: step);
    log?.call(report.notice);
    if (!context.mounted) return null;
    final again = await scope.runInScope(
      () => showTomStorageFailure(
        context,
        notice: report.notice,
        locator: locator,
        step: step,
        retryable: report.retryable,
      ),
    );
    if (!again || !context.mounted) return null;
  }
}

/// The report for a file that could not be opened, created, saved or
/// converted. Answers whether the user asked to try again. Texts are read
/// under the scope this is called in.
Future<bool> showTomStorageFailure(
  BuildContext context, {
  required TomDiagnosticNotice notice,
  required String locator,
  required TomStorageStep step,
  required bool retryable,
}) async {
  final scope = TomScope.current;
  final again = await TomDialogs.showDialog<bool>(
    context: context,
    builder: (context) => scope.runInScope(
      () => TomStorageFailureDialog(
        notice: notice,
        locator: locator,
        step: step,
        retryable: retryable,
      ),
    ),
  );
  return again ?? false;
}

/// The dialog of [showTomStorageFailure].
class TomStorageFailureDialog extends TomStatelessWidget {
  TomStorageFailureDialog({
    super.key,
    required this.notice,
    required this.locator,
    required this.step,
    required this.retryable,
  });

  final TomDiagnosticNotice notice;
  final String locator;
  final TomStorageStep step;
  final bool retryable;

  @override
  Widget buildContent(BuildContext context) {
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(notice.message, key: const Key('tom-storage-failure-why')),
        const SizedBox(height: 12),
        Text(
          locator,
          key: const Key('tom-storage-failure-where'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
    final actions = [
      if (retryable)
        TomTextButton(
          key: const Key('tom-storage-failure-retry'),
          tomId: 'failure.retryButton',
          onPressed: () => Navigator.pop(context, true),
        ),
      TomFilledButton(
        key: const Key('tom-storage-failure-close'),
        tomId: 'failure.closeButton',
        onPressed: () => Navigator.pop(context, false),
      ),
    ];
    const key = Key('tom-storage-failure');
    return switch (step) {
      TomStorageStep.open => TomAlertDialog(
        key: key,
        tomId: 'failure.openDialog',
        scrollable: true,
        content: content,
        actions: actions,
      ),
      TomStorageStep.create => TomAlertDialog(
        key: key,
        tomId: 'failure.createDialog',
        scrollable: true,
        content: content,
        actions: actions,
      ),
      TomStorageStep.save => TomAlertDialog(
        key: key,
        tomId: 'failure.saveDialog',
        scrollable: true,
        content: content,
        actions: actions,
      ),
      TomStorageStep.convert => TomAlertDialog(
        key: key,
        tomId: 'failure.convertDialog',
        scrollable: true,
        content: content,
        actions: actions,
      ),
    };
  }
}
