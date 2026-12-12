// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Test support for the PDF editor: [FakePdfEngine] serves fixed page
/// images, text and links from [FakePdfDocument]s, [MemoryBinaryFiles] keeps
/// files in memory, and [FakePdfEditorHost] records what the editor asks of
/// its host, with a [FakePdfEngineStatus] — so the editor's tests run
/// without an engine package. [buildSamplePdf] makes a small, real PDF for
/// tests and examples that run an engine on any platform.
library;

export 'src/testing/fake_engine.dart';
export 'src/testing/fake_host.dart';
export 'src/testing/sample_pdf.dart';
