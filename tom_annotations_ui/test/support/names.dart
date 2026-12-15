/// The names and scopes the tests keep annotations under.
library;

import 'package:tom_annotations/tom_annotations.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';

/// The namespace the stored format was first written under.
const testNames = TomCollaborationNames('webwork');

/// The scope serving the file at [locator].
TomAnnotationScope testScopeFor(String locator) =>
    TomAnnotationScope.forDocument(locator, names: testNames);

/// The module's texts, as the tests install them at its scope.
TomTexts testTexts() => TomTexts(
  TomScope.defaultScope.runInScope(
    () => TomScope.withScope('tom_annotations_ui', () => TomScope.current),
  ),
);
