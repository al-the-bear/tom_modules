# Changelog

## 0.1.1

- The token prompt a remote step raises is made in `tom_credentials_ui`'s root-level scope (`tomCredentialsUiScope`), where an application mounts that package's texts (webwork 05d_woneb8).

## 0.1.0

Taken out of Webwork (`tom_webwork_ui`), with the document forms left to the
application as kinds of file.

### Added

- **Kinds of file.** `TomStorageFileKind` (id, extension, label,
  description, content type, folder or file), `tomStorageSlug`,
  `tomStorageNameOf`.
- **Tiers and the location picker.** `TomStorageTier`, `TomLocationPick`
  with `TomPickedLocation` and `TomPickElsewhere`, `showTomLocationPicker`.
- **The tiers' dialogs and locations.** `showTomGitHubLocatorDialog`,
  `showTomGitHubPlaceDialog`, `tomGitHubPlaceLocation`,
  `tomGitHubFolderLocation`; `showTomGitLocatorDialog`,
  `showTomGitPlaceDialog`, `TomGitLocatorKind`, `tomGitPlaceLocation`,
  `tomGitFolderLocation`, `tomGitLocatorParts`, `tomGitRepositoryName`,
  `tomGitJoin`.
- **The location steps.** `TomLocationSteps` over `TomLocalPickers`.
- **The storage step and the flows.** `runTomStorageStep` with the
  access-token step, `TomStorageStep`, `TomStorageFailure`,
  `showTomStorageFailure`; `TomStorageFlows` (open, save, save as) with
  `TomStoragePrompts`, `TomSaveAsRequest`, `TomSaveAsOutcome`,
  `showTomSaveAsDialog`, `tomSaveAsRefusal`, `showTomSaveAsRefused`.
- **Texts and authorization** in `lib/resources/`.

### Fixed

- A new file inside a picked git folder lands in that folder; it landed at
  the repository's root.
