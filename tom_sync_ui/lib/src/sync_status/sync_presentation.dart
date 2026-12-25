/// How a sync state reads to a person.
///
/// A pure value, computed by a pure function, separate from the widget that
/// shows it. Every line here is a claim the user will act on — "offline",
/// "3 pending changes", "2 conflicts" — and a claim that can be wrong should be
/// testable without pumping a frame.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_core_sync/tom_core_sync.dart';

/// How much a state wants from the user, which is what the colour encodes.
enum TomSyncTone {
  /// Nothing to do.
  idle,

  /// Something is moving on its own.
  working,

  /// Not converged, and it will not converge unaided.
  attention,

  /// Needs a person.
  problem,
}

/// One unreachable storage location and the work waiting for it, as a rollup
/// names it.
class TomOfflineLocation {
  /// The location as the user knows it, e.g. `owner/repo`.
  final String label;

  /// Commits queued for it.
  final int pendingCount;

  const TomOfflineLocation({required this.label, required this.pendingCount});
}

/// Everything the presentation needs to know about one scope — one unit, one
/// storage location, or a workspace — already reduced to counts.
class TomSyncSummary {
  /// What the scope is called in a tooltip: "This document", "3 documents".
  final String scope;

  final TomSyncState state;
  final bool offline;

  /// Commits journaled and awaiting delivery.
  final int pendingCount;

  final int conflictCount;

  /// Containers the configured keys do not open.
  final int keyRequiredCount;

  /// Units whose offline work this device could not queue.
  final int unqueuedCount;

  final DateTime? rateLimitedUntil;
  final TomRateLimitKind? rateLimitKind;
  final DateTime? lastSyncedAt;

  /// The in-flight commit, when exactly one unit is uploading.
  final TomCommitProgress? commitProgress;

  /// How many units are uploading.
  final int uploadingCount;

  /// The unreachable locations of a rollup; two or more are named one by one.
  final List<TomOfflineLocation> offlineLocations;

  /// For a rollup, how many units have unsynced changes; null for one unit.
  final int? unsyncedCount;

  /// What a unit is called, singular and plural: "document", "documents";
  /// null: the package's own words.
  final String? noun;
  final String? nounPlural;

  /// The application's name, for the one line that asks the user to keep it
  /// open; null: the package's own words ("the application").
  final String? applicationName;

  const TomSyncSummary({
    required this.scope,
    required this.state,
    this.offline = false,
    this.pendingCount = 0,
    this.conflictCount = 0,
    this.keyRequiredCount = 0,
    this.unqueuedCount = 0,
    this.rateLimitedUntil,
    this.rateLimitKind,
    this.lastSyncedAt,
    this.commitProgress,
    this.uploadingCount = 0,
    this.offlineLocations = const [],
    this.unsyncedCount,
    this.noun,
    this.nounPlural,
    this.applicationName,
  });

  /// The summary of one unit's [status].
  factory TomSyncSummary.ofStatus(
    TomSyncStatus status, {
    required String scope,
    String? noun,
    String? nounPlural,
    String? applicationName,
  }) => TomSyncSummary(
    scope: scope,
    state: status.state,
    offline: status.offline,
    pendingCount: status.pendingCount,
    conflictCount: status.conflicts.length,
    keyRequiredCount: status.needsKey ? 1 : 0,
    unqueuedCount: status.isUnqueued ? 1 : 0,
    rateLimitedUntil: status.rateLimitedUntil,
    rateLimitKind: status.rateLimitKind,
    lastSyncedAt: status.lastSyncedAt,
    commitProgress: status.commitProgress,
    uploadingCount: status.commitProgress == null ? 0 : 1,
    noun: noun,
    nounPlural: nounPlural,
    applicationName: applicationName,
  );

  /// "1 document", "3 documents", read through [texts] (by default under
  /// the scope the call runs in).
  String count(int n, {TomTexts? texts}) {
    final t = texts ?? TomTexts(TomScope.current);
    return t.count(
      'status.unitsMessage',
      n,
      params: {'noun': _noun(t), 'nounPlural': _nounPlural(t)},
    );
  }

  /// What a unit is called, the package's own words where the host gave
  /// none.
  String _noun(TomTexts texts) => noun ?? texts.text('status.nounText.label');

  String _nounPlural(TomTexts texts) =>
      nounPlural ?? texts.text('status.nounPluralText.label');
}

/// The icon, label and tooltip for one sync state.
class TomSyncPresentation {
  final IconData icon;

  /// The short form for a status line.
  final String label;

  /// The long form, with the detail the short form had to drop.
  final String tooltip;

  final TomSyncTone tone;

  /// Whether activating the indicator should open the conflict review.
  final bool opensMergeView;

  /// Whether activating the indicator should open the key prompt.
  ///
  /// Mutually exclusive with [opensMergeView] by construction — the branch
  /// order picks exactly one.
  final bool opensKeyPrompt;

  /// How far the in-flight commit has got, in `[0, 1]`, or null when nothing
  /// is on the wire. Rendered as a ring in place of [icon].
  final double? progress;

  const TomSyncPresentation({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.tone,
    this.opensMergeView = false,
    this.opensKeyPrompt = false,
    this.progress,
  });

  /// The one mapping, for every scope.
  ///
  /// The order of the branches is the design. A key-blocked container comes
  /// first because it is the only state in which the loop has stopped, so
  /// every other claim would be stale. Work that exists only in the open
  /// window comes next, then a conflict — the remaining state that will not
  /// resolve itself. An upload in flight and a running cycle come before
  /// `offline`, whose flag on a running cycle is the previous cycle's verdict.
  /// `offline` precedes a rate limit: for one unit they cannot co-occur, and
  /// across a rollup an outage is something the user can act on and a wait is
  /// not.
  ///
  /// The words are the package's texts, read through [texts] — by default
  /// under the scope the call runs in, which is where the application mounts
  /// the package (the workspace guideline `i18n.md`). Counts take their plural
  /// forms there, and a time is passed as a time and formatted by the text.
  factory TomSyncPresentation.of(TomSyncSummary s, {TomTexts? texts}) {
    final t = texts ?? TomTexts(TomScope.current);
    final since = s.lastSyncedAt == null
        ? t.text('status.neverSyncedText.label')
        : t.text(
            'status.lastSyncedText.label',
            params: {'at': s.lastSyncedAt!.toLocal()},
          );
    final pending = t.count('status.pendingMessage', s.pendingCount);
    String units(int n) => s.count(n, texts: t);

    if (s.keyRequiredCount > 0) {
      return TomSyncPresentation(
        icon: Icons.key_off_outlined,
        label: t.count('status.keyRequiredMessage', s.keyRequiredCount),
        tooltip: t.count(
          'status.keyRequiredTooltipMessage',
          s.keyRequiredCount,
          params: {'scope': s.scope},
        ),
        tone: TomSyncTone.problem,
        opensKeyPrompt: true,
      );
    }

    if (s.unqueuedCount > 0) {
      return TomSyncPresentation(
        icon: Icons.save_as_outlined,
        label: t.text('status.unqueuedText.label'),
        tooltip: t.count(
          'status.unqueuedTooltipMessage',
          s.unqueuedCount,
          params: {
            'scope': s.scope,
            'noun': s._noun(t),
            'nounPlural': s._nounPlural(t),
            'application':
                s.applicationName ?? t.text('status.applicationText.label'),
          },
        ),
        tone: TomSyncTone.problem,
      );
    }

    if (s.state == TomSyncState.conflicted) {
      return TomSyncPresentation(
        icon: Icons.merge_type,
        label: t.count('status.conflictsMessage', s.conflictCount),
        tooltip: t.count(
          'status.conflictsTooltipMessage',
          s.conflictCount,
          params: {'scope': s.scope},
        ),
        tone: TomSyncTone.problem,
        opensMergeView: true,
      );
    }

    if (s.uploadingCount > 1) {
      final uploading = units(s.uploadingCount);
      return TomSyncPresentation(
        icon: Icons.cloud_upload,
        label: t.text(
          'status.savingUnitsText.label',
          params: {'units': uploading},
        ),
        tooltip: t.text(
          'status.savingUnitsTooltipText.label',
          params: {'scope': s.scope, 'units': uploading, 'since': since},
        ),
        tone: TomSyncTone.working,
      );
    }

    final progress = s.commitProgress;
    if (progress != null) {
      final detail = _uploadDetail(progress, t);
      return TomSyncPresentation(
        icon: Icons.cloud_upload,
        label: t.text('status.savingText.label', params: {'detail': detail}),
        tooltip: t.text(
          'status.savingTooltipText.label',
          params: {'scope': s.scope, 'detail': detail},
        ),
        tone: TomSyncTone.working,
        progress: progress.fraction,
      );
    }

    if (s.state == TomSyncState.syncing) {
      return TomSyncPresentation(
        icon: Icons.sync,
        label: t.text('status.syncingText.label'),
        tooltip: t.text(
          'status.syncingTooltipText.label',
          params: {'scope': s.scope, 'since': since},
        ),
        tone: TomSyncTone.working,
      );
    }

    if (s.offline) {
      final several = s.offlineLocations.length >= 2;
      return TomSyncPresentation(
        icon: Icons.cloud_off_outlined,
        label: s.pendingCount > 0
            ? t.text(
                'status.offlinePendingText.label',
                params: {'pending': pending},
              )
            : t.text('status.offlineText.label'),
        tooltip: t.text(
          'status.offlineTooltipText.label',
          params: {
            'scope': s.scope,
            'since': since,
            'pending': s.pendingCount > 0 ? pending : null,
            'locationCount': s.offlineLocations.length,
            'locations': several
                ? [
                    for (final location in s.offlineLocations)
                      _offlineLine(location, t),
                  ].join('; ')
                : null,
          },
        ),
        tone: TomSyncTone.attention,
      );
    }

    final until = s.rateLimitedUntil;
    if (until != null) {
      return _rateLimited(
        until: until,
        kind: s.rateLimitKind,
        scope: s.scope,
        since: since,
        texts: t,
      );
    }

    if (s.state == TomSyncState.dirty) {
      // A rollup counts units rather than changes: it sits beside the active
      // unit's own indicator, which already says how many changes it holds.
      final unsynced = s.unsyncedCount;
      if (unsynced != null) {
        final rolled = units(unsynced);
        return TomSyncPresentation(
          icon: Icons.cloud_upload_outlined,
          label: t.text(
            'status.unsyncedUnitsText.label',
            params: {'units': rolled},
          ),
          tooltip: t.text(
            'status.unsyncedUnitsTooltipText.label',
            params: {
              'scope': s.scope,
              'units': rolled,
              'pending': s.pendingCount > 0 ? pending : null,
              'since': since,
            },
          ),
          tone: TomSyncTone.idle,
        );
      }
      return TomSyncPresentation(
        icon: Icons.cloud_upload_outlined,
        label: s.pendingCount > 0
            ? pending
            : t.text('status.unsyncedText.label'),
        tooltip: t.text(
          'status.unsyncedTooltipText.label',
          params: {'scope': s.scope, 'since': since},
        ),
        tone: TomSyncTone.idle,
      );
    }

    return TomSyncPresentation(
      icon: Icons.cloud_done_outlined,
      label: t.text('status.syncedText.label'),
      tooltip: t.text(
        'status.syncedTooltipText.label',
        params: {'scope': s.scope, 'since': since},
      ),
      tone: TomSyncTone.idle,
    );
  }

  /// `owner/repo: offline — 2 pending changes`.
  static String _offlineLine(TomOfflineLocation location, TomTexts texts) {
    final n = location.pendingCount;
    return texts.text(
      'status.offlineLocationText.label',
      params: {
        'location': location.label,
        'pending': n == 0 ? null : texts.count('status.pendingMessage', n),
      },
    );
  }

  /// The one line for a rate-limited remote, in three renderings because the
  /// three limits are three situations: a quota's reset is the backend's fact
  /// and is named; a throttle clears within about a minute at an instant this
  /// side chose, so no time is claimed; a block's time is an estimate, marked
  /// with `~`. A limit of no stated kind reads as a quota.
  static TomSyncPresentation _rateLimited({
    required DateTime until,
    required TomRateLimitKind? kind,
    required String scope,
    required String since,
    required TomTexts texts,
  }) {
    final at = until.toLocal();
    switch (kind) {
      case TomRateLimitKind.throttle:
        return TomSyncPresentation(
          icon: Icons.hourglass_top,
          label: texts.text('status.throttledText.label'),
          tooltip: texts.text(
            'status.throttledTooltipText.label',
            params: {'scope': scope, 'since': since},
          ),
          tone: TomSyncTone.attention,
        );
      case TomRateLimitKind.blocked:
        return TomSyncPresentation(
          icon: Icons.hourglass_bottom,
          label: texts.text('status.blockedText.label', params: {'until': at}),
          tooltip: texts.text(
            'status.blockedTooltipText.label',
            params: {'scope': scope, 'until': at, 'since': since},
          ),
          tone: TomSyncTone.attention,
        );
      case TomRateLimitKind.quota:
      case null:
        return TomSyncPresentation(
          icon: Icons.hourglass_bottom,
          label: texts.text('status.pausedText.label', params: {'until': at}),
          tooltip: texts.text(
            'status.pausedTooltipText.label',
            params: {'scope': scope, 'until': at, 'since': since},
          ),
          tone: TomSyncTone.attention,
        );
    }
  }

  /// What the line says about an upload: the object in flight and, for a
  /// multi-object commit, how far along; "finishing" once the objects are up.
  static String _uploadDetail(TomCommitProgress progress, TomTexts texts) {
    final path = progress.currentPath;
    if (path == null) return texts.text('status.uploadFinishingText.label');
    if (progress.objectsTotal <= 1) {
      return texts.text(
        'status.uploadObjectText.label',
        params: {'path': path, 'megabytes': progress.currentBytes / 1000000},
      );
    }
    return texts.text(
      'status.uploadObjectsText.label',
      params: {
        'path': path,
        'current': progress.objectsCompleted + 1,
        'total': progress.objectsTotal,
      },
    );
  }

  /// Resolves [tone] against a theme.
  Color color(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return switch (tone) {
      TomSyncTone.idle => scheme.onSurfaceVariant,
      TomSyncTone.working => scheme.primary,
      TomSyncTone.attention => scheme.tertiary,
      TomSyncTone.problem => scheme.error,
    };
  }
}
