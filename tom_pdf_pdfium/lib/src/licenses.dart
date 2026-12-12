// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Where the notices are in the asset bundle: the licence texts of PDFium
/// and of the third-party code built into it (the union of the
/// pdfium-binaries builds' `licenses/`), and the build scripts' licence.
const kPdfiumLicenseAssets =
    'packages/tom_pdf_pdfium/third_party/pdfium/licenses';

/// Each notice file and what it covers, as Flutter's licence page lists it.
const kPdfiumLicenses = <String, List<String>>{
  'pdfium.txt': ['PDFium'],
  'pdfium-binaries.txt': ['pdfium-binaries (the build of PDFium)'],
  'abseil.txt': ['Abseil (in PDFium)'],
  'agg23.txt': ['Anti-Grain Geometry (in PDFium)'],
  'catapult.txt': ['Catapult (in PDFium, Android)'],
  'cpu_features.txt': ['cpu_features (in PDFium, Android)'],
  'dragonbox-Apache2-LLVM.txt': ['Dragonbox (in PDFium)'],
  'dragonbox-Boost.txt': ['Dragonbox (in PDFium)'],
  'fast_float.txt': ['fast_float (in PDFium)'],
  'freetype.txt': ['FreeType (in PDFium)'],
  'harfbuzz.txt': ['HarfBuzz (in PDFium)'],
  'highway.txt': ['Highway (in PDFium)'],
  'icu.txt': ['ICU (in PDFium)'],
  'lcms.txt': ['Little CMS (in PDFium)'],
  'libjpeg_turbo.ijg': ['libjpeg-turbo (in PDFium)'],
  'libjpeg_turbo.md': ['libjpeg-turbo (in PDFium)'],
  'libopenjpeg.txt': ['OpenJPEG (in PDFium)'],
  'libpng.txt': ['libpng (in PDFium)'],
  'libunwind.txt': ['libunwind (in PDFium, Android)'],
  'llvm-libc.txt': ['LLVM libc (in PDFium)'],
  'simdutf.txt': ['simdutf (in PDFium)'],
  'zlib.txt': ['zlib (in PDFium)'],
};

bool _registered = false;

/// Adds PDFium's notices to Flutter's [LicenseRegistry] (the application's
/// licence page), once per process: an application that ships PDFium ships
/// its notices with it. `PdfiumEngine.acquire` calls it. [bundle] defaults
/// to the root bundle.
void registerPdfiumLicenses({AssetBundle? bundle}) {
  if (_registered) return;
  _registered = true;
  final assets = bundle ?? rootBundle;
  LicenseRegistry.addLicense(() async* {
    for (final MapEntry(key: file, value: packages)
        in kPdfiumLicenses.entries) {
      yield LicenseEntryWithLineBreaks(
        packages,
        await _load(assets, '$kPdfiumLicenseAssets/$file'),
      );
    }
  });
}

/// A notice by its key as an application sees it (`packages/...`; in the
/// package's own tests the bundle has it without the prefix), as text: the
/// files are kept as pdfium-binaries ships them, UTF-8 except FreeType's,
/// which is Latin-1.
Future<String> _load(AssetBundle bundle, String key) async {
  ByteData data;
  try {
    data = await bundle.load(key);
  } catch (_) {
    const own = 'packages/tom_pdf_pdfium/';
    data = await bundle.load(key.substring(own.length));
  }
  final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return latin1.decode(bytes);
  }
}

/// Lets [registerPdfiumLicenses] register again (tests).
@visibleForTesting
void resetPdfiumLicenseRegistration() => _registered = false;
