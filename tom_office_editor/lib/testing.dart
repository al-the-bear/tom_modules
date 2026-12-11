// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// A fake helper for the office editor's tests: [FakeOfficeHelperChannel]
/// serves fixed tiles and scripted callbacks, [FakeOfficeHelperLauncher]
/// hands it out, [FakeOfficeDeviceFiles] keeps working and recovery copies
/// in memory. No LibreOffice needed.
library;

export 'src/testing/fake_device_files.dart';
export 'src/testing/fake_helper.dart';
