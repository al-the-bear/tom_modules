/// The formatting commands with the tool bar that sends them: the command
/// set, the state a control shows, the sink a body offers, the tool bar, the
/// colour palette and the link dialog. Imports no editor, so a host can show
/// the tool bar — and command a body registered with it — without linking
/// `appflowy_editor` where it draws it.
library;

export 'src/commands/commands.dart';
export 'src/commands/toolbar.dart';
