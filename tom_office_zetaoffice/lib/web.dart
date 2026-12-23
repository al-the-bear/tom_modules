// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The ZetaOffice route in a browser (FQ-4 (b)): [TomZetaOfficeView] and its
/// [TomZetaOfficeController] with [TomZetaOfficeWebFiles] (ZetaOffice loaded
/// by the browser from allotropia's CDN after the user agrees, never hosted
/// or mirrored by the application) and [TomZetaOfficeWebServing] (the host
/// page from the application's assets, the document and its saves as blob
/// URLs); [zetaOfficeBrowserDownload], the fallback that hands the file to
/// the user. The application's page must be cross-origin isolated (COOP
/// `same-origin`, COEP `require-corp`). Desktop applications import
/// `tom_office_zetaoffice.dart`.
library;

export 'src/controller.dart';
export 'src/files.dart';
export 'src/trail.dart' show kZetaOfficeDebug;
export 'src/view.dart';
export 'src/zetaoffice_scope.dart'
    show
        tomOfficeZetaOfficeScope,
        tomOfficeZetaOfficeScopeFor,
        TomOfficeZetaOfficeTexts,
        TomOfficeZetaOfficeGrades;
export 'src/web_route.dart';
