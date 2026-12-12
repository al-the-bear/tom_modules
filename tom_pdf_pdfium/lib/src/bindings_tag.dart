// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The pdfium-binaries release the bindings were generated for; the locator
/// refuses a library whose version file names another, and the build hook
/// (`hook/build.dart`) refuses to bundle one.
///
/// Free of Flutter, so the build hook imports it.
const kPdfiumBindingsTag = 'chromium/8152';
