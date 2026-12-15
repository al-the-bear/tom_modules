/// Opening and saving across storage tiers.
///
/// [TomLocationSteps] is "where is it?": the location picker over the
/// registered places and a folder on this computer, a GitHub repository or a
/// git repository on a server or on this computer, and each tier's dialog
/// that names a file or a place there. [TomStorageFlows] is open, save and
/// save as, each run through the access-token step and reported the same way
/// when the storage refuses it ([runTomStorageStep]).
///
/// Nothing here knows a format: an application names the kinds of file it
/// offers ([TomStorageFileKind]) and gives the callbacks that read and write
/// one.
///
/// Texts and authorization are read under the scope the dialogs are shown
/// in (`lib/resources/tom_storage_ui_en.json`, `tom_storage_ui_auth.json`).
///
/// License: BSD-3-Clause.
library;

export 'src/file_kind.dart';
export 'src/flows.dart';
export 'src/git_locations.dart';
export 'src/github_locations.dart';
export 'src/location_steps.dart';
export 'src/storage_step.dart';
export 'src/tiers.dart';
