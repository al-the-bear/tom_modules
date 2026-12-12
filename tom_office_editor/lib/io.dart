// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The office editor's `dart:io` side: LibreOffice detection
/// ([TomLibreOfficeDetector]) and which install routes can run here
/// ([installRouteAvailability]), both from `tom_tool_installer`, the
/// device folder of working and recovery copies
/// ([TomOfficeDeviceFolder]; the storage hook's `tomDocumentStorageOf`
/// from `tom_file_session`), the
/// process-backed helper launcher
/// ([TomOfficeProcessLauncher]) and the binary save rules over local files
/// (`TomBinaryFileAccess`, from `tom_file_session`).
library;

export 'package:tom_file_session/io.dart'
    show TomBinaryFileAccess, tomDocumentStorageOf;

export 'package:tom_tool_installer/io.dart'
    show
        TomLibreOfficeDetector,
        TomDetectionRun,
        TomDetectionRunner,
        runDetectionProcess,
        installRouteAvailability,
        installExecutableExists;
export 'src/io/device_folder.dart';
export 'src/io/process_launcher.dart';
