/// Boards over items: a [Board] of condition and manual columns, projected
/// live over a [BoardSource] of records and their items ([BoardProjection]),
/// and the planning of a drop into a condition column ([BoardDrop]).
///
/// Pure Dart: it knows no document, file or widget. A host reads its own
/// storage into a [Board] and a [BoardSource]; the widget is `tom_board_ui`.
library;

export 'src/board.dart';
export 'src/board_codec.dart';
export 'src/board_drop.dart';
export 'src/board_projection.dart';
export 'src/board_source.dart';
