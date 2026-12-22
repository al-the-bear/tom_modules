/// The package's scope at the root.
library;

import 'package:tom_flutter_ui/tom_flutter_ui.dart';

/// The package's scope at the root: where an application mounts the texts
/// and declarations of `tom_credentials_ui`, and the scope a module that
/// cannot know its host's scope runs this package's dialogs in (a storage
/// step's token prompt, `tom_storage_ui`).
final TomScope tomCredentialsUiScope = TomScopeBase(
  scopeId: 'tom_credentials_ui',
  parentScope: TomScope.defaultScope,
);
