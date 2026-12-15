import 'package:flutter/foundation.dart';

/// The formatting commands of a rich-text body, and the seam a body offers to
/// receive them.
///
/// A tool bar commands whichever body is being edited through the body's
/// [TomRichTextCommandSink], with commands from this closed set: the inline
/// marks, links and colours, the block kinds, indentation, a divider and a
/// page break. A body that cannot perform one refuses by leaving it out of
/// [TomRichTextCommandSink.supports].
///
/// This file imports no editor, so a host can hold the set — a shell's own
/// tool bar, a registry of the body in front — without linking the editor.

/// The inline marks that are on or off.
enum TomRichTextMark {
  bold('bold'),
  italic('italic'),
  underline('underline'),
  strikethrough('strikethrough'),
  code('code');

  /// The name of the inline attribute the mark sets on a run.
  final String attribute;

  const TomRichTextMark(this.attribute);
}

/// What a block can be turned into.
enum TomRichTextBlock {
  paragraph,
  heading,
  quote,
  bulletedList,
  numberedList,
  todoList,

  /// Monospaced, literal, never executed. Its `language` attribute is chosen
  /// on the block itself, not by this command — it is a property of one
  /// block, where a command acts on a selection.
  code,
}

/// A formatting command.
sealed class TomRichTextCommand {
  const TomRichTextCommand();
}

/// Turns [mark] on where it is off and off where it is on.
class TomToggleMark extends TomRichTextCommand {
  final TomRichTextMark mark;

  const TomToggleMark(this.mark);
}

/// Makes the selection a link to [href], or removes the link when null.
class TomSetLink extends TomRichTextCommand {
  final String? href;

  const TomSetLink(this.href);
}

/// Colours the selected text, or removes the colour when [color] is null.
///
/// `#RRGGBB`. The value is stored as it is given, so it has to be a colour
/// an editor and a stylesheet read the same way.
class TomSetTextColor extends TomRichTextCommand {
  final String? color;

  const TomSetTextColor(this.color);
}

/// Colours behind the selected text, or removes the colour when null.
class TomSetBackgroundColor extends TomRichTextCommand {
  final String? color;

  const TomSetBackgroundColor(this.color);
}

/// Turns the selected blocks into [block]. [level] is read for a heading.
class TomSetBlock extends TomRichTextCommand {
  final TomRichTextBlock block;
  final int level;

  const TomSetBlock(this.block, {this.level = 1})
    : assert(level >= 1 && level <= 6);
}

/// Indents the selected blocks.
class TomIndent extends TomRichTextCommand {
  const TomIndent();
}

/// Outdents the selected blocks.
class TomOutdent extends TomRichTextCommand {
  const TomOutdent();
}

/// Puts a divider after the block the selection ends in.
class TomInsertDivider extends TomRichTextCommand {
  const TomInsertDivider();
}

/// Puts a page break after the block the selection ends in: a labelled
/// divider on screen, a new page when printed.
class TomInsertPageBreak extends TomRichTextCommand {
  const TomInsertPageBreak();
}

/// What the selection is, so a control can show itself as on.
@immutable
class TomRichTextState {
  /// The marks every selected run carries.
  final Set<TomRichTextMark> marks;

  /// What the block the selection starts in is, or null when it is a block
  /// this command set does not produce.
  final TomRichTextBlock? block;

  /// The heading level, when [block] is a heading.
  final int? headingLevel;

  /// Whether the selection holds text, as a link and a colour need.
  final bool hasRange;

  const TomRichTextState({
    this.marks = const {},
    this.block,
    this.headingLevel,
    this.hasRange = false,
  });

  static const none = TomRichTextState();
}

/// A rich-text body, as a tool bar sees it.
abstract interface class TomRichTextCommandSink implements Listenable {
  /// What the selection is now. [Listenable] tells when it has changed.
  TomRichTextState get state;

  /// Whether this body performs [command]. A control whose command is not
  /// supported is disabled.
  bool supports(TomRichTextCommand command);

  /// Performs [command] on the selection. The body hands what that changes
  /// to its host as it hands over typing.
  Future<void> apply(TomRichTextCommand command);
}
