/// The kanban board widget over `tom_board`: columns by condition or manual
/// order, cards that move by drag or menu, column management and the
/// condition editor over a match grammar.
///
/// The host owns the board's storage and the items' writes; the widget plans,
/// asks and reports through callbacks. Its texts are read by id under the
/// scope it is constructed in (`lib/resources/tom_board_ui_en.json`) and its
/// interactive elements are declared in `lib/resources/tom_board_ui_auth.json`.
library;

export 'src/board_dialogs.dart';
export 'src/board_view.dart';
