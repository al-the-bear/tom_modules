# Changelog

## 8.6.0

- **A group todo's `leases` and `ordered`** (the todo schema's keys of
  vscode_extension rmcfollow21; ai_runtime 04a_agkit18): `TomItemWorkflow.leases`
  (`whole-group` or `per-member`, `leasesValues`; any other value is refused)
  and `TomItemWorkflow.ordered` (a flag, written only when true), read,
  written after `claim_free` and kept on an edit; both in `TomItem.fields`.

## 8.5.0

- **An edit of a file whose `todos` is a flow list no longer corrupts it**
  (ai_runtime 04a_agkit17): `withItem`, `withoutTodo`, `withInsertedBlock`,
  `withMoved`, `blockOf` and `blockWith` write the list as a block list
  first (every entry a block mapping, its keys in their order; the other keys
  of the file and a comment after the list kept, comments inside the list
  dropped) and then apply the edit. Before, `withItem` dropped the `todos:` key
  and left text that does not parse, `blockWith` failed and an insert was
  refused. An edit that changes nothing leaves the file as it is; a flow list
  holding something other than mappings is refused
  (`TomTodoFileFormatException`).

## 8.4.0

- **A sibling's duplicate copies of an id are reconciled to one**
  (ai_runtime 04a_agkit15): archiving or deleting a todo removes every copy of
  its id the `-archived` / `-deleted` sibling holds (an older writer left
  some), and the moved todo takes the first copy's position.
- **The schema line of a new sibling** (`tomPlanTodoRelocation`) comes only
  from the source's leading comment lines (before its first YAML line) and is
  written as the sibling's first line; a `# yaml-language-server` comment
  further down is no header. `TomTodoFile.schemaRef` still names a schema
  comment anywhere in the file.
- **A text's trailing blank lines are kept**: a value ending in a blank line is
  written as a keep block (`|+`; the copy of tom_basics 3.8.1's
  `yaml_lines.dart`), and its blank lines stay with its todo when the block is
  moved or edited.
- **Removing the last todo leaves `todos: []`**, so the file still holds a
  list (a comment on the key line kept).

## 8.3.0

- **An edit keeps the inline comment of the key it rewrites** (ai_runtime
  04a_agkit11): `status: not-started   # waits` becomes `status: completed
  # waits`, blanks before the `#` kept, when the new value is still written on
  one line; a `#` inside a quoted value is no comment, and a value that becomes
  several lines (a block scalar) drops it.
- **`on_event`: one action written as a scalar stays a scalar**
  (`action: dependency_update`, which the schema allows beside a list):
  `TomTodoEvent.actionScalar`; two actions are written as a list.

## 8.2.0

- **Journal entries** (webwork 07_woneb8, D8 §11.4, D1 §7.9;
  `journal.dart`): an entry is a light item whose membership in a journal
  carries its entry date (`tomNewJournalEntry`, `tomFileInJournal`,
  `tomEntryDate`, per journal and editable); removing it from a journal
  removes one membership (`tomRemoveFromJournal`, and
  `tomRemoveJournalMemberships` for a deleted journal); a move across
  documents keeps its journals (`tomRebaseMemberships`); "Move to todo" is
  one way (`tomMoveEntryToTodo`: the `todo` type and `not-started` in place,
  `tomIsMigratedEntry`); a journal's entries newest or oldest first
  (`tomJournalEntries`), grouped by local day (`tomJournalDay`); journal
  references from the same or another document (`tomJournalRef`,
  `tomJournalNames`).

## 8.1.0

- **How items ring and repeat** (webwork 07_woneb6, D8 §11.2; the rules shared
  with the VS Code extension): `todo_reminders.dart`. `tomRingAt` answers what
  an item has due at a moment — its `due` at a default time passed in
  (`tomDefaultReminderTime`, 09:00), its `remind` schedule's `next_remind`,
  its `reminders` entries (`at`, or `before` relative to `due` and its `time`,
  not before `snoozed_until`, not once `acknowledged`) — as one `TomRing`;
  done, cancelled and `waiting-for-repeat` items ring nothing
  (`tomRingsAtAll`); `tomIsOverdue`. `tomRecordRing` writes what a ring
  records (`due_reminded`, `acknowledged`, the schedule advanced),
  `tomDismiss`, `tomSnooze` with `tomSnoozeMoment` (5 min, 1 h, tomorrow, a
  time). `tomComplete` applies a repetition (`next_repeat`, `repeat_count`,
  the due date and `at` entries moved by `tomMoveWithRepeat`, acknowledgement
  and snooze cleared, subtasks reopened; `count` and `until` end it as
  completed; a manual rule waits for `tomRepeatByHand`) and can complete the
  open subtasks (`tomOpenSubtasks`); `tomReturnWhenDue` releases a waiting
  item, its schedule starting again (`tomFirstRemind`); `tomSettleGroup`, a
  workspace group todo's own rule. `TomTodoRepeatSchedule.nextAfter` names a
  rule's next moment. `tomUpcomingRings` and `tomNearestRings` (the nearest 64
  for a platform that schedules that many). `tomFormatMoment`,
  `tomParseMoment`, `tomAcknowledgedStamp`, `tomReminderEntryMoment`.

## 8.0.1

- A finished group (completed or cancelled) may hold no members. A release
  phase todo whose work needed no member todo, or an emergency release todo
  that filed no release phase todos, ends `completed` without `comprised_of`,
  and the release tools write it so; such a record was refused with `is on a
  group only`. An open `group_kind` todo without members is still refused.

## 8.0.0

- **Breaking: `TomTodoScope.project` is removed.** A scope names its projects
  in one list, `scope.projects` (the packages the todo touches); the single
  `scope.project` is retired into it (the `_ai` format migration, format
  version 16, folded every one). `TomTodoScope.fromMap` refuses a `project`
  key as an unknown scope field, and `toMap` never writes it. Code that set
  or read `project` names the project in `projects` instead.

## 7.9.0

- **Unknown keys inside an item extension are kept** (webwork D1 §3.5).
  `TomItemPeople`, `TomItemMail` and `TomItemIssue` read a key they do not
  know into `unknownFields` instead of refusing it, copy it deeply with
  `copy()` / `copyWith`, count it in `isEmpty` and in value equality, and
  write it back after the known keys, sorted by code point — so a field a
  later minor adds survives an older writer. The nested mappings of the issue
  extension (`reporter`, `report`, `tests`, `mirror`, `migrated_from`) stay
  checked.

## 7.8.0

- **The `repeat` rule as an RFC 5545 RRULE.** `TomTodoRepeat.toRRule` writes
  every calendar rule form as its exact RRULE — `INTERVAL` from `every`,
  `COUNT`, `UNTIL` as a date (or that day's 23:59:59 floating when the rule
  has a time), a day 29–31 as `BYMONTHDAY=28,…,d;BYSETPOS=-1`, the last day as
  `BYMONTHDAY=-1`, the nth weekday as `BYDAY=2TU`, a working day as
  `BYDAY=MO,TU,WE,TH,FR;BYSETPOS=1` (or `-1`), the yearly forms with `BYMONTH`
  — and null for `after` and `manual`, which repeat from completion.
  `TomTodoRepeat.fromRRule` reads exactly those shapes (parts in any order,
  `WKST=MO` allowed) and gives null for any other.
- **`key=value` pairs.** `toPairs` / `fromPairs` write and read a rule as its
  schema keys in order (`rule=after;every=2;unit=weeks`), the form an
  iCalendar extension property carries a rule without an RRULE in.

## 7.7.0

- **The todo schema's `generated`, `review_round`, `rework_round` and
  `migrated_from`** are fields of the workflow extension
  (`TomItemWorkflow.generated`, `reviewRound`, `reworkRound`,
  `migratedFrom`) and of `TomItem.fields`, in the schema's places: a wrapper
  group a process item filed, a review todo's and a rework todo's round
  (from 1), the run state file the `_ai` format migration took the todo from.
  A file holding them reads them as fields rather than unknown keys and is
  written back byte for byte; a round below 1 or not a whole number is
  refused. `_bin/check_todo_model.py` finds the model and the schema agree.

## 7.6.0

- **`recordFields` and `baseFields` deprecated.** They name the grouped
  record layout Webwork documents once used; no store writes it since
  Webwork stores items in the flat form (7.5.0). They are removed in the next
  major release; use `TomItem.fields`. `planningFields` and
  `dependencyFields` stay: they name real field sets.

## 7.5.0

- **`status` of an item that is no todo.** The flat form writes no
  `status` for an item whose stored types hold no `todo` and whose status
  is `none`, and an absent `status` reads as `none` on such an item (still
  `not-started` on a todo). Webwork documents store their items in this form
  (webwork 05a_woneb15), most of them no todos. No workspace todo file has
  `item_types`, so none reads differently.

## 7.4.0

- **`filed_by.item`.** `TomTodoFiledBy.item`: the queue item whose turn filed
  the todo, so a resend of that item can list what it filed already. The todo
  schema has the same key.

## 7.3.0

- **The item index.** `TomItemIndex`: one `TomItemIndexEntry` per item of
  every loaded store, under `tom_query`'s `TomIndex` contract (`entries`,
  `valueOf`, `properties`, `query`), computed types answered from the
  application's `contextOf`; `follow` converges it from the stores'
  `watch`, `changes` reports it. A new dependency on `tom_query`.
- **The in-memory item store.** `TomInMemoryItemStore`: any items, their
  containers, `heldFields` narrowable, read-only refusing every write.

## 7.2.0

- **The change-set group.** `TomTodoGroupKind.changeSet` (`group_kind:
  change_set`): a release's change set while the release is planned or in
  work, with `release` and `product`; `check()` refuses one without them. It
  is a member of its product's candidates group until the release is
  released. The todo schema has the same value.

A new value of `TomTodoGroupKind`: an exhaustive `switch` over it adds the
case.

## 7.1.0

- **The dependency change item.** The stored item type `dependency-change`
  (`TomItemType.dependencyChange`): an entry of the dependency changes of a
  release's `PRM`. Only it may carry a dependency change id, `DEP-<n>`
  (`tomDependencyChangeIdPattern`, `tomIsDependencyChangeId`); `check()`
  refuses the id on any other item. The todo schema 1.1 has the same rule.
- **Change items name the `PRM`'s item id.** `tomChangeItemPattern` reads
  `<product>@<version>#<change item id>` and accepts any list-item id
  (`CHI-ITEM-<n>` in the `PRM`); the item it names is the `PRM`'s check.

A new value of `TomItemType`: an exhaustive `switch` over it adds the case.

## 7.0.0

The release model: products, releases, processes on todos, reference
entries, the issue item, the status `failed` and the resource notation.

**Breaking for Dart code, not for files.** No key changes its meaning and
every file written for 6.x reads unchanged. The new enum values
(`TomTodoStatus.failed`, `TomItemType.issue`, `TomTodoFileFamily.issues`)
make an exhaustive `switch` over those enums incomplete, so a consumer adds
their cases when it moves to `^7.0.0`. Readers refuse unknown keys: every
consumer moves to 7.0.0 before any writer writes a new key.

New keys, all optional (`TomItemWorkflow` unless named otherwise; in the flat
form after the keys they belong with, `TomItem.fields`):

- `ref` (`TomItem.ref`): a **reference entry** — exactly `id` and
  `ref: <quest>/<id>`, standing for the todo of that id in another quest
  (the record); its id is the record's.
- `processes` (`TomTodoProcess`, `TomTodoProcessMove`): the processes started
  on the todo, the only place their state is kept — `process`, `owner`,
  `run`, `position` (the process stack), `variables` (its run parameters),
  `status` (a state-only process's flow status) and `history` (`{status or
  position, at, by}`, newest last, capped at the flow facet's `historyLimit`,
  default 10); unique by process and owner.
- `on_event` (`TomTodoEvent`): events besides the completion — `when` a core
  status change, a flow status change or a member added; `action` takes
  `on_done`'s actions and `dependency_update`.
- `product`: the product the todo belongs to, a product id of the quest's
  `quest.yaml`.
- `group_kind` (`TomTodoGroupKind`): `release` (the release todo, with
  `release` and `product`; one per release, a member of no group),
  `release_phase` (a member of exactly one release todo, with
  `release_phase`) or `candidates` (the product's candidates group, with
  `product`).
- `release`: `<product>@<version>`, on a release todo.
- `release_phase`: the phase id a release phase todo serves.
- `work_type`: the process that runs a group when it is queued, or `none`.
- `change_item`: `<product>@<version>#CI-<n>`, the change item a todo is.
- `spec` (`TomTodoSpec`): the link into the specifications (`provider`,
  `form`, `interface`, `neededBy`, `changeItems`, `generated`; other keys
  kept).
- `phases`: a group's phases, each a non-empty list of member ids; every
  member in exactly one, a dependency only on earlier phases.
- `revisioning_mode` (`TomTodoRevisioningMode`): `main`,
  `releasebranch-strict` or `releasebranch-free`.
- `review` (`TomTodoReview`): `review`, `no_review` or `default`.
- `work_analysis`: how the todo is done (Markdown).
- `origin_correlation_id`, `internal_correlation_id`: the issue links of a
  todo raised from an issue.
- `remind_target`, `remind_prompt`: a reminder also delivered as a prompt to
  that quest and run.
- `guidelines_text`: a Markdown guideline sent after the aspect guidelines;
  directly after `guidelines`.
- `on_done.finished_prompt` (`TomTodoOnDone.finishedPrompt`): queued in the
  same quest and run directly after the todo; after `instructions`.
- `issue` (`TomItemIssue`): the issue item's extension — `severity`,
  `reporter`, `report`, `labels`, `context`, `expected`, `root_cause`,
  `resolution`, `duplicate_of`, `candidate`, `change_items`, `tests`,
  `mirror`, `migrated_from`; with the stored type `issue`
  (`TomItemType.issue`, `TomTodoItemTypes.issue`), the issue id
  (`tomIssueIdPattern`, accepted only on an issue) and the file family
  `TomTodoFileFamily.issues` (`issues<sibling>.[<product>.]<quest>.todo.yaml`,
  `TomTodoFileName.product`).

Also:

- `TomTodoStatus.failed`: open, needs attention, not terminal
  (`isOpen`, `needsAttention`, `isTerminal`).
- `check()` refuses what one item can break of the release rules;
  `TomTodoResolver` (over a `TomTodoSource`) resolves pointers and rename
  stubs, expands nested groups, answers the derived release membership and
  checks the rules across todos (`refMissing`, `refDeleted`, `refStale`,
  `refToRef`, `refCycle`, the release, phase and pointer rules).
- The resource notation `TomTodoResource` (`git://`, `git-release://`,
  `named://`; normal form, `fromRemote`, `overlaps`), older forms mapped never
  narrower, short forms refused; `TomItemWorkflow.resourceWarnings()` and
  `normaliseResources()`.
- The flat field set has 86 fields.
- Webwork's item format specification (D1 §3.5.6) follows through Webwork's
  update todo (webwork/13f_cex1_alas-update-todos-collab-tools); until then
  model and specification differ in exactly these keys.

## 6.1.0

The profile a todo is done with and the chat variables it sets.

- `TomItemWorkflow.profile`: an Anthropic profile id (`profile:` in the
  file). A queue walk, a TODO or GROUP item and the todo panel's Send /
  Queue run the todo with it, before the queue item's profile and the run's
  default.
- `TomItemWorkflow.chatVariables` (`TomTodoChatVariables`): chat variables
  set in the todo's run while it runs, `chat_variables: {values: {name:
  value}, restore: false}` in the file; `restore` (the default, then not
  written) puts each back when the todo's iteration ends.
- Both are written after `guidelines`, before `derived_from`; the flat field
  set has 66 fields.
- Refused: a profile with a space at either end or a line break; a variable
  name that is empty, has a space at either end, a `.` or a line break; a
  value with a line break; an unknown key under `chat_variables`.
- Additive: files written before read unchanged.

## 6.0.0

Several guideline choices per aspect (the extension's aspect guidelines).

- `TomItemWorkflow.guidelines` is `Map<String, List<String>>`: an aspect to
  its choices. The choices replace those of the levels below; when every
  entry starts with `TomItemWorkflow.addGuidelinePrefix` (`+`) they are added
  to them; `['remove']` sends nothing for the aspect.
- In the file a single choice stays a string (`night: on`, `js_ts: +react`),
  several are a list (`js_ts: [vscode_extension, react]`, `dart: [+flutter]`);
  both read into the list form, and one entry is written back as a string.
  Files written before read unchanged.
- Refused: a list mixing `+` and plain entries, `remove` beside a choice, an
  empty `+`, non-string entries.
- Breaking for code that reads or sets `guidelines` as `Map<String, String>`.

## 5.0.0

What follows a completed todo (`on_done`): two actions, and its quest and run
name where the instructions go.

- `TomTodoOnDoneAction` has `unblock` and `notify` only. `unblock` sets the
  targets free when the todo is completed (a group todo to `group`, any other
  to `not-started`, `decision-needed` with an open decision) without looking
  at their other conditions; `notify` sends the done notification to the
  quest and run in `filed_by` instead of the run that queued the todo.
- `queue` and `none` are gone (`TomTodoOnDoneAction.retiredWires`). A todo
  file that still carries them reads them as nothing, and they are not
  written back.
- `TomTodoOnDone.effectiveActions` is gone: an absent `action` is no action.
- `TomTodoOnDone.quest` / `run` name where `instructions` are sent (unset:
  the todo's own quest and the run it is completed in); `todos` name each
  target with its quest, `<quest>/<id>` for a todo of another quest.
- Breaking for code that names `queue`, `none` or `effectiveActions`; files
  read as before.
- `TomTodoDecision.toMap` leaves out an empty `decision_needed` (the schema
  requires only `summary`), so a decision recorded without its question
  reads back as written.

## 4.2.0

The role a todo runs in and the guideline aspects it chooses.

- `TomItemWorkflow.role`: the role the todo runs in, a folder name under
  `_ai/roles/` (`[A-Za-z0-9][A-Za-z0-9_-]*`). A queued prompt for the todo
  runs as this role, before its queue item's role, the queuing process
  step's role and the chat variable `role`.
- `TomItemWorkflow.guidelines`: the guideline aspects the todo chooses, an
  aspect section (a folder name under `_ai/aspect_guidelines/`) mapped to an
  option's short name, or to `remove` (`TomItemWorkflow.removeGuideline`:
  nothing for that section, whatever a higher level chose). A section the
  todo does not choose has no entry and inherits; an empty map is not
  written. `check` refuses a section or option that cannot be a folder or
  file name.
- Both are workflow fields, written after `bundle_id` in the flat todo-file
  form, which now has 64 keys.
- A 4.1 reader refuses a todo carrying either field (an unknown key),
  leaving the rest of its file readable: move every reader's lock to 4.2.0.

## 4.1.0

The reminder schedule: a todo can keep reminding while it is open.

- `TomItem.remind` (`TomTodoRepeat`): the rule an open item rings by — the
  `repeat` rule forms but `manual` (refused by `check`) — independent of
  `repeat`; `nextRemind` (the next moment, `yyyy-MM-ddTHH:MM` with `Z` or an
  offset, absent once the rule has ended) and `remindCount` (the reminders
  sent). Planning fields (D1 §3.5.1), written after `repeat_count` in the flat
  todo-file form, which now has 62 keys.

## 4.0.0

The item model: `TomItem`, one record for whatever can have a status, a
reminder or a repetition (Webwork D1 §3, D2 §2.1).

- `TomItem` with the base fields every item has — the 3.x todo fields and
  `itemTypes`, `summary`, `categories`, `flag`, `start`, `reminders`
  (`TomItemReminder`), `assignees` (`TomItemAddress`), `memberships`
  (`TomItemMembership`), `links` (`TomItemLinks`: `external`, the 3.x
  `references`, and `related`), `source`, `editedBy`, `bodyType`, `body`,
  `presentation`, `template` — and the extensions `container`
  (`TomItemContainer`: `TomItemSlot` and `TomItemInline` children), `people`
  (`TomItemPeople`), `mail` (`TomItemMail`) and `workflow`
  (`TomItemWorkflow`: the quest tooling's fields). `copyWith`, value
  equality, and a field list per group (`recordFields`, `baseFields`,
  `planningFields`, `dependencyFields`, each extension's `fields`).
- The item types (`TomItemType`): `todo` and `reminder` stored in
  `itemTypes` (`addType`, `removeType`, `hasStoredType`); `journalEntry`,
  `mindmapNode` and `email` computed by `types([TomItemTypeContext])` from
  the memberships, the home and the mail extension, and refused by
  `addType`.
- `TomTodoStatus.none` (`none`): an item currently not treated as a todo. It
  is neither done nor a group, and the decision rule leaves it alone.
- The flat todo-file form grows to 59 keys (`TomItem.fields`); every field
  that is set is written, nothing empty is. An item without `item_types` is
  a `todo`; a computed type found in a file is ignored, an unknown one kept.
- `created` and `updated` keep their time of day: a value without one is
  still written `YYYY-MM-DD`, any other as a UTC timestamp, and both forms
  are read. `recordCreation` and `changeStatus` still record the day.
- The stores (Webwork D2 §2.4): `TomItemStore` (`read`, `readAll`, `write`,
  `delete`, `watch`, `heldFields`, `readOnly`) with `TomItemHome`,
  `TomStoredItem`, `TomItemChange`, and the refusals
  `TomFieldsNotHeldException` and `TomStoreReadOnlyException`; `TomFieldSet`
  and `TomItemExtension`. `TomTodoFileStore` over a `TomTodoFileText`
  (`TomMemoryTodoFileText`), holding every field; `TomInMemoryMailStore` for
  tests. `TomItemIndexEntry`, the item index's entry. `TomItemMove`: a move
  between stores that names the fields lost and runs only once exactly those
  are confirmed, the id kept.
- `TomTodoFile`: `TomTodoFileEntry.item`, `TomTodoFile.items`, `withItem`.
  When an item changes, the keys it holds with an empty value (`null`,
  `[]`, `""`) are dropped with the change; an unchanged item is never
  rewritten.

Breaking:

- A new status value: an exhaustive `switch` over `TomTodoStatus` needs a
  `none` case, and a 3.x reader refuses an item with `status: none` or one of
  the new keys (an unknown value / key), leaving the rest of its file
  readable. The workspace's todo files carry none of them.
- The workflow fields live in `TomItem.workflow`; reading one of the 3.x
  forwarders (`todo.decisions`, …) on an item without workflow fields still
  answers the empty value.

Upgrading from 3.x — every 3.x name is kept, deprecated, and names its
replacement, so code compiles and the analyzer lists what to change:

| 3.x | 4.0 |
| --- | --- |
| `TomTodo` | `TomItem` |
| `TomTodo(title: …)`, `todo.title` | `TomItem(headline: …)`, `item.headline` |
| `references:`, `todo.references` | `links: TomItemLinks(external: …)`, `item.links.external` |
| `decisions`, `userAction`, `scope`, `executionRole`, `qaRole`, `orchestrationRole`, `bundleId`, `derivedFrom`, `feedbackSource`, `filedBy`, `onDone`, `lastAnswer`, `resources`, `claimHold`, `claimFree`, `dueReminded`, `archived`, `deleted` | the same names on `item.workflow` (`TomItemWorkflow`) |
| `TomTodoFileEntry.todo` | `TomTodoFileEntry.item` |
| `TomTodoFile.todos`, `withTodo` | `TomTodoFile.items`, `withItem` |

The deprecated names go once the workspace's packages have moved.

## 3.1.0

- `TomTodo.dueReminded` (`due_reminded`, optional): when the one reminder for
  `due` was sent, `yyyy-MM-ddTHH:MM` with `Z` or an offset, kept verbatim. The
  VS Code extension writes it so the reminder goes out once across windows and
  hosts. Setting `due` to another date clears it, so the new date gets its own
  reminder.
- A 3.0 reader refuses a todo carrying the new field (an unknown key), leaving
  the rest of its file readable: move every reader's lock to 3.1.0.

## 3.0.0

- Todo groups. `TomTodoStatus.group` (`group`): a todo that is a group of
  todos, not work itself; `TomTodo.isGroup`. Its members are
  `TomTodo.comprisedOf` (`comprised_of`): todo ids in the same quest or
  `<quest>/<todo>` from another, as `blocked_by` names its blockers. A
  member's groups (`part_of`) are derived by the VS Code extension and never
  stored, so they are no field here. The extension completes a group once
  every member is completed or cancelled and sets it back to `group` when a
  member is reopened; a `<prefix>*` queue walk passes it. A group is neither
  in the done group (`isDone` is false) nor open work.
- Breaking: the new enum value fails an exhaustive `switch` over
  `TomTodoStatus` until it gains a case, and a 2.x reader refuses a todo with
  the new status or field (an unknown value / key), leaving the rest of its
  file readable. Upgrade every package that reads todo files.

## 2.2.0

- The agent-collaboration fields of the workspace todo schema, all optional:
  - `TomTodo.onDone` (`on_done`, `TomTodoOnDone`): what happens when the todo
    is completed — `quest`, `run`, `todos`, `action` (a list of
    `TomTodoOnDoneAction` `unblock` / `notify` / `queue` / `none`; absent
    means `[none]`, `effectiveActions`), `instructions`, `notify_prompt`,
    `report_to`;
  - `TomTodo.filedBy` (`filed_by`, `TomTodoFiledBy`): the `quest`, `run`,
    `session` and `todo` it was filed from, and `at` (`yyyy-MM-ddTHH:MM` with
    `Z` or an offset, kept verbatim);
  - `TomTodo.resources` (`resources`): the resources it claims; null when
    absent, and an empty list (`resources: []`, claims nothing) is kept;
  - `TomTodo.claimHold` / `TomTodo.claimFree` (`claim_hold` / `claim_free`):
    booleans, written only when true.

  `on_done` and `filed_by` are closed like the schema's objects: an unknown
  key, an unknown action or a malformed `at` is a format error.
- Fixed: a todo file writes a boolean or a number plain (`user_action: true`,
  `repeat_count: 2`); they were quoted and did not read back (the copy of
  tom_basics 3.3.1's `yaml_lines.dart`). The test that holds the copy equal to
  tom_basics' file now finds it in the workspace; it skipped everywhere.

## 2.1.0

- Todo groups may start with a number (`001_cleanup1_akki-x`). `tomTodoGroupOf`
  answers a todo id's group and number: a leading number is part of the
  group's name and only sorts the groups (`001_cleanup`, number 1); after it,
  the prefix runs to the first digit, and that digit run is the number
  (`ccparity_b_panels-7_akds-x` → `ccparity_b_panels-`, 7; `csm2r1` → `csm`,
  2), so every id that starts with a letter keeps its group and number. An id
  without a number after its prefix is in no group (prefix `''`).
- `tomTodoIdPattern` / `tomIsTodoId`: the id rule, now allowing a leading
  digit (at least one letter somewhere). It is the workspace todo schema's
  `id.pattern`, held equal by `_bin/check_todo_model.py`.

## 2.0.0

- Repeated todos. `TomTodoStatus.waitingForRepeat` (`waiting-for-repeat`): a
  repeated todo that was done and waits for its next repetition — an open
  status, not in the done group. `TomTodo.repeat` (`TomTodoRepeat`, the
  schema's `repeat` map: `rule` manual / after / daily / weekly / monthly /
  yearly, `every`, `unit`, `weekdays`, `day` (1–31 or `last`), `nth` (1–5 or
  `last`) with `weekday`, `working_day` (first / last), `month`, `time`,
  `until`, `count`; validated on read and construction), `TomTodo.nextRepeat`
  (`next_repeat`, the moment it is due again, `yyyy-MM-ddTHH:MM` with `Z` or an
  offset, kept verbatim) and `TomTodo.repeatCount` (`repeat_count`). The model
  holds the rule; computing the next moment is the VS Code extension's
  repeated-todo controller.
- Breaking: the new enum value fails an exhaustive `switch` over
  `TomTodoStatus` until it gains a case, and a 1.x reader refuses a todo with
  the new status or fields (an unknown value / key). Upgrade every package that
  reads todo files.

## 1.3.0

- `TomTodo.lastAnswer` — the schema's new `last_answer` field: the final
  answer (Markdown) of the prompt-queue run that executed and completed the
  todo, so the result can be read from the todo. Only the last run's answer is
  kept; the VS Code extension writes it when a `<prefix>*` walk's todo is
  completed and removes it when the todo is archived. Written only when set. An
  older reader (1.2.x and earlier) refuses a todo carrying the field as an
  unknown key and reports it, leaving the rest of its file readable: upgrade
  every package that reads todo files.

## 1.2.0

- `TomTodo.blocking` — the schema's new `blocking` field, the reverse of
  `blocked_by`: the live todos whose `blocked_by` names this one (a bare id in
  the same quest, `<quest>/<todo>` from another), so the relation can be read
  from either end. It is derived: the VS Code extension's todo writers keep it
  in step after every write and `validate_todo_corpus.py` reports a pair that
  does not match. This model reads and writes it as it stands; a writer on it
  that changes `blocked_by` leaves `blocking` to the extension's sync. An older
  reader (1.1.x and earlier) refuses a todo carrying the field as an unknown
  key and reports it, leaving the rest of its file readable: upgrade every
  package that reads todo files.

## 1.1.0

- `TomTodo.userAction` — the schema's new `user_action` field: the todo is the
  user's to do (looking at something, answering, deciding by hand), so an
  agent only prepares and reports and a `<prefix>*` queue walk passes it by.
  Written as `user_action: true` only when set; a value that is not a boolean
  is a format error. An older reader (1.0.x) refuses a todo carrying the field
  as an unknown key and reports it, leaving the rest of its file readable:
  upgrade every package that reads todo files before marking todos.

## 1.0.1

- No longer depends on `tom_basics`. The YAML line writers the codec uses
  (`yaml_lines.dart`, from `tom_basics` 3.3.0) are carried as a private copy,
  so the model fits a dependency graph that takes `tom_basics` by path as well
  as one that takes it from pub.dev. A test in the package holds the copy to
  the original while both are in one workspace. Once `tom_basics` is taken from
  pub.dev throughout, the copy goes and the dependency returns.

## 1.0.0

- First release. The shared todo model and the `*.todo.yaml` codec, moved out
  of Worktracker (`tom_worktracker_core`, where they were the `todo.dart`
  entry point) so that every application that reads or writes a todo — the VS
  Code scripting API, Webwork, Forge and Worktracker itself — uses one model:
  - `TomTodo` with `TomTodoStatus`, `TomTodoPriority`, `TomTodoScope`,
    `TomTodoDecision` and `TomTodoReference`: the workspace todo schema's field
    set, including `due`, `estimate`, `blocked_until`, `archived` / `deleted`
    and the orchestration fields.
  - `TomTodoFile`: parses a todo file and edits it as splices into its own text
    (`withTodo`, `withInserted`, `withoutTodo`, `withMoved`, `withFileKey`), so
    every byte an edit does not touch stays as it was; an item the model
    refuses is kept and reported, never rewritten.
  - The file names (`TomTodoFileName`: the `-archived` / `-deleted` siblings),
    the date-coded ids, relocation between files, and the decisions journal.
