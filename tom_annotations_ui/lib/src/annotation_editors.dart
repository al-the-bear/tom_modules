/// The editors the annotation panel borrows from its host: a todo row and an
/// appointment editor, so a host keeps one todo form and one appointment form
/// for its own items and for annotations alike.
library;

import 'package:flutter/widgets.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

/// What the panel hands the host's todo row for one anchored todo.
class TomAnnotationTodoContext {
  /// The todo, as the annotation holds it.
  final TomItem todo;

  /// Whether the row may change it.
  final bool readOnly;

  /// Called with the edited todo; the panel writes it as one reversible edit.
  final void Function(TomItem edited) onChanged;

  /// The anchor the todo is kept under.
  final String anchor;

  /// What the host resolves [anchor] to (the anchor resolver's `subjectOf`), for
  /// a row that offers related items — null when the host gives nothing.
  final Object? subject;

  /// Who is editing, as a todo records it.
  final String? author;

  const TomAnnotationTodoContext({
    required this.todo,
    required this.readOnly,
    required this.onChanged,
    required this.anchor,
    this.subject,
    this.author,
  });
}

/// Builds the host's row for an anchored todo.
typedef TomAnnotationTodoBuilder =
    Widget Function(BuildContext context, TomAnnotationTodoContext data);

/// Opens the host's appointment editor on [initial]; answers the edited
/// appointment, or null when the user cancelled.
typedef TomAnnotationAppointmentEditor =
    Future<CalendarAppointment?> Function(
      BuildContext context,
      CalendarAppointment initial,
    );

/// The host's editors, filled by its composition root. A slot left empty
/// shows a todo as its title and offers no appointment editing.
class TomAnnotationEditorRegistry {
  TomAnnotationTodoBuilder? todoBuilder;
  TomAnnotationAppointmentEditor? appointmentEditor;

  TomAnnotationEditorRegistry({this.todoBuilder, this.appointmentEditor});
}

