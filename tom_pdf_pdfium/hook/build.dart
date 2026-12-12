// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Bundles PDFium into an Android or iOS application (OR-13 (c)): the
/// pdfium-binaries build of the target from the binaries layer
/// (`tom_binaries/pdfium/<platform>/`, found from this package's folder —
/// a hook sees no `TOM_BINARY_PATH`), checked against its
/// `pdfium.version.json` (the release the bindings were made for, the
/// library's SHA-256), as a dynamic library the application carries:
/// `libpdfium.so` in the APK's native libraries, `pdfium.framework` in the
/// iOS bundle. `TomPdfiumLocator` opens it there.
///
/// A desktop application gets nothing from here: it finds the library in
/// its bundle or the binaries layer at run time. Android arm (32-bit) and
/// x86, and the iOS simulator on x64, are not built: the hook bundles
/// nothing for them, and the editor says PDFium is not found.
library;

import 'dart:convert';
import 'dart:io';

import 'package:code_assets/code_assets.dart';
import 'package:crypto/crypto.dart';
import 'package:hooks/hooks.dart';
import 'package:tom_pdf_pdfium/src/bindings_tag.dart';

void main(List<String> args) async {
  await build(args, (input, output) async {
    if (!input.config.buildCodeAssets) return;
    final code = input.config.code;
    final platform = pdfiumPlatformFolder(code);
    if (platform == null) return;
    final binaries = input.packageRoot.resolve(
      '../../../tom_binaries/pdfium/$platform/',
    );
    final versionFile = File.fromUri(binaries.resolve('pdfium.version.json'));
    final version = _readVersion(versionFile, platform);
    final library = File.fromUri(
      binaries.resolve(version['library'] as String),
    );
    if (!library.existsSync()) {
      throw StateError('PDFium for $platform is missing: ${library.path}');
    }
    final digest = sha256.convert(library.readAsBytesSync()).toString();
    if (digest != version['library_sha256']) {
      throw StateError(
        'PDFium for $platform does not match its version file '
        '(SHA-256 $digest, recorded ${version['library_sha256']})',
      );
    }
    output.dependencies
      ..add(versionFile.uri)
      ..add(library.uri);
    output.assets.code.add(
      CodeAsset(
        package: input.packageName,
        name: 'pdfium',
        linkMode: DynamicLoadingBundled(),
        file: library.uri,
      ),
    );
  });
}

/// The binaries layer's folder of the target, or `null` when PDFium is not
/// bundled for it (a desktop, an architecture without a build).
String? pdfiumPlatformFolder(CodeConfig code) =>
    switch ((code.targetOS, code.targetArchitecture)) {
      (OS.android, Architecture.arm64) => 'android-arm64',
      (OS.android, Architecture.x64) => 'android-x64',
      (OS.iOS, Architecture.arm64) =>
        code.iOS.targetSdk == IOSSdk.iPhoneSimulator
            ? 'ios-arm64-simulator'
            : 'ios-arm64',
      _ => null,
    };

Map<String, Object?> _readVersion(File file, String platform) {
  if (!file.existsSync()) {
    throw StateError('PDFium for $platform has no version file: ${file.path}');
  }
  final json = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
  if (json['tag'] != kPdfiumBindingsTag) {
    throw StateError(
      'PDFium for $platform is release ${json['tag']}; the bindings are '
      '$kPdfiumBindingsTag',
    );
  }
  return json;
}
