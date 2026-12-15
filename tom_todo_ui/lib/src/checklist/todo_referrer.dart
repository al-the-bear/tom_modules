/// A place that names a todo — the reason deleting one asks first.
///
/// Another todo's `dependencies`, a board's pin: deleting the todo leaves
/// them in place, pointing at nothing, because rewriting them would make one
/// delete an edit of things nobody asked to change. The host finds them (it
/// knows what else exists); the checklist lists them in its confirmation.
library;

/// One place that names a todo (not to be confused with `TomTodoReference`,
/// a document or resource a todo itself points at).
class TomTodoReferrer {
  const TomTodoReferrer(this.description);

  /// What a person reads in the confirmation: which todo or board, and how.
  final String description;
}
