// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The office editor's panels around the document: detection's states, the
/// password question, the read-only bar, the conflict banner, the stopped
/// and failed views.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_tool_installer_ui/tom_tool_installer_ui.dart'
    show libreOfficeReasonText;
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_tool_installer/tom_tool_installer.dart';

import '../controller.dart';
import '../office_editor_texts.dart';

/// [button] made with [action] when [grade] lets the user see it, `null`
/// when it is `none`; below `full` inactive under [notPermitted].
Widget? tomOfficeGradedButton(
  TomAuthState grade,
  String notPermitted,
  VoidCallback? action,
  Widget Function(VoidCallback? onPressed) button,
) {
  if (!grade.isVisible) return null;
  final allowed = grade.isInteractive;
  return tomOfficeLockedTip(
    allowed ? null : notPermitted,
    button(allowed ? action : null),
  );
}

/// The view of a tab whose detection did not answer `found`.
///
/// Its words are `tom_office_editor`'s texts under the scope it is
/// constructed in; each button is graded by its own element: `none` leaves
/// it out, below `full` it is shown inactive and says the user may not use
/// it (*Choose LibreOffice…* is `detection.chooseLibreOfficeButton`).
class TomOfficeDetectionView extends TomStatefulWidget {
  /// The view for [installation]. Each callback adds its button when given.
  TomOfficeDetectionView({
    super.key,
    required this.installation,
    this.onCheckAgain,
    this.onChooseLibreOffice,
    this.onOpenDownloadPage,
    this.onOpenLibreOffice,
  });

  /// Detection's answer.
  final LibreOfficeInstallation installation;

  /// *Check again*.
  final VoidCallback? onCheckAgain;

  /// *Choose LibreOffice…* (sets the user's path).
  final VoidCallback? onChooseLibreOffice;

  /// The download page.
  final VoidCallback? onOpenDownloadPage;

  /// *Open LibreOffice* (a quarantined copy).
  final VoidCallback? onOpenLibreOffice;

  @override
  TomScope get constructionScope =>
      tomOfficeEditorScopeFor(super.constructionScope);

  @override
  State<TomOfficeDetectionView> createState() => _DetectionViewState();
}

class _DetectionViewState extends TomState<TomOfficeDetectionView> {
  late final TomTexts texts = TomTexts(widget.constructionScope);

  Widget _message(LibreOfficeInstallation i) {
    const key = ValueKey('office-detection-message');
    return switch (i.state) {
      LibreOfficeState.found => TomText(
        key: key,
        tomId: 'detection.foundText',
        params: {'version': i.version ?? ''},
        textAlign: TextAlign.center,
      ),
      LibreOfficeState.missing => TomText(
        key: key,
        tomId: 'detection.missingText',
        textAlign: TextAlign.center,
      ),
      LibreOfficeState.tooOld => TomText(
        key: key,
        tomId: 'detection.tooOldText',
        params: {
          'version': i.version ?? '?',
          'minimum': i.minimumVersion ?? kLibreOfficeMinimumVersion,
        },
        textAlign: TextAlign.center,
      ),
      LibreOfficeState.damaged => TomText(
        key: key,
        tomId: 'detection.damagedText',
        params: {'path': i.bundlePath ?? '?'},
        textAlign: TextAlign.center,
      ),
      LibreOfficeState.quarantined => TomText(
        key: key,
        tomId: 'detection.quarantinedText',
        textAlign: TextAlign.center,
      ),
    };
  }

  @override
  Widget buildContent(BuildContext context) {
    final installation = widget.installation;
    final state = installation.state;
    final showDownload =
        state == LibreOfficeState.missing || state == LibreOfficeState.tooOld;
    final notPermitted = texts.text('common.notPermittedText.label');
    // A damaged copy names its failing check, worded from its reason code.
    final reason = state == LibreOfficeState.damaged
        ? libreOfficeReasonText(installation)
        : null;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.description_outlined, size: 40),
            const SizedBox(height: 12),
            _message(installation),
            if (reason != null) ...[
              const SizedBox(height: 8),
              // The failing check, worded from its reason code (the install
              // help's words, tom_tool_installer_ui), its output a parameter.
              SelectableText(
                reason,
                key: const ValueKey('office-detection-reason'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                if (showDownload && widget.onOpenDownloadPage != null)
                  ?tomOfficeGradedButton(
                    texts.grade('detection.downloadButton'),
                    notPermitted,
                    widget.onOpenDownloadPage,
                    (onPressed) => TomTextButton(
                      key: const ValueKey('office-download'),
                      tomId: 'detection.downloadButton',
                      onPressed: onPressed,
                    ),
                  ),
                if (showDownload && widget.onChooseLibreOffice != null)
                  ?tomOfficeGradedButton(
                    texts.grade('detection.chooseLibreOfficeButton'),
                    notPermitted,
                    widget.onChooseLibreOffice,
                    (onPressed) => TomOutlinedButton(
                      key: const ValueKey('office-choose'),
                      tomId: 'detection.chooseLibreOfficeButton',
                      onPressed: onPressed,
                    ),
                  ),
                if (state == LibreOfficeState.quarantined &&
                    widget.onOpenLibreOffice != null)
                  ?tomOfficeGradedButton(
                    texts.grade('detection.openLibreOfficeButton'),
                    notPermitted,
                    widget.onOpenLibreOffice,
                    (onPressed) => TomOutlinedButton(
                      key: const ValueKey('office-open-libreoffice'),
                      tomId: 'detection.openLibreOfficeButton',
                      onPressed: onPressed,
                    ),
                  ),
                if (widget.onCheckAgain != null)
                  ?tomOfficeGradedButton(
                    texts.grade('detection.checkAgainButton'),
                    notPermitted,
                    widget.onCheckAgain,
                    (onPressed) => TomFilledButton(
                      key: const ValueKey('office-check-again'),
                      tomId: 'detection.checkAgainButton',
                      onPressed: onPressed,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The masked password question (the password is never kept here beyond
/// the field). Its words are `tom_office_editor`'s texts under the scope it
/// is constructed in.
class TomOfficePasswordPanel extends TomStatefulWidget {
  /// The panel for [request].
  TomOfficePasswordPanel({
    super.key,
    required this.name,
    required this.request,
    required this.onAnswer,
    this.onAnswerRemembered,
  });

  /// The file's name.
  final String name;

  /// The question.
  final TomOfficePasswordRequest request;

  /// The answer; `null` cancels (or opens read-only, for a password to
  /// modify).
  final ValueChanged<String?> onAnswer;

  /// The answer to a request with a [TomOfficePasswordRequest.place]:
  /// the password and whether the user asked to remember it there. Without
  /// it, [onAnswer] takes every answer and nothing is offered.
  final void Function(String? password, {required bool remember})?
  onAnswerRemembered;

  @override
  TomScope get constructionScope =>
      tomOfficeEditorScopeFor(super.constructionScope);

  @override
  State<TomOfficePasswordPanel> createState() => _TomOfficePasswordPanelState();
}

class _TomOfficePasswordPanelState extends TomState<TomOfficePasswordPanel> {
  final _field = TextEditingController();
  late final TomTexts texts = TomTexts(widget.constructionScope);

  /// Whether *Remember in this document* is ticked: preset when the
  /// remembered password did not fit, so the new one replaces it.
  late bool _remember = widget.request.rememberedDidNotFit;

  /// Whether the prompt offers to remember the password: not for a keeper
  /// that offers after the open (the editor's save bar asks then).
  bool get _offersRemember =>
      widget.request.place != null &&
      !widget.request.offersAfterOpen &&
      widget.onAnswerRemembered != null;

  @override
  void didUpdateWidget(TomOfficePasswordPanel old) {
    super.didUpdateWidget(old);
    if (old.request.attempt != widget.request.attempt) _field.clear();
    if (old.request.toModify != widget.request.toModify) {
      _remember = widget.request.rememberedDidNotFit;
    }
  }

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _field.text;
    _field.clear();
    _answer(text);
  }

  void _setRemember(bool? value) => setState(() => _remember = value ?? false);

  void _answer(String? text) {
    final remembered = widget.onAnswerRemembered;
    if (_offersRemember && remembered != null) {
      remembered(text, remember: _remember);
    } else {
      widget.onAnswer(text);
    }
  }

  @override
  Widget buildContent(BuildContext context) {
    final r = widget.request;
    final notPermitted = texts.text('common.notPermittedText.label');
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                r.toModify
                    ? TomText(
                        tomId: 'password.editPasswordText',
                        params: {'name': widget.name},
                      )
                    : TomText(
                        tomId: 'password.openPasswordText',
                        params: {'name': widget.name},
                      ),
                if (r.place case final place?)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: TomText(
                      key: const ValueKey('office-password-place'),
                      tomId: 'password.placeText',
                      params: {
                        'headline': place.headline,
                        'document': place.container,
                      },
                    ),
                  ),
                if (r.rememberedDidNotFit)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: TomText(
                      key: const ValueKey('office-password-stale'),
                      tomId: 'password.rememberedDidNotFitText',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                if (r.attempt > 1)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: TomText(
                      key: const ValueKey('office-password-wrong'),
                      tomId: 'password.wrongPasswordText',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                TomTextField(
                  key: const ValueKey('office-password-field'),
                  tomId: 'password.passwordField',
                  controller: _field,
                  obscureText: true,
                  autofocus: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  onSubmitted: (_) => _submit(),
                ),
                if (_offersRemember)
                  r.rememberedDidNotFit
                      ? TomCheckboxListTile(
                          key: const ValueKey('office-password-remember'),
                          tomId: 'password.replaceRememberedCheckbox',
                          value: _remember,
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          onChanged: _setRemember,
                        )
                      : TomCheckboxListTile(
                          key: const ValueKey('office-password-remember'),
                          tomId: 'password.rememberCheckbox',
                          value: _remember,
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          onChanged: _setRemember,
                        ),
                const SizedBox(height: 12),
                OverflowBar(
                  alignment: MainAxisAlignment.end,
                  spacing: 8,
                  overflowAlignment: OverflowBarAlignment.end,
                  children: [
                    ?(r.toModify
                        ? tomOfficeGradedButton(
                            texts.grade('password.openReadOnlyButton'),
                            notPermitted,
                            () => _answer(null),
                            (onPressed) => TomTextButton(
                              key: const ValueKey('office-password-cancel'),
                              tomId: 'password.openReadOnlyButton',
                              onPressed: onPressed,
                            ),
                          )
                        : tomOfficeGradedButton(
                            texts.grade('common.cancelButton'),
                            notPermitted,
                            () => _answer(null),
                            (onPressed) => TomTextButton(
                              key: const ValueKey('office-password-cancel'),
                              tomId: 'common.cancelButton',
                              onPressed: onPressed,
                            ),
                          )),
                    ?tomOfficeGradedButton(
                      texts.grade('password.openButton'),
                      notPermitted,
                      _submit,
                      (onPressed) => TomFilledButton(
                        key: const ValueKey('office-password-ok'),
                        tomId: 'password.openButton',
                        onPressed: onPressed,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The words for a read-only reason, in those of [texts] (default:
/// `tom_office_editor`'s under the scope current now).
String officeReadOnlyMessage(
  TomOfficeReadOnlyReason reason, {
  String? lockedBy,
  TomTexts? texts,
}) {
  final words = texts ?? TomTexts(tomOfficeEditorScopeFor(TomScope.current));
  return switch (reason) {
    TomOfficeReadOnlyReason.host => words.text('readOnly.hostText.label'),
    TomOfficeReadOnlyReason.notPermitted => words.text(
      'common.notPermittedText.label',
    ),
    TomOfficeReadOnlyReason.notWritable => words.text(
      'readOnly.notWritableText.label',
    ),
    TomOfficeReadOnlyReason.locked =>
      lockedBy == null
          ? words.text('readOnly.lockedText.label')
          : words.text(
              'readOnly.lockedByText.label',
              params: {'holder': lockedBy},
            ),
    TomOfficeReadOnlyReason.passwordToModify => words.text(
      'readOnly.passwordToModifyText.label',
    ),
    TomOfficeReadOnlyReason.passwordProtected => words.text(
      'readOnly.passwordProtectedText.label',
    ),
  };
}

/// A bar above the document.
class TomOfficeBar extends StatelessWidget {
  /// A bar with [message] and [actions].
  const TomOfficeBar({
    super.key,
    required this.message,
    this.actions = const [],
    this.warning = false,
  });

  /// The text.
  final String message;

  /// Its buttons.
  final List<Widget> actions;

  /// A warning's colours.
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: warning ? scheme.errorContainer : scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Row(
          children: [
            Icon(
              warning ? Icons.warning_amber_outlined : Icons.lock_outline,
              size: 16,
              color: warning
                  ? scheme.onErrorContainer
                  : scheme.onSecondaryContainer,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: warning
                      ? scheme.onErrorContainer
                      : scheme.onSecondaryContainer,
                ),
                overflow: TextOverflow.ellipsis,
                maxLines: 2,
              ),
            ),
            ...actions,
          ],
        ),
      ),
    );
  }
}

/// A centred message with one action (the stopped and failed views). The
/// message, its detail and the button's label are given in their words;
/// without a label the button says `common.okButton`'s.
class TomOfficeMessageView extends TomStatelessWidget {
  /// The view.
  TomOfficeMessageView({
    super.key,
    required this.message,
    this.detail,
    this.actionLabel,
    this.onAction,
    this.actions = const [],
  });

  /// The message.
  final String message;

  /// Its detail.
  final String? detail;

  /// The button's label.
  final String? actionLabel;

  /// The button.
  final VoidCallback? onAction;

  /// Buttons shown before it.
  final List<Widget> actions;

  @override
  Widget buildContent(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          if (detail != null) ...[
            const SizedBox(height: 8),
            SelectableText(
              detail!,
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
          if (onAction != null || actions.isNotEmpty) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                ...actions,
                if (onAction != null)
                  actionLabel == null
                      ? TomFilledButton(
                          tomId: 'common.okButton',
                          onPressed: onAction,
                        )
                      : FilledButton(
                          onPressed: onAction,
                          child: Text(actionLabel!),
                        ),
              ],
            ),
          ],
        ],
      ),
    ),
  );
}
