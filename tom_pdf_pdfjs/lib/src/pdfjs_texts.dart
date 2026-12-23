// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Where `tom_pdf_pdfjs` reads its words and grades (the workspace
/// guidelines `i18n.md` and `ui_authorization.md`).
///
/// The words are `lib/resources/tom_pdf_pdfjs_en.json`, the protectable
/// elements `lib/resources/tom_pdf_pdfjs_auth.json`, both read by an id
/// relative to the package under the scope the view or its controller was
/// constructed in: the package's own scope (its id `tom_pdf_pdfjs`, at the
/// root or below a host's scope), else the package's scope at the root, where
/// every host mounts the package under its name. The bars it shares with the
/// PDFium editor (`PdfNoticeBar`, `PdfToolbarRow`) take their words from the
/// view, so a host mounts no other package's texts for it.
library;

import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomScopeBase;

/// The package's name, the id of its scope.
const String kTomPdfJsPackage = 'tom_pdf_pdfjs';

/// The package's scope at the root: where an application mounts the texts
/// and declarations of `tom_pdf_pdfjs`.
final TomScope tomPdfJsScope = TomScopeBase(
  scopeId: kTomPdfJsPackage,
  parentScope: TomScope.defaultScope,
);

/// The scope the view and its controller read their words and grades
/// under: [scope], the one they were constructed in, when the package is
/// mounted there (its id `tom_pdf_pdfjs`), else [tomPdfJsScope].
TomScope tomPdfJsScopeFor(TomScope scope) =>
    scope.id == kTomPdfJsPackage ? scope : tomPdfJsScope;

/// How a host constructs the package's components in the scope it mounts the
/// package under.
abstract final class TomPdfJsTexts {
  /// Runs [body] in the scope `tom_pdf_pdfjs` below the current one
  /// (`<current>.tom_pdf_pdfjs`): a host that mounts the package under its
  /// own scope constructs the view and its controller here.
  static T inPackageScope<T>(T Function() body) =>
      TomScope.withScope(kTomPdfJsPackage, body);

  /// Runs [body] in the scope `tom_pdf_pdfjs` at the root, whatever scope is
  /// current.
  static T atRoot<T>(T Function() body) => tomPdfJsScope.runInScope(body);
}
