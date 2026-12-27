# Tom Todo Model

The item model of the Tom workspace and the codec for its `*.todo.yaml`
files: one record for whatever can have a status, a reminder or a repetition
— a workspace todo, a reminder, a journal entry, a mindmap node, an email, a
document section.

- **`TomItem`** — one item. Its **base fields** are the same for every item:
  `id`, the stored `itemTypes`, `headline`, `summary`, `description`
  (Markdown: CommonMark with the GitHub extensions), `ref` (a reference
  entry: see below), `categories`, `tags`,
  the todo fields (`status`, `priority`, `flag`, `start`, `due`, `estimate`,
  `reminders`, `repeat`, `nextRepeat`, `repeatCount`, `remind`,
  `nextRemind`, `remindCount`, `completedDate`, `completedBy`), the
  dependency fields (`dependencies`, `blockedBy`, `blocking`,
  `blockedUntil`, `comprisedOf`), `assignees`, `memberships`,
  `links` (`external`, the todo schema's `references`, and `related`),
  `source`, `notes`, `created`, `updated`, `author`, `editedBy`, and the body
  (`bodyType`, a MIME type; `body`; `presentation`; `template`). The five
  **extensions** are optional facets, present only when used:
  `container` (`children`: reference slots and inline items), `people`
  (`from`, `to`, `cc`, `bcc`), `mail` (an item with it is an email),
  `issue` (`TomItemIssue`, the issue item's fields) and
  `workflow` (the quest tooling's fields: `decisions`, `userAction`, `scope`,
  the roles, `role`, `guidelines`, `guidelinesText`, `profile`,
  `chatVariables` (`TomTodoChatVariables`: values and `restore`), the release
  model's keys (see below), `generated` (a wrapper group a process item
  filed), `reviewRound` / `reworkRound` (a review or rework todo's round),
  `filedBy`, `onDone`, `onEvent`, `migratedFrom` (the run state file the
  `_ai` format migration took the todo from), `processes`,
  `lastAnswer`, `resources`, `claimHold`,
  `claimFree`, `dueReminded`, `archived`, `deleted`). `TomItem.fields` is
  the flat form's every key, in order; `planningFields` and
  `dependencyFields` name the todo and dependency field sets, and each
  extension's `fields` its own. (`recordFields` and `baseFields`, the grouped
  layout no store writes, are deprecated and go in the next major release.)
  - **Status.** Every item has one: a todo status (`not-started`,
    `in-progress`, `blocked`, `decision-needed`, `failed`,
    `waiting-for-repeat`, `completed`, `cancelled`), `group` (a todo group,
    not work itself), or `none` — an item currently not treated as a todo,
    which stays out of the todo and reminder handling until it gets a todo
    status. `TomTodoStatus.isOpen`, `needsAttention` and `isTerminal` group
    them. In the flat form an absent `status` is `not-started` on a todo and
    `none` on an item whose `item_types` holds no `todo`, which writes none.
  - **Item types.** `todo`, `reminder`, `issue` and `dependency-change` are stored (`itemTypes`);
    `journal-entry`, `mindmap-node` and `email` are computed by
    `types([TomItemTypeContext])` from the item's memberships, its home and
    its mail extension, and cannot be set (`addType` refuses them).
  - **Dates.** `due`, `start` and `completedDate` are date-only; `created`
    and `updated` keep their time of day (a value without one is a date).
    `estimate` is a verbatim ISO-8601 duration.
  - The item is mutable, with `copy()`, `copyWith(...)` and value equality.
- **The flat form** — `TomItem.toMap` / `fromMap` and `TomItem.fields`: the
  item as a todo file holds it — `title` for the headline, `references` and
  `related` for the links, the planning, dependency and workflow fields as
  top-level keys, `children`, `people` and `mail` as mappings. Every field
  that is set is written, nothing empty is; an item without `item_types` is
  a `todo`. `fromMap` is the wire boundary: it refuses a value the schema
  does not allow, with the reason. The workspace `todo.schema.json` has
  exactly these properties.
- **`TomTodoFile`** — parses a todo file and edits it **as splices into its
  own text**: changing one item rewrites only the keys that changed, so the
  rest of the file — other items, comments between and around them, key
  order, block scalars, keys this model does not know — stays byte for byte.
  (A key that is rewritten is written fresh, together with any comment on its
  line.) When an item changes, the keys it holds with an empty value
  (`null`, `[]`) go with the change. An item the model refuses is listed with
  its reason and is never rewritten. Every todo file of the workspace reads
  and writes back unchanged (`test/workspace_round_trip_test.dart`).
- **The stores** — every item has one home, a store and the container in
  it, and every store answers `TomItemStore`: `read` (the item with its
  `TomItemHome`), `readAll`, `write` (refused, nothing written, when the item
  holds a field outside the store's `heldFields` — `TomFieldsNotHeldException`
  naming them — or the store is `readOnly`), `delete` and `watch`
  (`TomItemChange`: added, changed, removed, by id). `TomFieldSet` declares
  what a store holds (`all`, `base`, `withExtensions`, `lacking`).
  - `TomTodoFileStore` — a `*.todo.yaml` file over `TomTodoFile`: every
    field held, every edit a splice, the text read again before each edit
    so a change made outside is taken in and reported, never written over;
    the file's text comes through `TomTodoFileText` (the application binds
    the file; `TomMemoryTodoFileText` holds it in memory).
  - `TomInMemoryItemStore` — items in memory with their container, holding
    every field unless narrowed (`heldFields`): tests, a scratch store, an
    application that persists the items itself.
  - `TomInMemoryMailStore` — emails in memory (the base fields, `mail`,
    `people`), for tests: nothing here reads real mail.
  - `TomItemIndex` — the item index (D2 §6a) under `tom_query`'s
    `TomIndex` contract: one entry per item of every loaded store
    (`TomItemIndex.load(stores, contextOf:)`, the application answering each
    item's computed-type context), in store order, its owner the home
    container and its origin the store; `valueOf` answers the facets as
    `tom_query`'s predicates test them (dates as `DateTime`, `type` the item
    types), so `query` takes a board's or a smart list's condition as it
    stands; `follow` keeps it current from every store's `watch`, re-reading
    the item a change names, and `changes` says when it moved.
  - `TomItemIndexEntry` — what the item index gathers per item: id, store,
    home, types, headline, description, the todo fields, tags, dependencies,
    memberships; `valueOf(facet)` in wire form.
  - `TomItemMove` — moves an item between stores, id kept: `lostFields`
    names what the target cannot hold, `run` refuses until exactly those are
    confirmed, and refuses an item with a body for a store without one.
- **File names, ids, relocation, decisions** — `TomTodoFileName` (a todo
  file's family — a quest's `todos`, a session's `session-todo`, a quest's
  or a product's `issues` — and its `-archived` and `-deleted` siblings),
  the date-coded ids
  (`<base>_<date code>-<what>`), the id rule (`tomTodoIdPattern`,
  `tomIsTodoId`) and an id's group and number (`tomTodoGroupOf`: a leading
  number names the group and sorts it, `001_cleanup1` is todo 1 of
  `001_cleanup`), moving a todo between files, and the decisions journal an
  archived todo's decisions are copied into.
- **The 3.x names** — `TomTodo` is a deprecated alias of `TomItem`, and the
  3.x members are kept deprecated, each naming what replaces it (`title` →
  `headline`, `references` → `links.external`, the workflow fields →
  `workflow`, `TomTodoFileEntry.todo` → `item`, `TomTodoFile.todos` →
  `items`, `withTodo` → `withItem`). See the CHANGELOG for the upgrade.

It depends on `tom_query` (the index contract) and reaches no `dart:io` and no Flutter: it works on the text of a
file, and reading and writing the file is the application's. A browser build
can use it.

## Journal entries

A journal entry is a light item filed in a journal by a membership whose
order key is its entry date (webwork D8 §11.4): `tomNewJournalEntry` makes
one, `tomFileInJournal` files an item (again: a new date), `tomEntryDate`
reads the date per journal, `tomJournalEntries` lists a journal's entries
newest first, `tomJournalDay` names the day they are grouped under.
Removing an entry from a journal removes one membership
(`tomRemoveFromJournal`); a deleted journal's memberships go with
`tomRemoveJournalMemberships`. Memberships travel with the item, so a moved
entry keeps its journals; across documents `tomRebaseMemberships` rewrites
same-document references. **Move to todo** (`tomMoveEntryToTodo`) gives the
item the `todo` type and `not-started` in place and is one way: no journal
rule takes the type away (`tomIsMigratedEntry`).

## How items ring and repeat

`todo_reminders.dart` holds the reminder and repetition rules every item
follows, whatever its types (Webwork D8 §11.2; the same rules as the VS Code
extension's): `tomRingAt` answers what an item has due at a moment — its
`due` at a default time the application passes in, its `remind` schedule, its
`reminders` entries — as one `TomRing`; `tomRecordRing`, `tomSnooze` and
`tomDismiss` are the edits a ring and its actions make; `tomComplete` applies
a repetition (`next_repeat`, `repeat_count`, the due date and reminders
moved, subtasks reopened) and `tomReturnWhenDue` brings a waiting item back;
`tomNearestRings` gives the nearest moments for a platform that schedules a
bounded number of notifications. Times are the device's local time.

## The release model

The keys products, releases and processes need, all optional. In the flat
form they stand after the keys they belong with (`TomItem.fields` has the
order); in the model they are `TomItemWorkflow` fields.

| Key | Model | On | Holds |
| --- | --- | --- | --- |
| `work_analysis` | `workAnalysis` | any todo | **how** the todo is done (Markdown); the description says what, the notes how it went |
| `product` | `product` | any todo | a product id of the todo's quest (`tomProductIdPattern`); no default |
| `release` | `release` | a release todo | `<product>@<version>` (`tomReleasePattern`) |
| `release_phase` | `releasePhase` | a release phase todo | the phase id it serves |
| `change_item` | `changeItem` | a todo planned into a release | `<product>@<version>#<change item id>`, the id of its entry in the release's `PRM` change set (`CHI-ITEM-<n>`; `tomChangeItemPattern` accepts any list-item id) |
| `phases` | `phases` | a group | a list of non-empty lists of member ids |
| `group_kind` | `groupKind` (`TomTodoGroupKind`) | a group | `release`, `release_phase`, `candidates` or `change_set`; none for an ordinary group |
| `work_type` | `workType` | a group | the process that runs it when queued, or `none` |
| `remind_target`, `remind_prompt` | `remindTarget`, `remindPrompt` | a todo with a reminder | the reminder also delivered as a prompt to that quest and run |
| `spec` | `spec` (`TomTodoSpec`) | any todo | the link into the specifications: `provider`, `form` (`change`, `candidate`, `negotiation`, `fork`, `product`), `interface`, `neededBy` (`changeItems`, `features`, `stages`, `byContract`, `byImplementation`), `changeItems`, `generated` (`todo`, `flow`, `flowStatus`, `status`); other keys kept as written |
| `origin_correlation_id`, `internal_correlation_id` | `originCorrelationId`, `internalCorrelationId` | a todo from an issue | the issue links |
| `guidelines_text` | `guidelinesText` | any todo | a Markdown guideline sent after the aspect guidelines; directly after `guidelines` |
| `revisioning_mode` | `revisioningMode` (`TomTodoRevisioningMode`) | a group or todo | `main`, `releasebranch-strict` or `releasebranch-free` |
| `review` | `review` (`TomTodoReview`) | a group or todo | `review`, `no_review` or `default` |
| `on_event` | `onEvent` (`TomTodoEvent`) | any todo | `[{when, flow?, from?, to?, action, quest?, run?, instructions?}]`: `when` is `status`, `flow` or `member_added`; `action` takes `unblock`, `notify` and `dependency_update`. `on_done` stays the completion event |
| `processes` | `processes` (`TomTodoProcess`) | any todo | `[{process, owner?, run?, position?, variables?, status?, history?}]`: the processes started on the todo, the only place their state is kept; `history` is `[{status or position, at, by}]`, newest last, capped by `addMove` at the flow facet's `historyLimit` (`defaultHistoryLimit` 10) |
| `on_done.finished_prompt` | `TomTodoOnDone.finishedPrompt` | todos and groups | always queued in the same quest and run directly after the todo; after `instructions` |

`scope.projects` lists the packages a todo works on by their full project
name (buildkit's `name`); `resources` what it claims **in addition** to them.
A group's membership of a release is derived (`TomTodoResolver.releasesOf`),
never stored. The flow facet's `reopen` and `historyLimit` belong to the
process definitions, not to this model.

**The status `failed`.** A todo whose work did not succeed, typically set by
a process's end. It is open and needs attention (a walk stops at it as at
`decision-needed`), is not terminal, and is replanned to `not-started` or
`cancelled`.

**Reference entries.** An entry with exactly `id` and `ref: <quest>/<id>`
stands for the todo of that id in another quest (the record):

```yaml
- id: 01b_rel4_alek-tenant-export-api
  ref: tom_uam/01b_rel4_alek-tenant-export-api
```

Its id equals the record's; it has no other field (`check()` refuses one,
naming the record). `TomItem.isPointer` tells it; `toMap` writes the two keys.

**The issue item.** An item of the stored type `issue`, kept in a quest's
`issues<sibling>.<quest>.todo.yaml` or a product's
`issues<sibling>.<product>.<quest>.todo.yaml`, with the extension `issue:`
(`TomItemIssue`): `severity` (`critical`, `high`, `normal`, `low`; `normal`
when absent), `reporter` (`login` or `name`), `report` (`repo`, `number`,
`url`), `labels`, `context`, `expected`, `root_cause`, `resolution`,
`duplicate_of`, `candidate` (`<quest>/<id>`), `change_items`, `tests`
(`[{project, module, ids, scanned, spec_sections}]`), `mirror` (`status`,
`at`) and `migrated_from` (`repo`, `number`, `ids`). Only an issue may carry
an issue id, `<KEY>-<date code><two letters>[<letter>]`
(`tomIssueIdPattern`).

**The dependency change item.** An item of the stored type
`dependency-change` is an entry of the dependency changes of a release's
`PRM` (tom_specs_model, schema `dependency-change`), never an entry of a todo
file: its specification fields are under `spec`. Only it may carry a
dependency change id, `DEP-<n>` (`tomDependencyChangeIdPattern`,
`tomIsDependencyChangeId`).

**What `check()` refuses on one item:**

- a `group_kind` on a todo that is no group; a release todo without
  `release` or `product`; a release phase todo without `release_phase`; a
  candidates group without `product`; a change-set group without `release`
  or `product`;
- `phases` on a todo that is no group, or not listing every member of
  `comprised_of` exactly once;
- a reference entry with another field, or whose id is not the record's;
- two `processes` entries with the same process and owner;
- a `release`, `change_item` or `product` outside its pattern;
- an issue id on an item that is no issue, and the issue item's own rules
  (severity, reporter, report number, `<owner>/<repo>`, candidate, change
  items, a test's project id, timestamps).

**The resolver.** `TomTodoResolver` reads the todo files directly through a
`TomTodoSource` (`TomTodoMemorySource` holds texts in memory), live files
first, then the `-archived` and `-deleted` siblings:

- `resolve(quest, id)`: a reference entry to its record, a rename stub (a
  cancelled `<old>: renamed to <new>` entry in a `-deleted` file) to the new
  id. Findings: `refMissing`, `refDeleted`, `refStale`, `refToRef`;
- `members(quest, id)`: a group's members from the record's `comprised_of`,
  recursively, any member a pointer or a group; a chain leading back is
  `refCycle`, naming it;
- `releasesOf(quest, id)`: the release todos a todo belongs to — a member of
  a release todo, or of one of its release phase todos;
- `check()`: the rules across todos — the pointers above, `refCycle`, a
  release todo in a group (`releaseInGroup`), two release todos of one
  release (`releaseDuplicate`), a release phase todo not in exactly one
  release todo or also in another group (`releasePhaseMembership`), a group
  in two releases (`groupInTwoReleases`), a dependency on a member of the
  same or a later phase (`phaseDependency`), and entries the model refuses
  (`invalidEntry`).

## The resource notation

A todo's `resources` (what it claims in addition to its packages) and the
leases name resources as `<type>://<server>[:<port>]/<type-specific part>`
(`TomTodoResource`):

| Form | Stands for |
| --- | --- |
| `git://<server>/<owner>/<repository>` | a whole repository |
| `git://<server>/<owner>/<repository>#<path>` | a folder (the path ends in `/`) or a file in it; plain paths, no globs |
| `git://<server>/<owner>/<repository>@<branch>[#<path>]` | the same on a branch of its own |
| `git-release://<server>/<owner>/<repository>/releases/<tag>[/<asset>]` | a release, or one asset of it |
| `named://<name>` | anything else, e.g. `named://release/tom_uam@1.1`, `named://pub.dev/tom_core` |

- **Normal form** (`format`, `normalise`): the server in lower case, no
  default port (22, 80, 443, 9418), owner and repository as the remote names
  them, without `.git`. `fromRemote` takes a clone's remote (SSH, scp-like
  or HTTPS) with an optional branch and path.
- **Older forms** are read and mapped never narrower (`isLegacy`,
  `legacy`): `<owner>/<repository>[#<glob>]` and `github/…` to
  `git://github.com/…`, `ai:<glob>` into the `_ai` repository
  (`tom_agent_state`), `infra:<name>` to `named://infra/<name>`; a glob
  becomes the folder it lies in (the whole repository when it starts in the
  first segment). `TomTodoResourceLegacy` sets where they map to.
- **Refused** (`TomTodoResourceException` with its `code`): short forms (a
  bare repository name, a server without owner and repository, an empty
  name), globs, paths that are absolute or have empty, `.` or `..` segments,
  and other types.
- **In a todo:** `check()` accepts every `resources` entry, so a file
  written before still reads; `TomItemWorkflow.resourceWarnings()` names
  the older and the refused ones, and a writer calls
  `normaliseResources()` to write the notation.
- **Overlap** (`overlaps`): different types never conflict. Two `git`
  resources conflict in the same repository when one path is a prefix of the
  other by whole segments (no path: the whole repository); a resource with
  `@<branch>` conflicts only with the same branch, or with a whole-repository
  claim without a branch. Release assets and names follow the same prefix
  rule.

The extension's `src/utils/todoResource.ts` is the TypeScript twin; both
pass the example list `test/fixtures/resource_examples.yaml`.

## Example

```dart
import 'package:tom_todo_model/tom_todo_model.dart';

void main() {
  final file = TomTodoFile.parse('''
quest: garden
todos:
  # the beds
  - id: gx1_ajka-plant
    title: Plant the beds
    status: not-started   # first
''');
  final entry = file.entryFor('gx1_ajka-plant')!;
  final done = entry.item!.copy()
    ..changeStatus(TomTodoStatus.completed, on: DateTime(2026, 10, 21));
  // Only the edited keys are rewritten; `# the beds` and the other items stay.
  print(file.withItem(entry.index, done));
}
```

See `example/tom_todo_model_example.dart` for a runnable version.

## Where it is used

The VS Code extension's scripting API (`tom_vscode_scripting_api`), Webwork,
Forge and Worktracker read and write items through this one model; Webwork's
document section is a `TomItem` with its part. The schema the flat form
follows is the workspace's `todo.schema.json`.

## Releasing

A release changes the format every todo file is read with, so it is published
consumer-first:

1. **The model.** The version bump, the CHANGELOG entry naming every new key,
   `dart analyze` and `dart test` green, then `dart pub publish`.
2. **The consumers.** Every reader moves to the new release before any writer
   writes a new key.
3. **The schema.** When the release changes the shape of a todo, the workspace
   todo schema (`todo.schema.json`, kept with the workspace's AI state) changes
   with it, and the
   release publishes it into `tom_binaries`: its `$id` is set to the raw URL of
   the new version (a new minor for an additive change, a new major for a
   breaking one), then, in a clone of `tom_binaries`,
   `python3 schemas/publish_schema.py --id todo --version <major>.<minor>
   --source <the _ai clone>/schemas/yaml/todo.schema.json`, pushed with
   `tom_push_binaries`. The rules are in `tom_binaries`'s `schemas/README.md`.

## License

BSD 3-Clause. See [LICENSE](LICENSE).
