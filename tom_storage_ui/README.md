# tom_storage_ui

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> This package is BSD-3-Clause licensed.

Opening and saving across the storage tiers of
[`tom_core_storage`](../../core/tom_core_storage/): a folder on this
computer, a GitHub repository, a git repository on a server or in a folder on
this computer. The location picker, the dialogs that name a file or a place
in each tier, and the open, save and save-as flows with the access-token step
and the report of a refused step. Nothing here knows a format: an
application names the kinds of file it offers and gives the callbacks that
read and write one.

## Overview

- **Kinds of file** (`TomStorageFileKind`): an id, an extension, a label and
  a line on what choosing the kind means, a content type, and whether a file
  of the kind is a folder (a bundle). `TomStorageFileKind.of` finds a
  locator's kind (the longest extension it ends in); every check that a
  locator names a file is made against the kinds. `tomStorageSlug` turns a
  title into a file name, `tomStorageNameOf` a locator into the name it goes
  by.
- **The location picker** (`showTomLocationPicker`): the registered places
  (`TomStorageLocation`) of every tier as one list, then one "somewhere else"
  row per `TomStorageTier` the host reaches. It answers a sealed
  `TomLocationPick` — `TomPickedLocation` (start there), `TomPickElsewhere`
  (choose a place in that tier) — or null for a dismissal, which a caller
  never takes for "somewhere else". Forgetting a row runs the host's
  `onForget` and touches nothing stored at the place.
- **The tiers' dialogs.** The GitHub locator dialog
  (`github:owner/repo[@branch]/path`) and the git dialog, which asks for the
  repository, the branch and the path and builds
  `git:<repository>[#<branch>]::<path>` — both validated by the backend's own
  locator parser, so they accept exactly what the backend accepts — and
  their place variants for adding a location, which refuse a file. The
  locations a file or a place registers: `tomGitHubFolderLocation`,
  `tomGitHubPlaceLocation`, `tomGitFolderLocation`, `tomGitPlaceLocation`.
- **The location steps** (`TomLocationSteps`): for one host, the picker and
  after it each tier's way of naming a file to open (`openWithin`), a new
  file of a kind (`newWithin`, its name and extension filled in) or a place
  (`place`), and the folder a file registers (`folderOf`). A host supplies
  only what it alone can do: its file system (`TomLocalPickers`) and a
  refusal of a repository it cannot reach (`remoteProblem`).
- **The storage step** (`runTomStorageStep`): an action run inside the
  access-token step (`tom_credentials_ui`'s `withTomTokenFlow`: a missing or
  refused token is asked for, kept through the host's `TomTokenKeeper`, and
  the action runs again) and the host's own prompts around it
  (`TomStoragePrompts` — a key for an encrypted file). A refusal is a dialog
  with the host's sentence and the locator (`TomStorageFailure`, logged from
  the same notice), and "Try again" only where trying again can end
  differently.
- **The flows** (`TomStorageFlows`): `open` (where, then the application's
  `read`), `save` (the application's `write` to the place a file has) and
  `saveAs` — the dialog with the copy's name and kind and the host's details
  for the chosen kind, the place, the refusals (`tomSaveAsRefusal`: the same
  place, no kind offered, a file already open there), the host's `prepare`
  and the `write`.

## Texts and authorization

Texts and elements are in `lib/resources/tom_storage_ui_en.json` and
`tom_storage_ui_auth.json`. A top-level function reads them under the scope it
is called in; `TomLocationSteps` and `TomStorageFlows` take a scope, by default
the module's name under the scope they are constructed in, where an
application mounts the module. Save as is tagged `edit`, the remote tiers'
rows and the GitHub dialogs `external`; the token entry is
`tom_credentials_ui`'s.

## Usage

```dart
const text = TomStorageFileKind(
  id: 'text',
  extension: '.txt',
  label: 'Plain text (.txt)',
  contentType: 'text/plain',
);

final steps = TomLocationSteps(
  tiers: const [TomStorageTier.gitHub, TomStorageTier.git],
  kinds: const [text],
);
final flows = TomStorageFlows(
  kinds: const [text],
  tokens: keeper,
  failure: (error, {required locator, required step}) => TomStorageFailure(
    notice: noticeFor(error, locator),
    retryable: error is TomUnreachableException,
  ),
);

final opened = await flows.open<String>(
  context,
  pickLocator: (context) async {
    final pick = await steps.pick(
      context,
      locations: registered,
      onForget: forget,
    );
    return pick == null ? null : steps.openWithin(context, pick);
  },
  read: (locator) async => utf8.decode(await storage.readBytes(locator)),
);
```

## License

BSD-3-Clause; see [LICENSE](LICENSE).
