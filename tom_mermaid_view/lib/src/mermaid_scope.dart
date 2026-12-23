/// The package's scope at the root.
library;

import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';

/// The scope `tom_mermaid_view` reads its words in: at the root, under its
/// package name, where every application that shows a diagram mounts it. A
/// widget library whose few fixed words (the fallback a diagram shows when
/// it cannot be drawn) are the same wherever it is shown (the workspace
/// guideline `i18n.md`, section 4.5).
final TomScope tomMermaidViewScope = TomScopeBase(
  scopeId: 'tom_mermaid_view',
  parentScope: TomScope.defaultScope,
);
