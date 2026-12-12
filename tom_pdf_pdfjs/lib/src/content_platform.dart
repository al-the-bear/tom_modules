// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'content.dart';

/// A platform with neither `dart:io` nor a browser: no content.
TomPdfJsContent platformPdfJsContent() =>
    throw UnsupportedError('the pdf.js view needs dart:io or a browser');
