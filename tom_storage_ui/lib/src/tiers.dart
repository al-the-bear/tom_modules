/// The storage tiers and the location picker — "where do you keep this?".
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

/// The storage tiers a file can live in, as the location picker offers
/// them.
///
/// A host offers the ones it can reach: a desktop all four, a browser a
/// GitHub repository and a git repository on a server. [git] and [localGit]
/// are one storage backend and two rows here, because a place on a server
/// and a folder on this computer are chosen in different ways.
enum TomStorageTier {
  /// A folder on this computer.
  localFolder,

  /// A GitHub repository, through GitHub's API.
  gitHub,

  /// A git repository on a server, over smart HTTP — GitHub's included.
  git,

  /// A git repository in a folder on this computer.
  localGit;

  /// The tier [locator] belongs to.
  static TomStorageTier of(String locator) {
    if (locator.startsWith('github:')) return gitHub;
    if (locator.startsWith('git:file:')) return localGit;
    if (locator.startsWith('git:')) return git;
    return localFolder;
  }

  /// Whether the tier is reached over a network.
  bool get isRemote => this == gitHub || this == git;

  /// The icon a row of this tier carries.
  IconData get icon => switch (this) {
    localFolder => Icons.folder_outlined,
    gitHub => Icons.cloud_outlined,
    git => Icons.dns_outlined,
    localGit => Icons.account_tree_outlined,
  };
}

/// What the location picker answered — never confused with a dismissal,
/// which is null.
sealed class TomLocationPick {
  const TomLocationPick();
}

/// A registered location: start there.
final class TomPickedLocation extends TomLocationPick {
  final String locator;

  const TomPickedLocation(this.locator);

  TomStorageTier get tier => TomStorageTier.of(locator);
}

/// Somewhere not registered, in [tier]: the host's own way of choosing a
/// place there — a native dialog for a folder, a locator for a repository.
final class TomPickElsewhere extends TomLocationPick {
  final TomStorageTier tier;

  const TomPickElsewhere(this.tier);
}

/// The location picker over the registered [locations] — "where do you keep
/// this?".
///
/// The registered locations of every tier are **one list**; below them is
/// one row per tier in [tiers] for "somewhere else". So on a desktop that
/// reaches both a folder and a repository, the choice between them is made
/// here, once, rather than by a second question.
///
/// Null is the dismissal: the command stops, and Escape never opens a dialog
/// the user did not ask for.
///
/// [onForget] forgets a location — the host asks first and scrubs what the
/// device kept for it — and answers whether it was forgotten; the row goes
/// only on true. Forgetting touches **nothing stored at** the location, which
/// is why the row says "Forget" and not "Delete". [onChanged] runs after a
/// location was forgotten, for a host that lists the locations elsewhere.
///
/// Texts and grades are read under the scope this is called in.
Future<TomLocationPick?> showTomLocationPicker(
  BuildContext context, {
  required List<TomStorageLocation> locations,
  required Future<bool> Function(BuildContext context, String locator) onForget,
  required List<TomStorageTier> tiers,
  VoidCallback? onChanged,
}) {
  final scope = TomScope.current;
  return showModalBottomSheet<TomLocationPick>(
    context: context,
    builder: (context) => scope.runInScope(
      () => TomLocationPicker(
        locations: locations,
        onForget: (context, locator) async {
          final forgotten = await onForget(context, locator);
          if (forgotten) onChanged?.call();
          return forgotten;
        },
        tiers: tiers,
      ),
    ),
  );
}

/// The picker's sheet; see [showTomLocationPicker].
class TomLocationPicker extends TomStatefulWidget {
  final List<TomStorageLocation> locations;
  final Future<bool> Function(BuildContext context, String locator) onForget;
  final List<TomStorageTier> tiers;

  TomLocationPicker({
    super.key,
    required this.locations,
    required this.onForget,
    required this.tiers,
  });

  @override
  State<TomLocationPicker> createState() => _TomLocationPickerState();
}

class _TomLocationPickerState extends TomState<TomLocationPicker> {
  late List<TomStorageLocation> _locations = widget.locations;

  Future<void> _forget(String locator) async {
    // Dropped once the user has agreed and the scrub has run — not when a
    // settings write comes back, which on a build that persists nothing never
    // reports anything at all.
    final forgotten = await widget.onForget(context, locator);
    if (!mounted || !forgotten) return;
    setState(
      () => _locations = [
        for (final location in _locations)
          if (location.locator != locator) location,
      ],
    );
  }

  TomListTile _elsewhere(TomStorageTier tier) {
    final key = Key('tom-storage-elsewhere-${tier.name}');
    final leading = Icon(tier.icon);
    void pick() => Navigator.pop(context, TomPickElsewhere(tier));
    return switch (tier) {
      TomStorageTier.localFolder => TomListTile(
        key: key,
        tomId: 'picker.localFolderTile',
        leading: leading,
        onTap: pick,
      ),
      TomStorageTier.gitHub => TomListTile(
        key: key,
        tomId: 'picker.gitHubTile',
        leading: leading,
        onTap: pick,
      ),
      TomStorageTier.git => TomListTile(
        key: key,
        tomId: 'picker.gitTile',
        leading: leading,
        onTap: pick,
      ),
      TomStorageTier.localGit => TomListTile(
        key: key,
        tomId: 'picker.localGitTile',
        leading: leading,
        onTap: pick,
      ),
    };
  }

  @override
  Widget buildContent(BuildContext context) {
    final style = Theme.of(context).textTheme.titleSmall;
    return SafeArea(
      child: ListView(
        key: const Key('tom-storage-location-picker'),
        shrinkWrap: true,
        children: [
          if (_locations.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: TomText(tomId: 'picker.locationsText', style: style),
            ),
          for (final location in _locations)
            ListTile(
              key: Key('tom-storage-location-${location.locator}'),
              leading: Icon(TomStorageTier.of(location.locator).icon),
              title: Text(
                location.displayName.isEmpty
                    ? location.locator
                    : location.displayName,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(location.locator, overflow: TextOverflow.ellipsis),
              trailing: TomIconButton(
                key: Key('tom-storage-location-forget-${location.locator}'),
                tomId: 'picker.forgetIconButton',
                icon: const Icon(Icons.close),
                onPressed: () => _forget(location.locator),
              ),
              onTap: () =>
                  Navigator.pop(context, TomPickedLocation(location.locator)),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: _locations.isEmpty
                ? TomText(tomId: 'picker.whereText', style: style)
                : TomText(tomId: 'picker.elsewhereText', style: style),
          ),
          for (final tier in widget.tiers) _elsewhere(tier),
        ],
      ),
    );
  }
}
