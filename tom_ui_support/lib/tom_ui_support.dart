/// Small Flutter building blocks every Tom application uses: colours kept
/// readable against their background (WCAG AA), the editing-surface marker that
/// tells a host which text field its clipboard and text commands act on, the
/// notice queue, and running a change after the frame being built.
library;

export 'src/after_build.dart';
export 'src/colour/readable_colour.dart';
export 'src/editing/editing_surface.dart';
export 'src/legacy_material_host.dart';
export 'src/notices/notices.dart';
