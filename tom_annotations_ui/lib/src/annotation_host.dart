/// What the annotation panel and controller need from their host, and
/// nothing more: the module never interprets an anchor or names a host type.
library;

import 'package:flutter/widgets.dart';
import 'package:tom_annotations/tom_annotations.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_core_sync/tom_core_sync.dart';

import 'annotation_editors.dart';

/// What a host says about its anchors.
///
/// An anchor is the string a host keeps annotations under — Webwork a
/// section's id, a file host a path. A **position** is a place inside an
/// anchor an annotation may name (Webwork a block of the section); the module
/// stores it and asks the host about it, never reads it.
abstract interface class TomAnchorResolver {
  /// The anchor's name for a person (a headline, a file name); empty when it
  /// has none.
  String labelOf(String anchor);

  /// Whether [anchor] still names something.
  bool resolves(String anchor);

  /// Whether [position] still names a place inside [anchor]. An annotation
  /// whose position no longer resolves is shown as orphaned, never removed.
  bool resolvesPosition(String anchor, String position);

  /// The text at [position] of [anchor] — at [anchor] itself when
  /// [position] is null — for quoting and excerpts; empty when it has none.
  String textAt(String anchor, String? position);

  /// The position the user has selected inside [anchor], or null.
  String? selectedPosition(String anchor);

  /// Whether [anchor] takes anchor-level annotations only and offers no text
  /// to quote (Webwork's password sections).
  bool anchorLevelOnly(String anchor);

  /// Shows [anchor], at [position] when given.
  void jumpTo(String anchor, String? position);

  /// What [anchor] resolves to, for the host's own editors
  /// ([TomAnnotationTodoContext.subject]); null when nothing.
  Object? subjectOf(String anchor);
}

/// The host of one annotation panel.
abstract interface class TomAnnotationPanelHost {
  /// The store the anchor's annotations are in; null when the folder has no
  /// collaboration configured.
  TomAnnotationStore? get store;

  /// The host's answers about anchors.
  TomAnchorResolver get anchors;

  /// Who writes: an annotation's author and editor.
  String get author;

  /// The clock appointments are created and drawn in.
  CalendarClock get clock;

  /// The host's todo row and appointment editor.
  TomAnnotationEditorRegistry get editors;

  /// Records [edit] on the host's history, so undo reverses it in order with
  /// the host's own changes. A host with no history ignores it.
  void record(TomAnnotationEdit edit);

  /// [label] (the edit's: a string, or the host's text reference) was
  /// applied here but could not be delivered to the backend of [scope]: the
  /// host shows and logs it.
  void deliveryFailed(
    TomAnnotationScope scope, {
    required String anchor,
    required Object label,
    required Object error,
  });

  /// Something written changed the counts a host shows (an undelivered
  /// write, a delivered one).
  void refresh();
}

/// The host's sync loop, which a folder's collaboration file joins as a unit
/// and a folder with no container (GitHub Issues) as a retry member.
abstract interface class TomAnnotationSyncLoop {
  /// Adopts [unit]; answers its engine, or null when the loop did not adopt
  /// it (it is then disposed).
  TomSyncEngine? trackUnit(TomSyncUnit unit);

  /// Takes the unit at [locator] off the loop.
  Future<void> untrack(String locator);

  /// Adds [member] to the retry round; answers whether it joined.
  bool trackRetry(TomSyncRetry member);

  /// Takes the retry member [key] off the loop.
  void untrackRetry(String key);

  /// A retry member's queue changed.
  void retriesChanged();
}

/// Runs [action], which opens an encrypted file at [locator], inside the
/// host's key prompt; answers null when the user declined it.
typedef TomAnnotationKeyFlow =
    Future<T?> Function<T>(
      BuildContext context,
      String locator,
      Future<T> Function() action,
    );
