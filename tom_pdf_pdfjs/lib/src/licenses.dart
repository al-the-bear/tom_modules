// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'assets.dart';

/// Each licence file of the vendored pdf.js (below [kPdfJsAssets]) and what
/// it covers, as Flutter's licence page lists it. pdf.js ships no `NOTICE`
/// file (section 4(d) of the Apache-2.0 licence asks for one only when the work
/// has one).
const kPdfJsLicenses = <String, List<String>>{
  'LICENSE': ['pdf.js'],
  'components/LICENSE': ['pdf.js viewer components'],
  'web/cmaps/LICENSE': ['Adobe CMaps (in pdf.js)'],
  'web/iccs/LICENSE': ['ICC profiles (in pdf.js)'],
  'web/standard_fonts/LICENSE_FOXIT': ['Foxit fonts (in pdf.js)'],
  'web/standard_fonts/LICENSE_LIBERATION': ['Liberation Sans (in pdf.js)'],
  'web/wasm/LICENSE_JBIG2': ['JBIG2 decoder (in pdf.js)'],
  'web/wasm/LICENSE_PDFJS_JBIG2': ['JBIG2 decoder (in pdf.js)'],
  'web/wasm/LICENSE_OPENJPEG': ['OpenJPEG (in pdf.js)'],
  'web/wasm/LICENSE_PDFJS_OPENJPEG': ['OpenJPEG (in pdf.js)'],
  'web/wasm/LICENSE_QCMS': ['qcms (in pdf.js)'],
  'web/wasm/LICENSE_PDFJS_QCMS': ['qcms (in pdf.js)'],
  'web/wasm/LICENSE_QUICKJS': ['QuickJS (in pdf.js)'],
  'web/wasm/LICENSE_PDFJS_QUICKJS': ['QuickJS (in pdf.js)'],
};

bool _registered = false;

/// Adds pdf.js's notices to Flutter's [LicenseRegistry] (the application's
/// licence page), once per process; the files themselves ship with the
/// assets, beside what they cover. `TomPdfJsController.start` calls it.
/// [bundle] defaults to the root bundle.
void registerPdfJsLicenses({AssetBundle? bundle}) {
  if (_registered) return;
  _registered = true;
  final assets = bundle ?? rootBundle;
  LicenseRegistry.addLicense(() async* {
    for (final MapEntry(key: file, value: packages) in kPdfJsLicenses.entries) {
      yield LicenseEntryWithLineBreaks(
        packages,
        await _load(assets, '$kPdfJsAssets/$file'),
      );
    }
  });
}

/// An asset by its key as an application sees it (`packages/...`); in the
/// package's own tests the bundle has it without the prefix.
Future<String> _load(AssetBundle bundle, String key) async {
  try {
    return await bundle.loadString(key);
  } catch (_) {
    const own = 'packages/tom_pdf_pdfjs/';
    return bundle.loadString(key.substring(own.length));
  }
}

/// Lets [registerPdfJsLicenses] register again (tests).
@visibleForTesting
void resetPdfJsLicenseRegistration() => _registered = false;
