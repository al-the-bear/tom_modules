/// The fields of an item as the generic item view shows them (Webwork D2
/// §2.6): every flat key of [TomItem.fields] in one group of the object
/// model's order, each with the kind of editor its value takes.
library;

import 'package:tom_todo_model/tom_todo_model.dart';

/// The kind of editor a field takes.
enum TomItemFieldKind {
  /// The item's identity: shown, never edited.
  identity,

  /// One line of text.
  line,

  /// Several lines of text.
  text,

  /// A todo status.
  status,

  /// A priority, or none.
  priority,

  /// On or off.
  flag,

  /// A date, `yyyy-MM-dd`.
  date,

  /// A whole number.
  number,

  /// A list of one-line values, one per line.
  list,

  /// A structured value (a mapping or a list of mappings), edited as YAML.
  structured,

  /// Computed from other items, never written by the user: `blocking`.
  derived,
}

/// The four extensions and the workflow, as the view's groups name them.
enum TomItemFieldExtension {
  container(TomItemExtension.container),
  people(TomItemExtension.people),
  mail(TomItemExtension.mail),
  issue(null),
  workflow(TomItemExtension.workflow);

  const TomItemFieldExtension(this.model);

  /// The model's extension, null for the issue extension (held as the one
  /// key `issue`).
  final TomItemExtension? model;
}

/// One group of the view: its id (the text of its heading) and its flat
/// keys in order; an extension group names its extension.
class TomItemFieldGroup {
  const TomItemFieldGroup(this.id, this.keys, {this.extension});

  final String id;
  final List<String> keys;
  final TomItemFieldExtension? extension;
}

/// The groups in the object model's order (D1 §3, [TomItem.recordFields]):
/// identity, text, classification, planning, dependencies, people and
/// links, context, provenance, body, then the extensions. `item_types` is
/// not a field of a group: the view shows the types beside the identity.
const List<TomItemFieldGroup> tomItemFieldGroups = [
  TomItemFieldGroup('identity', ['id', 'ref']),
  TomItemFieldGroup('text', ['title', 'summary', 'description']),
  TomItemFieldGroup('classification', ['categories', 'tags']),
  TomItemFieldGroup('planning', [
    'status',
    'priority',
    'flag',
    'start',
    'due',
    'estimate',
    'reminders',
    'repeat',
    'next_repeat',
    'repeat_count',
    'remind',
    'next_remind',
    'remind_count',
    'completed_date',
    'completed_by',
  ]),
  TomItemFieldGroup('dependencies', [
    'dependencies',
    'blocked_by',
    'blocking',
    'blocked_until',
    'comprised_of',
  ]),
  TomItemFieldGroup('links', [
    'assignees',
    'memberships',
    'references',
    'related',
  ]),
  TomItemFieldGroup('context', ['source', 'notes']),
  TomItemFieldGroup('provenance', [
    'created',
    'updated',
    'author',
    'edited_by',
  ]),
  TomItemFieldGroup('body', ['body_type', 'body', 'presentation', 'template']),
  TomItemFieldGroup('container', [
    'children',
  ], extension: TomItemFieldExtension.container),
  TomItemFieldGroup('people', [
    'people',
  ], extension: TomItemFieldExtension.people),
  TomItemFieldGroup('mail', ['mail'], extension: TomItemFieldExtension.mail),
  TomItemFieldGroup('issue', ['issue'], extension: TomItemFieldExtension.issue),
  TomItemFieldGroup(
    'workflow',
    TomItemWorkflow.fields,
    extension: TomItemFieldExtension.workflow,
  ),
];

/// The editor [key] takes.
TomItemFieldKind tomItemFieldKind(String key) => switch (key) {
  'id' => TomItemFieldKind.identity,
  'blocking' => TomItemFieldKind.derived,
  'description' ||
  'notes' ||
  'work_analysis' ||
  'guidelines_text' ||
  'last_answer' ||
  'remind_prompt' => TomItemFieldKind.text,
  'status' => TomItemFieldKind.status,
  'priority' => TomItemFieldKind.priority,
  'flag' ||
  'template' ||
  'user_action' ||
  'claim_hold' ||
  'claim_free' => TomItemFieldKind.flag,
  'start' ||
  'due' ||
  'completed_date' ||
  'archived' ||
  'deleted' => TomItemFieldKind.date,
  'repeat_count' ||
  'remind_count' ||
  'review_round' ||
  'rework_round' => TomItemFieldKind.number,
  'categories' ||
  'tags' ||
  'dependencies' ||
  'blocked_by' ||
  'blocked_until' ||
  'comprised_of' ||
  'resources' => TomItemFieldKind.list,
  'reminders' ||
  'repeat' ||
  'remind' ||
  'assignees' ||
  'memberships' ||
  'references' ||
  'related' ||
  'body' ||
  'presentation' ||
  'children' ||
  'people' ||
  'mail' ||
  'issue' ||
  'decisions' ||
  'scope' ||
  'guidelines' ||
  'chat_variables' ||
  'phases' ||
  'generated' ||
  'filed_by' ||
  'on_done' ||
  'on_event' ||
  'processes' => TomItemFieldKind.structured,
  _ => TomItemFieldKind.line,
};

/// Where an item's home keeps it, for the reason a field it cannot hold is
/// disabled ("Not stored in todo files").
enum TomItemHomeKind {
  /// A Webwork document: every field.
  document,

  /// A `*.todo.yaml` file.
  todoFile,

  /// A folder's collaboration file (annotations).
  collaboration,

  /// GitHub Issues.
  issues,

  /// A mail store.
  mail,

  /// Any other store.
  other,
}

/// What the item's home store can hold and whether it can be written: the
/// store capability description the generic view is given (D2 §2.4).
class TomItemHomeCapabilities {
  const TomItemHomeCapabilities({
    required this.heldFields,
    this.kind = TomItemHomeKind.other,
    this.readOnly = false,
  });

  /// The capabilities of [store].
  TomItemHomeCapabilities.of(
    TomItemStore store, {
    TomItemHomeKind kind = TomItemHomeKind.other,
  }) : this(heldFields: store.heldFields, kind: kind, readOnly: store.readOnly);

  /// The fields the store can hold.
  final TomFieldSet heldFields;

  /// The kind of store, for the reasons.
  final TomItemHomeKind kind;

  /// True when the store refuses every write.
  final bool readOnly;

  /// Whether [key] can be stored.
  bool holds(String key) => heldFields.holds(key);
}
