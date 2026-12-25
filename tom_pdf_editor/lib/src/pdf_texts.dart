// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Where `tom_pdf_editor` reads its words and grades (the workspace
/// guidelines `i18n.md` and `ui_authorization.md`), and the text reference
/// the PDF packages hand to whoever shows a text.
///
/// The words are `lib/resources/tom_pdf_editor_en.json`, the protectable
/// elements `lib/resources/tom_pdf_editor_auth.json`, both read by an id
/// relative to the package under the scope the editor or its controller was
/// constructed in: the package's own scope (its id `tom_pdf_editor`, at the
/// root or below a host's scope), else the package's scope at the root, where
/// every host mounts the package under its name.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomAuthorization, TomScope, TomScopeBase, TomTexts;

/// The package's name, the id of its scope.
const String kTomPdfEditorPackage = 'tom_pdf_editor';

/// The package's scope at the root: where an application mounts the texts
/// and declarations of `tom_pdf_editor`.
final TomScope tomPdfEditorScope = TomScopeBase(
  scopeId: kTomPdfEditorPackage,
  parentScope: TomScope.defaultScope,
);

/// The scope the editor and its controller read their words and grades
/// under: [scope], the one they were constructed in, when the package is
/// mounted there (its id `tom_pdf_editor`), else [tomPdfEditorScope]. A host
/// that constructs them outside any scope, and another package's widget that
/// embeds one, get the package's own scope at the root.
TomScope tomPdfEditorScopeFor(TomScope scope) =>
    scope.id == kTomPdfEditorPackage ? scope : tomPdfEditorScope;

/// How a host constructs the package's components in the scope it mounts the
/// package under.
abstract final class TomPdfEditorTexts {
  /// Runs [body] in the scope `tom_pdf_editor` below the current one
  /// (`<current>.tom_pdf_editor`): a host that mounts the package under its
  /// own scope constructs the editor and its controller here.
  static T inPackageScope<T>(T Function() body) =>
      TomScope.withScope(kTomPdfEditorPackage, body);

  /// Runs [body] in the scope `tom_pdf_editor` at the root, whatever scope is
  /// current.
  static T atRoot<T>(T Function() body) => tomPdfEditorScope.runInScope(body);
}

/// Grades read next to the texts.
extension TomPdfGrades on TomTexts {
  /// The grade of the element [id] (relative to the package) under the scope
  /// these texts are read in.
  TomAuthState grade(String id) => TomAuthorization.resolveAuth(path(id));
}

/// [child] under [tooltip] when there is one.
Widget tomPdfLockedTip(String? tooltip, Widget child) =>
    tooltip == null ? child : Tooltip(message: tooltip, child: child);

/// A text handed to whoever shows it: an id with its parameters, resolved
/// where it is shown (in the language of then), or a runtime text nothing
/// looks up.
///
/// [TomPdfText.new] names an element of the package that resolves it (the
/// editor's failure, read under its controller's scope);
/// [TomPdfText.library] an element of another package, read under that
/// package's scope at the root wherever the reference travels (an engine
/// package's status message the editor shows).
@immutable
final class TomPdfText {
  /// The text `<id>` (an element id followed by its key) of the package that
  /// resolves it, with [params].
  const TomPdfText(this.id, {this.params = const {}})
    : package = null,
      literal = null;

  /// The text `<id>` of [package], read under that package's scope at the
  /// root.
  const TomPdfText.library(
    String this.package,
    this.id, {
    this.params = const {},
  }) : literal = null;

  /// A runtime text (a file name, an engine's own words) shown as it is.
  const TomPdfText.literal(String this.literal)
    : id = '',
      params = const {},
      package = null;

  /// The element id and key, empty for a literal.
  final String id;

  /// The parameters of the text (a parameter may itself be a [TomPdfText]).
  final Map<String, Object?> params;

  /// The package whose texts hold [id], or `null`: the resolver's own.
  final String? package;

  /// The runtime text, for [TomPdfText.literal].
  final String? literal;

  /// The text in the words of [owner] (the resolving component's texts), or
  /// of [package] at the root.
  String resolve(TomTexts owner) {
    final shown = literal;
    if (shown != null) return shown;
    final library = package;
    final texts = library == null
        ? owner
        : TomTexts(
            TomScopeBase(scopeId: library, parentScope: TomScope.defaultScope),
          );
    return texts.text(
      id,
      params: {
        for (final entry in params.entries)
          entry.key: switch (entry.value) {
            final TomPdfText nested => nested.resolve(owner),
            final value => value,
          },
      },
    );
  }

  @override
  String toString() => literal ?? '${package == null ? '' : '$package:'}$id';
}
