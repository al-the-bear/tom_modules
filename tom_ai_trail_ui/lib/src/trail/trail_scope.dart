/// The package's scope at the root.
library;

import 'package:tom_flutter_ui/tom_flutter_ui.dart';

/// The package's scope at the root: where an application mounts the texts
/// and declarations of `tom_ai_trail_ui`, and the scope the words are read in
/// that no widget shows: the controller's refusals and `tomAiSessionLine`.
final TomScope tomAiTrailUiScope = TomScopeBase(
  scopeId: 'tom_ai_trail_ui',
  parentScope: TomScope.defaultScope,
);
