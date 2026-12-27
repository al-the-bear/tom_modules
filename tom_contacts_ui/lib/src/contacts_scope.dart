/// The scope the package's widgets read their texts and grades under.
library;

import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomScopeBase;

/// The package's own scope at the root, where every application mounts its
/// texts.
final TomScope tomContactsUiScope = TomScopeBase(
  scopeId: 'tom_contacts_ui',
  parentScope: TomScope.defaultScope,
);

/// The scope a part of the package reads its texts and grades under:
/// [scope] when it is one the package is mounted under (its id
/// `tom_contacts_ui`), else [tomContactsUiScope].
TomScope tomContactsUiScopeFor(TomScope scope) =>
    scope.id == 'tom_contacts_ui' ? scope : tomContactsUiScope;
