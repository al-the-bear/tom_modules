/// The UI of `tom_annotations`: the annotation panel over an anchor the host
/// resolves ([TomAnnotationPanel], [TomAnchorResolver],
/// [TomAnnotationPanelHost]), the controller that keeps one store per folder
/// open ([TomAnnotationController]), the backend migration and conversion
/// panel ([TomBackendMigrationPanel]), the undelivered-annotations indicator
/// ([TomAnnotationIndicator]), the sentences they say
/// ([tomBackendLabel] and the rest), and the editor registry a host fills
/// ([TomAnnotationEditorRegistry]).
library;

export 'src/annotation_controller.dart';
export 'src/annotation_editors.dart';
export 'src/annotation_host.dart';
export 'src/annotation_indicator.dart';
export 'src/annotation_panel.dart';
export 'src/backend_migration_panel.dart';
export 'src/backend_prose.dart';
