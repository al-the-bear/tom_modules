// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The help a user gets when LibreOffice is missing, too old or the path
/// set is unusable (`part-libreoffice-detection`, *Installing for the
/// user*, DPLD-3, DPLD-4): what is missing and why, the platform's install
/// routes, the confirmation, the run's output and end, the download page,
/// *Check again*. Any host shows it; the host runs the commands. Every
/// install is confirmed in [TomInstallConfirmDialog] first, which names the
/// publisher, the terms and what goes where.
///
/// Its words are `tom_tool_installer_ui`'s texts (section `installHelp`),
/// read under the scope it is constructed in when the package is mounted
/// there, else under the package's scope at the root (a host that constructs
/// it outside any scope, another package's widget that embeds it). It grades
/// its own buttons: a host passes the callbacks, and the help leaves a button
/// out at `none` and shows it inactive under the not-permitted text below
/// `full`.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_tool_installer/tom_tool_installer.dart';

import 'install_confirmation.dart';
import 'install_route_card.dart';
import 'install_run_view.dart';
import 'install_texts.dart';
import 'tool_installer_trail.dart';
import 'tool_installer_ui_scope.dart';

/// The platform [target] is, as a tool platform; `null` on a platform
/// without a description (Android, iOS, Fuchsia).
TomToolPlatform? tomToolPlatformOf(TargetPlatform target) => switch (target) {
  TargetPlatform.macOS => TomToolPlatform.macos,
  TargetPlatform.linux => TomToolPlatform.linux,
  TargetPlatform.windows => TomToolPlatform.windows,
  _ => null,
};

/// What the install help says is wrong.
enum TomLibreOfficeProblem {
  /// No copy anywhere.
  notFound,

  /// A copy below the platform's minimum.
  tooOld,

  /// The user's path setting names nothing usable (nothing there, or not a
  /// LibreOffice).
  unusablePath,

  /// A found copy that cannot be used (incomplete, wrong architecture,
  /// failed cross-check).
  damaged,

  /// macOS has not confirmed the copy yet.
  quarantined,

  /// Nothing: LibreOffice is ready.
  none;

  /// The problem of [installation].
  static TomLibreOfficeProblem of(LibreOfficeInstallation installation) {
    if (installation.isUnusableSetting) return unusablePath;
    return switch (installation.state) {
      LibreOfficeState.found => none,
      LibreOfficeState.missing => notFound,
      LibreOfficeState.tooOld => tooOld,
      LibreOfficeState.damaged => damaged,
      LibreOfficeState.quarantined => quarantined,
    };
  }

  /// Whether installing LibreOffice is the answer.
  bool get offersInstall =>
      this == notFound ||
      this == tooOld ||
      this == unusablePath ||
      this == damaged;
}

/// The install help for one detection result.
///
/// Its buttons are the elements `installHelp.installButton` (one per
/// runnable route; tagged `external`: it runs the route's commands),
/// `installHelp.downloadPageButton` (`external`) and
/// `installHelp.checkAgainButton`; the confirmation's are `confirm.*`. The
/// reason line is worded from [LibreOfficeInstallation.reasonCode] and its
/// parameters ([libreOfficeReasonText]).
class TomLibreOfficeInstallHelp extends TomStatefulWidget {
  /// The help for [installation] on [platform] (default: the platform this
  /// runs on, macOS where there is none). Each callback adds its button.
  TomLibreOfficeInstallHelp({
    super.key,
    required this.installation,
    this.platform,
    this.tool = TomLibreOfficeTool.standard,
    this.onInstall,
    this.onOpenDownloadPage,
    this.onCheckAgain,
    this.onOpenTerms,
    this.routeAvailability,
  });

  /// Detection's answer.
  final LibreOfficeInstallation installation;

  /// The platform whose routes are shown.
  final TomToolPlatform? platform;

  /// The descriptor.
  final TomLibreOfficeTool tool;

  /// Runs a route after the user confirmed it; without it the routes are
  /// shown with their commands only.
  final TomInstallRouteRunner? onInstall;

  /// Opens the download page (the URL is given).
  final ValueChanged<String>? onOpenDownloadPage;

  /// *Check again*: detect again.
  final VoidCallback? onCheckAgain;

  /// Opens the terms' link from the confirmation.
  final ValueChanged<String>? onOpenTerms;

  /// Which routes can run here, by route id (`installRouteAvailability` in
  /// `io.dart`); a route marked `false` is shown with its missing package
  /// manager and cannot be run. Unlisted routes count as available.
  final Map<String, bool>? routeAvailability;

  /// The scope it was constructed in, or the package's own at the root.
  @override
  TomScope get constructionScope =>
      tomToolInstallerUiScopeFor(super.constructionScope);

  @override
  State<TomLibreOfficeInstallHelp> createState() =>
      _TomLibreOfficeInstallHelpState();
}

class _TomLibreOfficeInstallHelpState
    extends TomState<TomLibreOfficeInstallHelp> {
  /// The texts and grades outside widgets, read under the help's scope.
  late final TomTexts texts = TomTexts(widget.constructionScope);

  TomInstallRoute? _running;
  TomInstallRoute? _ranRoute;
  TomInstallRun? _run;
  final _output = StringBuffer();
  TomInstallResult? _result;
  StreamSubscription<String>? _subscription;

  TomToolPlatform get _platform =>
      widget.platform ??
      tomToolPlatformOf(defaultTargetPlatform) ??
      TomToolPlatform.macos;

  @override
  void didUpdateWidget(TomLibreOfficeInstallHelp old) {
    super.didUpdateWidget(old);
    if (old.installation != widget.installation && _running == null) {
      // A new detection: the last run's end is no longer news.
      _ranRoute = null;
      _result = null;
      _output.clear();
    }
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    super.dispose();
  }

  Future<void> _confirmAndRun(TomInstallRoute route) async {
    toolInstallerTrail('install-help confirm ${route.id}');
    final confirmed = await widget.constructionScope.runInScope(
      () => showTomInstallConfirmation(
        context,
        installable: widget.tool,
        route: route,
        onOpenTerms: widget.onOpenTerms,
      ),
    );
    if (!mounted) return;
    if (!confirmed) {
      toolInstallerTrail('install-help cancelled ${route.id}');
      return;
    }
    final install = widget.onInstall;
    if (install == null) return;
    // Checked again when it runs: the grade may have changed meanwhile.
    if (!texts.grade('installHelp.installButton').isInteractive) {
      toolInstallerTrail('install-help refused ${route.id}: not permitted');
      return;
    }
    toolInstallerTrail('install-help run ${route.id}');
    final TomInstallRun run;
    try {
      run = install(route);
    } catch (e, st) {
      toolInstallerReport(e, st, 'install-help: onInstall(${route.id})');
      setState(() {
        _ranRoute = route;
        _output.clear();
        _result = TomInstallResult(-1, message: '$e');
      });
      return;
    }
    setState(() {
      _running = route;
      _ranRoute = route;
      _run = run;
      _output.clear();
      _result = null;
    });
    _subscription = run.output.listen(
      (text) {
        if (mounted) setState(() => _output.write(text));
      },
      onError: (Object e) {
        if (mounted) setState(() => _output.writeln('$e'));
      },
    );
    TomInstallResult result;
    try {
      result = await run.result;
    } catch (e) {
      result = TomInstallResult(-1, message: '$e');
    }
    toolInstallerTrail('install-help end ${route.id}: exit ${result.exitCode}');
    if (!mounted) return;
    setState(() {
      _running = null;
      _run = null;
      _result = result;
    });
  }

  @override
  Widget buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final installation = widget.installation;
    final problem = TomLibreOfficeProblem.of(installation);
    final spec = widget.tool.spec(_platform);
    final minimum = installation.minimumVersion ?? spec.minimumVersion;
    final title = _title(problem, installation, minimum);
    final why = _why(problem, installation, minimum);
    final routes = problem.offersInstall
        ? spec.routes
        : const <TomInstallRoute>[];
    final checkAgain = texts.grade('installHelp.checkAgainButton');
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.description_outlined, size: 40),
              const SizedBox(height: 12),
              title,
              if (why != null) ...[const SizedBox(height: 8), why],
              if (routes.isNotEmpty && spec.warnings.isNotEmpty) ...[
                const SizedBox(height: 16),
                _Warnings(warnings: spec.warnings),
              ],
              if (routes.isNotEmpty) ...[
                const SizedBox(height: 16),
                TomText(
                  tomId: 'installHelp.routesText',
                  params: {'platform': _platform.label},
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: 8),
                for (final route in routes)
                  TomInstallRouteCard(
                    route: route,
                    installable: widget.tool,
                    available: widget.routeAvailability?[route.id] ?? true,
                    onInstall:
                        widget.onInstall == null ||
                            _running != null ||
                            !route.runnable
                        ? null
                        : () => _confirmAndRun(route),
                    onOpenDownloadPage: widget.onOpenDownloadPage == null
                        ? null
                        : () => widget.onOpenDownloadPage!(
                            route.url ?? widget.tool.downloadPage,
                          ),
                  ),
                const SizedBox(height: 4),
                Text(
                  widget.tool.licenceNotice,
                  style: theme.textTheme.bodySmall,
                ),
              ],
              if (_ranRoute != null) ...[
                const SizedBox(height: 16),
                TomInstallRunView(
                  toolName: widget.tool.name,
                  route: _ranRoute!,
                  output: _output.toString(),
                  result: _result,
                  onStop: _run?.cancel,
                ),
              ],
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (widget.onCheckAgain != null && checkAgain.isVisible)
                    tomToolInstallerLockedTip(
                      checkAgain.isInteractive
                          ? null
                          : texts.text('common.notPermittedText.label'),
                      TomFilledButton(
                        key: const ValueKey('tool-install-check-again'),
                        tomId: 'installHelp.checkAgainButton',
                        onPressed: _running == null && checkAgain.isInteractive
                            ? () {
                                toolInstallerTrail('install-help check again');
                                widget.onCheckAgain!();
                              }
                            : null,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The title: what is wrong, or that LibreOffice is ready.
  Widget _title(
    TomLibreOfficeProblem problem,
    LibreOfficeInstallation installation,
    String minimum,
  ) {
    const key = ValueKey('tool-install-title');
    final style = Theme.of(context).textTheme.titleMedium;
    return switch (problem) {
      TomLibreOfficeProblem.notFound => TomText(
        key: key,
        tomId: 'installHelp.notFound.titleText',
        textAlign: TextAlign.center,
        style: style,
      ),
      TomLibreOfficeProblem.tooOld => TomText(
        key: key,
        tomId: 'installHelp.tooOld.titleText',
        params: {'version': installation.version ?? '?', 'minimum': minimum},
        textAlign: TextAlign.center,
        style: style,
      ),
      TomLibreOfficeProblem.unusablePath => TomText(
        key: key,
        tomId: 'installHelp.unusablePath.titleText',
        textAlign: TextAlign.center,
        style: style,
      ),
      TomLibreOfficeProblem.damaged => TomText(
        key: key,
        tomId: 'installHelp.damaged.titleText',
        params: {'path': installation.bundlePath ?? '?'},
        textAlign: TextAlign.center,
        style: style,
      ),
      TomLibreOfficeProblem.quarantined => TomText(
        key: key,
        tomId: 'installHelp.quarantined.titleText',
        textAlign: TextAlign.center,
        style: style,
      ),
      TomLibreOfficeProblem.none => TomText(
        key: key,
        tomId: 'installHelp.ready.titleText',
        params: {'version': installation.version ?? ''},
        textAlign: TextAlign.center,
        style: style,
      ),
    };
  }

  /// Why, and what to do; `null` when the title says it all. The reason line
  /// is worded from the detector's code ([libreOfficeReasonText]).
  Widget? _why(
    TomLibreOfficeProblem problem,
    LibreOfficeInstallation installation,
    String minimum,
  ) {
    const key = ValueKey('tool-install-why');
    String? reason() =>
        libreOfficeReasonText(installation, scope: widget.constructionScope);
    switch (problem) {
      case TomLibreOfficeProblem.notFound:
        return TomSelectableText(
          key: key,
          tomId: 'installHelp.notFound.whyText',
          params: {'minimum': minimum, 'platform': _platform.label},
          textAlign: TextAlign.center,
        );
      case TomLibreOfficeProblem.tooOld:
        return TomSelectableText(
          key: key,
          tomId: 'installHelp.tooOld.whyText',
          params: {'minimum': minimum},
          textAlign: TextAlign.center,
        );
      case TomLibreOfficeProblem.unusablePath:
        return TomSelectableText(
          key: key,
          tomId: 'installHelp.unusablePath.whyText',
          params: {'path': installation.bundlePath, 'reason': reason()},
          textAlign: TextAlign.center,
        );
      case TomLibreOfficeProblem.damaged:
        return TomSelectableText(
          key: key,
          tomId: 'installHelp.damaged.whyText',
          params: {'reason': reason()},
          textAlign: TextAlign.center,
        );
      case TomLibreOfficeProblem.quarantined:
        return null;
      case TomLibreOfficeProblem.none:
        final version = installation.version ?? '';
        if (widget.tool.versionStatus(version, _platform) !=
            TomVersionStatus.newerUntested) {
          return null;
        }
        return TomSelectableText(
          key: key,
          tomId: 'installHelp.ready.untestedText',
          params: {
            'version': version,
            'tested': widget.tool.minimumVersion(_platform),
          },
          textAlign: TextAlign.center,
        );
    }
  }
}

class _Warnings extends StatelessWidget {
  const _Warnings({required this.warnings});

  final List<String> warnings;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      key: const ValueKey('tool-install-warnings'),
      color: scheme.tertiaryContainer,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final w in warnings)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.warning_amber_outlined,
                      size: 16,
                      color: scheme.onTertiaryContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        w,
                        style: TextStyle(color: scheme.onTertiaryContainer),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
