// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The office editor's password hosts: [TomOfficePasswords] (a host that
/// may supply a protected file's password), [TomOfficePasswordKeeper] (one
/// that keeps it where the file belongs, or offers to save it after the
/// open) and [TomOfficePasswordPlace]. The editor (`tom_office_editor`)
/// asks them; a host implements them without depending on the editor.
library;

export 'src/office_passwords.dart';
