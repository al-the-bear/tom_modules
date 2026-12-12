// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// PDFium on Android and iOS (OR-13 (c)) without a device: where the
/// locator looks for the library the build hook bundled, what the hook
/// bundles for which target, the binaries layer's mobile builds and their
/// version files, and the notices an application ships.
library;

import 'dart:convert';
import 'dart:io';

import 'package:code_assets/code_assets.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks/hooks.dart';
import 'package:tom_pdf_pdfium/tom_pdf_pdfium.dart';

import '../hook/build.dart' show pdfiumPlatformFolder;

/// The binaries layer beside the workspace's `tom_ai`.
final _binaries = Directory('../../../tom_binaries/pdfium');

CodeConfig _code(OS os, Architecture arch, {IOSSdk? sdk}) {
  final builder = BuildInputBuilder()
    ..setupShared(
      packageName: 'tom_pdf_pdfium',
      packageRoot: Directory.current.uri,
      outputFile: Uri.file('/tmp/unused/output.json'),
      outputDirectoryShared: Uri.directory('/tmp/unused/shared/'),
    )
    ..config.setupBuild(linkingEnabled: false)
    ..addExtension(
      CodeAssetExtension(
        targetOS: os,
        targetArchitecture: arch,
        linkModePreference: LinkModePreference.dynamic,
        android: os == OS.android ? AndroidCodeConfig(targetNdkApi: 30) : null,
        iOS: os == OS.iOS
            ? IOSCodeConfig(
                targetSdk: sdk!,
                deploymentVersion: AppleVersion(17),
              )
            : null,
        macOS: os == OS.macOS
            ? MacOSCodeConfig(deploymentVersion: AppleVersion(13))
            : null,
      ),
    );
  return builder.build().config.code;
}

void main() {
  group('PDF-MOBILE the library on Android and iOS', () {
    test('PDF-MOBILE-1: the locator looks where the build hook bundled it', () {
      expect(
        TomPdfiumLocator.mobileLibraryPath('android', '/data/app/x/app'),
        'libpdfium.so',
      );
      expect(
        TomPdfiumLocator.mobileLibraryPath(
          'ios',
          '/private/var/containers/Bundle/Application/X/Runner.app/Runner',
        ),
        '/private/var/containers/Bundle/Application/X/Runner.app/'
        'Frameworks/pdfium.framework/pdfium',
      );
      expect(TomPdfiumLocator.mobileLibraryPath('macos', '/x/y'), isNull);
      expect(TomPdfiumLocator.mobileLibraryPath('linux', '/x/y'), isNull);
    });

    test('PDF-MOBILE-2: the hook bundles Android arm64 and x64 and iOS '
        'device and simulator arm64; nothing for a desktop or another '
        'architecture', () {
      expect(
        pdfiumPlatformFolder(_code(OS.android, Architecture.arm64)),
        'android-arm64',
      );
      expect(
        pdfiumPlatformFolder(_code(OS.android, Architecture.x64)),
        'android-x64',
      );
      expect(pdfiumPlatformFolder(_code(OS.android, Architecture.arm)), isNull);
      expect(
        pdfiumPlatformFolder(
          _code(OS.iOS, Architecture.arm64, sdk: IOSSdk.iPhoneOS),
        ),
        'ios-arm64',
      );
      expect(
        pdfiumPlatformFolder(
          _code(OS.iOS, Architecture.arm64, sdk: IOSSdk.iPhoneSimulator),
        ),
        'ios-arm64-simulator',
      );
      expect(
        pdfiumPlatformFolder(
          _code(OS.iOS, Architecture.x64, sdk: IOSSdk.iPhoneSimulator),
        ),
        isNull,
      );
      expect(pdfiumPlatformFolder(_code(OS.macOS, Architecture.arm64)), isNull);
    });

    test('PDF-MOBILE-3: each mobile build in the binaries layer is the '
        "bindings' release, its library matches its SHA-256, and its notices "
        'lie beside it', () {
      if (!_binaries.existsSync()) {
        markTestSkipped('no binaries layer at ${_binaries.path}');
        return;
      }
      for (final platform in [
        'android-arm64',
        'android-x64',
        'ios-arm64',
        'ios-arm64-simulator',
      ]) {
        final folder = '${_binaries.path}/$platform';
        final version =
            jsonDecode(File('$folder/pdfium.version.json').readAsStringSync())
                as Map<String, Object?>;
        expect(version['tag'], kPdfiumBindingsTag, reason: platform);
        final library = File('$folder/${version['library']}');
        expect(
          sha256.convert(library.readAsBytesSync()).toString(),
          version['library_sha256'],
          reason: platform,
        );
        expect(File('$folder/LICENSE').existsSync(), isTrue, reason: platform);
        expect(
          File('$folder/licenses/pdfium.txt').existsSync(),
          isTrue,
          reason: platform,
        );
        expect('${version['build']}', contains('pdf_enable_v8=false'));
        expect('${version['build']}', contains('pdf_enable_xfa=false'));
      }
    });
  });

  group('PDF-NOTICE the notices an application ships', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    test('PDF-NOTICE-1: every notice file is registered once, PDFium and '
        'FreeType among them', () async {
      resetPdfiumLicenseRegistration();
      registerPdfiumLicenses();
      registerPdfiumLicenses();
      final entries = await LicenseRegistry.licenses.toList();
      final ours = entries
          .where((e) => e.packages.any((p) => p.contains('PDFium')))
          .toList();
      expect(ours, hasLength(kPdfiumLicenses.length));
      final pdfium = ours.firstWhere((e) => e.packages.contains('PDFium'));
      expect(
        pdfium.paragraphs.map((p) => p.text).join('\n'),
        contains('The PDFium Authors'),
      );
      final freetype = ours.firstWhere(
        (e) => e.packages.contains('FreeType (in PDFium)'),
      );
      expect(
        freetype.paragraphs.map((p) => p.text).join('\n'),
        contains('FreeType'),
      );
    });

    test('PDF-NOTICE-2: the notice files are the union of the mobile '
        "builds' licences", () {
      final shipped = Directory(
        'third_party/pdfium/licenses',
      ).listSync().map((e) => e.uri.pathSegments.last).toSet();
      expect(shipped, kPdfiumLicenses.keys.toSet());
      if (!_binaries.existsSync()) return;
      for (final platform in ['android-arm64', 'ios-arm64']) {
        final built = Directory(
          '${_binaries.path}/$platform/licenses',
        ).listSync().map((e) => e.uri.pathSegments.last).toSet();
        expect(shipped.containsAll(built), isTrue, reason: platform);
      }
    });
  });
}
