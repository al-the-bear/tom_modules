/// `appflowy_editor` as this package takes it — the fork its pubspec pins
/// (`appflowy_editor_fork.yaml`).
///
/// A block plugin is written against the editor package's own types
/// (`BlockComponentBuilder`, `Node`, `SelectionMenuItem`), so a host that
/// writes one imports them from here and does not pin the fork a second time.
library;

export 'package:appflowy_editor/appflowy_editor.dart';
