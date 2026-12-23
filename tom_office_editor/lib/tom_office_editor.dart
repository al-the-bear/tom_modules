// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The office editor: [TomOfficeEditor], a widget that shows and edits an
/// office document served by the LibreOfficeKit helper (`tom_office_host`)
/// over protocol 1; its [TomOfficeEditorController]; the
/// [TomOfficeEditorHost] an application implements; the storage hook
/// (`TomDocumentStorage` from `tom_file_session`: a file of the application's file system, a working
/// copy when it has no local path), the recovery copy and the host's
/// passwords ([TomOfficeDeviceFiles], [TomOfficePasswords]); the tile cache; the
/// LibreOffice tool descriptor ([TomLibreOfficeTool]) and the install help
/// ([TomLibreOfficeInstallHelp]) any host shows. Its words and grades are
/// `lib/resources/tom_office_editor_en.json` and `_auth.json`, read under the
/// scope a widget or the controller is constructed in
/// ([TomOfficeEditorTexts]). No
/// `dart:io`: detection and the process launcher are in `io.dart`, a fake
/// helper in `testing.dart`.
library;

export 'package:tom_office_protocol/tom_office_protocol.dart'
    show
        OfficeDocType,
        OfficeMouseEventType,
        OfficePixelFormat,
        OfficeSelectionKind;

// LibreOffice's descriptor and detection results, which the editor's API
// takes and shows (the install package's; its install help is
// tom_tool_installer_ui's).
export 'package:tom_tool_installer/tom_tool_installer.dart';

export 'src/callbacks.dart';
export 'src/controller.dart';
export 'src/helper/helper_channel.dart';
export 'src/host.dart';
export 'src/input/vcl_keys.dart';
export 'src/ribbon/ribbon.dart';
export 'src/ribbon/ribbon_model.dart';
export 'src/storage/office_storage.dart';
export 'src/office_editor_texts.dart'
    show
        TomOfficeEditorTexts,
        TomOfficeText,
        tomOfficeEditorScope,
        tomOfficeEditorScopeFor;
export 'src/office_editor_trail.dart'
    show kOfficeEditorDebug, officeTrail, officeReport;
export 'src/tiles/tile_cache.dart';
export 'src/widgets/dialog_layer.dart';
export 'src/widgets/document_view.dart';
export 'src/widgets/office_editor.dart';
export 'src/widgets/panels.dart';
