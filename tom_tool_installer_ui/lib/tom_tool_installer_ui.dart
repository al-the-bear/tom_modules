// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The Flutter side of `tom_tool_installer`: the install help, the
/// confirmation every install needs (publisher, terms, what goes where), and
/// the run's progress and result. [TomLibreOfficeInstallHelp] is LibreOffice's
/// help; the route card, the confirmation and the run view serve any
/// installable. Their words are `lib/resources/tom_tool_installer_ui_en.json`
/// and their protectable elements `lib/resources/tom_tool_installer_ui_auth.json`,
/// read under the scope a widget is constructed in
/// ([tomToolInstallerUiScopeFor]); [libreOfficeReasonText] words a detection
/// result's reason code, [agentSdkMessageText] what the Agent SDK server's
/// installer, checks and Node probe say, [agentSdkNodeFindingsText] a Node
/// search's account and [agentSdkUnavailabilityText] why the AI gate is shut.
library;

export 'src/agent_sdk_texts.dart';
export 'src/install_confirmation.dart';
export 'src/install_route_card.dart';
export 'src/install_run_view.dart';
export 'src/install_texts.dart' show libreOfficeReasonText;
export 'src/libreoffice_install_help.dart';
export 'src/tool_installer_trail.dart';
export 'src/tool_installer_ui_scope.dart'
    show tomToolInstallerUiScope, tomToolInstallerUiScopeFor;
