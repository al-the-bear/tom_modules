import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tom_formula/tom_formula.dart';
import 'package:tom_sheet/tom_sheet.dart';

/// The plain-text clipboard a grid copies to and pastes from.
abstract interface class TomSheetTextClipboard {
  Future<void> setText(String text);
  Future<String?> getText();
}

/// The system clipboard.
class TomSheetSystemClipboard implements TomSheetTextClipboard {
  const TomSheetSystemClipboard();

  @override
  Future<void> setText(String text) =>
      Clipboard.setData(ClipboardData(text: text));

  @override
  Future<String?> getText() async =>
      (await Clipboard.getData(Clipboard.kTextPlain))?.text;
}

/// The grids' clipboard.
///
/// A copy puts two things in two places. The system clipboard gets the plain
/// text — the computed values a target that is not a spreadsheet receives.
/// This holds the clip itself, with its formulas and embedded cells, so that
/// a paste back into a grid pastes *sources*.
///
/// A paste reads the system clipboard first. While it still holds exactly the
/// text the last grid copy put there, the held clip is what is pasted; once
/// something else has been copied, that text is, as typed entries
/// ([SheetClip.fromText]).
abstract final class TomSheetClipboard {
  static SheetClip? _held;

  /// Places [clip] on [clipboard].
  static Future<void> put(
    SheetClip clip,
    TomSheetTextClipboard clipboard,
  ) async {
    _held = clip;
    try {
      await clipboard.setText(clip.text);
    } on Object {
      // A host with no clipboard keeps the held clip: a paste in this window
      // still works, which is the case a grid-to-grid copy cares about.
    }
  }

  /// What a paste with its top-left at [at] pastes, or null when the
  /// clipboard holds nothing a grid can take.
  static Future<SheetClip?> take(
    CellAddress at,
    TomSheetTextClipboard clipboard,
  ) async {
    String? text;
    try {
      text = await clipboard.getText();
    } on Object {
      text = null;
    }
    final held = _held;
    if (held != null && (text == null || text == held.text)) return held;
    if (text == null || text.isEmpty) return null;
    return SheetClip.fromText(text, at: at);
  }

  /// Forgets the held clip (test hook).
  @visibleForTesting
  static void reset() => _held = null;
}
