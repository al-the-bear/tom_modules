// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The pinned pdf.js release under `third_party/pdfjs/` (DPPJ-1).
const kPdfJsVersion = '6.5.438';

/// Where the vendored pdf.js is in the asset bundle.
const kPdfJsAssets = 'packages/tom_pdf_pdfjs/third_party/pdfjs/$kPdfJsVersion';

/// Where Forge's host files (bridge, options, stylesheet, components page)
/// are in the asset bundle.
const kPdfJsForgeAssets = 'packages/tom_pdf_pdfjs/assets/pdfjs_forge';
