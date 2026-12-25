/// "Where is it?" — the location picker and, after it, each storage tier's
/// own way of naming a file or a place.
///
/// Written once for every host. A host supplies only what it alone can do:
/// reach the file system ([TomLocalPickers]), and refuse a repository it
/// cannot reach ([TomLocationSteps.remoteProblem]).
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomScope;
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/tom_core_storage.dart';

import 'file_kind.dart';
import 'git_locations.dart';
import 'github_locations.dart';
import 'tiers.dart';

/// A host's file system, as the location steps need it. Null in a build
/// with none (a browser).
class TomLocalPickers {
  const TomLocalPickers({
    required this.directory,
    required this.containerFile,
    this.saveFile,
    required this.folderLocation,
    required this.parentFolder,
  });

  /// A folder, through the platform's directory dialog; null when cancelled.
  final Future<String?> Function({String? initialDirectory}) directory;

  /// A file to open; null when cancelled.
  final Future<String?> Function({String? initialDirectory}) containerFile;

  /// Where to write a new file; null when cancelled.
  ///
  /// Null for a host that creates no files, which then never calls
  /// [TomLocationSteps.newWithin] for a file on this computer.
  final Future<String?> Function({
    required String suggestedName,
    String? initialDirectory,
  })?
  saveFile;

  /// A folder as a location, named by its own name.
  final TomStorageLocation Function(String folder) folderLocation;

  /// The folder a local file sits in.
  final String Function(String path) parentFolder;
}

/// The location picker and the tier steps behind it, for one host and the
/// kinds of file it offers.
///
/// Texts and grades are read under [scope] — by default the module's name
/// under the scope it is constructed in, where an application mounts it.
class TomLocationSteps {
  TomLocationSteps({
    required this.tiers,
    required this.kinds,
    this.local,
    this.remoteProblem,
    this.note,
    TomScope? scope,
  }) : scope =
           scope ??
           TomScope.withScope('tom_storage_ui', () => TomScope.current),
       assert(
         local != null ||
             (!tiers.contains(TomStorageTier.localFolder) &&
                 !tiers.contains(TomStorageTier.localGit)),
         'a tier on this computer needs the host\'s file system',
       );

  /// The tiers the host reaches, in the order the picker lists them.
  final List<TomStorageTier> tiers;

  /// The kinds of file offered.
  final List<TomStorageFileKind> kinds;

  /// The host's file system; null when it has none.
  final TomLocalPickers? local;

  /// Why a git repository on a server cannot be reached from this host, or
  /// null — a browser cannot reach a server that sends no CORS headers.
  final String? Function(Uri repository)? remoteProblem;

  /// The host's one line about what it can carry, shown in each dialog.
  final String? note;

  /// The scope the dialogs read their texts and grades under.
  final TomScope scope;

  /// The picker over [locations], with one "somewhere else" row per tier.
  Future<TomLocationPick?> pick(
    BuildContext context, {
    required List<TomStorageLocation> locations,
    required Future<bool> Function(BuildContext context, String locator)
    onForget,
    VoidCallback? onChanged,
  }) => scope.runInScope(
    () => showTomLocationPicker(
      context,
      locations: locations,
      onForget: onForget,
      tiers: tiers,
      onChanged: onChanged,
    ),
  );

  /// The file to open inside [pick]: the tier's dialog, starting at the
  /// picked place. [title] is what the dialogs are called.
  Future<String?> openWithin(
    BuildContext context,
    TomLocationPick pick, {
    String? title,
  }) async {
    final (tier, start) = _tierAndStart(pick);
    switch (tier) {
      case TomStorageTier.gitHub:
        return scope.runInScope(
          () => showTomGitHubLocatorDialog(
            context,
            title: title,
            initial: start == null ? 'github:' : '$start/',
            kinds: kinds,
            note: note,
          ),
        );
      case TomStorageTier.git:
        return scope.runInScope(
          () => showTomGitLocatorDialog(
            context,
            title: title,
            initial: start ?? '',
            kinds: kinds,
            remoteProblem: remoteProblem,
            note: note,
          ),
        );
      case TomStorageTier.localGit:
        final repository = await _localRepository(start);
        if (repository == null || !context.mounted) return null;
        return scope.runInScope(
          () => showTomGitLocatorDialog(
            context,
            title: title,
            initial: repository,
            fixedRepository: true,
            kinds: kinds,
            note: note,
          ),
        );
      case TomStorageTier.localFolder:
        final local = this.local!;
        // A file first; then a directory, where a kind is one (a bundle).
        final file = await local.containerFile(initialDirectory: start);
        if (file != null) return file;
        if (!kinds.any((kind) => kind.isDirectory)) return null;
        return local.directory(initialDirectory: start);
    }
  }

  /// Where a new [kind] file called [title] goes inside [pick], with its
  /// name and the kind's extension filled in. [dialogTitle] is what the
  /// dialogs are called.
  Future<String?> newWithin(
    BuildContext context,
    TomLocationPick pick, {
    required TomStorageFileKind kind,
    required String title,
    String? dialogTitle,
  }) async {
    final (tier, start) = _tierAndStart(pick);
    final name = '${tomStorageSlug(title)}${kind.extension}';
    switch (tier) {
      case TomStorageTier.gitHub:
        return scope.runInScope(
          () => showTomGitHubLocatorDialog(
            context,
            title: dialogTitle,
            initial: '${start ?? 'github:owner/repo'}/$name',
            kinds: kinds,
            note: note,
          ),
        );
      case TomStorageTier.git:
        return scope.runInScope(
          () => showTomGitLocatorDialog(
            context,
            title: dialogTitle,
            initial: tomGitJoin(start ?? '${TomGitLocator.scheme}::', name),
            kinds: kinds,
            remoteProblem: remoteProblem,
            note: note,
          ),
        );
      case TomStorageTier.localGit:
        final repository = await _localRepository(start);
        if (repository == null || !context.mounted) return null;
        return scope.runInScope(
          () => showTomGitLocatorDialog(
            context,
            title: dialogTitle,
            initial: tomGitJoin(repository, name),
            fixedRepository: true,
            kinds: kinds,
            note: note,
          ),
        );
      case TomStorageTier.localFolder:
        final local = this.local!;
        if (kind.isDirectory) {
          final dir = await local.directory(initialDirectory: start);
          return dir == null ? null : '$dir/$name';
        }
        final saveFile = local.saveFile;
        if (saveFile == null) {
          throw StateError('This host creates no files on this computer');
        }
        return saveFile(suggestedName: name, initialDirectory: start);
    }
  }

  /// A host's Add of a location: the picker without the registered places
  /// (one already registered is not one to add), then the tier's way of
  /// naming a place. With one tier there is no picker in front of it.
  Future<TomStorageLocation?> place(
    BuildContext context, {
    required Future<bool> Function(BuildContext context, String locator)
    onForget,
  }) async {
    final TomStorageTier tier;
    if (tiers.length == 1) {
      tier = tiers.single;
    } else {
      final pick = await this.pick(
        context,
        locations: const [],
        onForget: onForget,
      );
      if (pick is! TomPickElsewhere || !context.mounted) return null;
      tier = pick.tier;
    }
    switch (tier) {
      case TomStorageTier.gitHub:
        return scope.runInScope(
          () => showTomGitHubPlaceDialog(context, kinds: kinds, note: note),
        );
      case TomStorageTier.git:
        return scope.runInScope(
          () => showTomGitPlaceDialog(
            context,
            kinds: kinds,
            remoteProblem: remoteProblem,
            note: note,
          ),
        );
      case TomStorageTier.localGit:
        final repository = await _localRepository(null);
        if (repository == null || !context.mounted) return null;
        return scope.runInScope(
          () => showTomGitPlaceDialog(
            context,
            initial: repository,
            fixedRepository: true,
            kinds: kinds,
            note: note,
          ),
        );
      case TomStorageTier.localFolder:
        final local = this.local!;
        final folder = await local.directory();
        return folder == null ? null : local.folderLocation(folder);
    }
  }

  /// The location [locator]'s file registers: the folder it sits in, in its
  /// tier's terms. Null when there is none to register.
  TomStorageLocation? folderOf(String locator) =>
      switch (TomStorageTier.of(locator)) {
        TomStorageTier.gitHub => tomGitHubFolderLocation(locator),
        TomStorageTier.git ||
        TomStorageTier.localGit => tomGitFolderLocation(locator),
        TomStorageTier.localFolder => switch (local) {
          final local? => local.folderLocation(local.parentFolder(locator)),
          null => null,
        },
      };

  /// The repository in a folder on this computer: the picked place itself,
  /// or the folder the directory dialog answers, as a `git:file:` prefix.
  Future<String?> _localRepository(String? start) async {
    if (start != null) return start;
    final folder = await local!.directory();
    if (folder == null) return null;
    return '${TomGitLocator.scheme}${Uri.directory(folder)}::';
  }

  static (TomStorageTier, String?) _tierAndStart(TomLocationPick pick) =>
      switch (pick) {
        TomPickedLocation(:final locator) => (
          TomStorageTier.of(locator),
          locator,
        ),
        TomPickElsewhere(:final tier) => (tier, null),
      };
}
