// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The words `tom_tool_installer_ui` makes from `tom_tool_installer`'s codes:
/// why a LibreOffice copy is not usable ([libreOfficeReasonText]) and how a
/// route gets its rights ([tomInstallElevationText]).
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_tool_installer/tom_tool_installer.dart';

import 'tool_installer_ui_scope.dart';

/// Why [installation] is not usable, in the user's words: the entry of its
/// [LibreOfficeInstallation.reasonCode] (`reasons.<code>Message`) with its
/// [LibreOfficeInstallation.reasonParams], read under [scope] (default the
/// current one) when the package is mounted there, else under the package's
/// scope at the root. Without a code, the developer's
/// [LibreOfficeInstallation.reason] (a caller that set only that); `null`
/// when there is neither.
String? libreOfficeReasonText(
  LibreOfficeInstallation installation, {
  TomScope? scope,
}) {
  final texts = TomTexts(tomToolInstallerUiScopeFor(scope ?? TomScope.current));
  final p = installation.reasonParams;
  return switch (installation.reasonCode) {
    null => installation.reason,
    LibreOfficeReason.noBundleFound => texts.text(
      'reasons.noBundleFoundMessage.text',
    ),
    LibreOfficeReason.noProgramFolderFound => texts.text(
      'reasons.noProgramFolderFoundMessage.text',
      params: {'folders': p['folders'], 'registry': p['registry']},
    ),
    LibreOfficeReason.nothingAtPath => texts.text(
      'reasons.nothingAtPathMessage.text',
      params: {'path': p['path']},
    ),
    LibreOfficeReason.infoPlistMissing => texts.text(
      'reasons.infoPlistMissingMessage.text',
    ),
    LibreOfficeReason.noVersion => texts.text('reasons.noVersionMessage.text'),
    LibreOfficeReason.notLibreOffice => texts.text(
      'reasons.notLibreOfficeMessage.text',
      params: {'path': p['path'], 'identifier': p['identifier']},
    ),
    LibreOfficeReason.incomplete => texts.text(
      'reasons.incompleteMessage.text',
      params: {'missing': p['missing']},
    ),
    LibreOfficeReason.notProgramFolder => texts.text(
      'reasons.notProgramFolderMessage.text',
      params: {'path': p['path'], 'missing': p['missing']},
    ),
    LibreOfficeReason.intelOnAppleSilicon => texts.text(
      'reasons.intelOnAppleSiliconMessage.text',
    ),
    LibreOfficeReason.wrongArchitecture => texts.text(
      'reasons.wrongArchitectureMessage.text',
      params: {'architectures': p['architectures'], 'machine': p['machine']},
    ),
    LibreOfficeReason.codesignFailed => texts.text(
      'reasons.codesignFailedMessage.text',
      params: {'output': p['output']},
    ),
    LibreOfficeReason.versionTimedOut => texts.text(
      'reasons.versionTimedOutMessage.text',
      params: {'seconds': p['seconds']},
    ),
    LibreOfficeReason.versionFailed => texts.text(
      'reasons.versionFailedMessage.text',
      params: {'exitCode': p['exitCode'], 'output': p['output']},
    ),
    LibreOfficeReason.noReportedVersion => texts.text(
      'reasons.noReportedVersionMessage.text',
      params: {'output': p['output']},
    ),
    LibreOfficeReason.versionMismatch => texts.text(
      'reasons.versionMismatchMessage.text',
      params: {
        'reported': p['reported'],
        'source': p['source'],
        'expected': p['expected'],
        'output': p['output'],
      },
    ),
  };
}

/// How a route gets its rights ([elevation]), as a text built under the
/// current scope (`common.elevation.*`).
Widget tomInstallElevationText(
  TomInstallElevation elevation, {
  Key? key,
  TextStyle? style,
}) => switch (elevation) {
  TomInstallElevation.none => TomText(
    key: key,
    tomId: 'common.elevation.noneText',
    style: style,
  ),
  TomInstallElevation.installerRaises => TomText(
    key: key,
    tomId: 'common.elevation.installerRaisesText',
    style: style,
  ),
  TomInstallElevation.elevatedShell => TomText(
    key: key,
    tomId: 'common.elevation.elevatedShellText',
    style: style,
  ),
  TomInstallElevation.pkexec => TomText(
    key: key,
    tomId: 'common.elevation.pkexecText',
    style: style,
  ),
};
