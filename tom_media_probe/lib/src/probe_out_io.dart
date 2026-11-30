import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// A folder the probe may write recordings and its report into.
Future<String> probeFolder() async {
  final Directory base = await getTemporaryDirectory();
  final Directory dir = Directory('${base.path}/tom_media_probe');
  await dir.create(recursive: true);
  return dir.path;
}

/// Writes the report where the caller of an automated run finds it; on
/// Android a copy goes to the application's external folder, where
/// `adb pull` reaches it (the log drops lines when many come at once).
Future<String?> writeReport(String name, String json) async {
  final File file = File('${await probeFolder()}/$name');
  await file.writeAsString(json);
  if (Platform.isAndroid) {
    final Directory? external = await getExternalStorageDirectory();
    if (external != null) {
      await File('${external.path}/$name').writeAsString(json);
    }
  }
  return file.path;
}

String get platformName => Platform.operatingSystem;

String get platformVersion => Platform.operatingSystemVersion;

/// Resident memory of this process in bytes.
int? get residentBytes => ProcessInfo.currentRss;

Never quit(int code) => exit(code);

Future<void> deleteFile(String path) async {
  final File file = File(path);
  if (await file.exists()) {
    await file.delete();
  }
}

/// A bundled asset as something an extractor can open: a copy in the
/// probe's folder.
Future<String> assetSource(String key) async {
  final File file = File('${await probeFolder()}/${key.split('/').last}');
  final ByteData data = await rootBundle.load(key);
  await file.writeAsBytes(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
  return file.path;
}

Future<int?> fileLength(String path) async {
  final File file = File(path);
  return await file.exists() ? file.length() : null;
}

bool fileExists(String path) => File(path).existsSync();

/// Keeps bytes as a file of the probe's folder.
Future<void> keepBytes(String name, List<int> bytes) async {
  await File('${await probeFolder()}/$name').writeAsBytes(bytes);
}

/// The folder the speech models lie in: `--dart-define=PROBE_MODELS=<dir>`,
/// else `models/` in the application's support folder.
Future<String> modelFolder() async {
  const String given = String.fromEnvironment('PROBE_MODELS');
  if (given.isNotEmpty) {
    return given;
  }
  return '${(await getApplicationSupportDirectory()).path}/models';
}

/// Milliseconds spent downloading model files in this run.
int modelDownloadMs = 0;

/// Bytes of model files downloaded in this run.
int modelDownloadBytes = 0;

/// A model file as a path the engine opens; null when it is not there.
///
/// With `--dart-define=PROBE_MODEL_URL=<url>` a missing file is downloaded
/// from `<url>/<relative>` first (`tool/serve_models.py` serves a folder; an
/// Android emulator reaches the host as `10.0.2.2`).
Future<String?> modelFile(String relative) async {
  final String path = '${await modelFolder()}/$relative';
  final File file = File(path);
  if (file.existsSync()) {
    return path;
  }
  const String url = String.fromEnvironment('PROBE_MODEL_URL');
  if (url.isEmpty) {
    return null;
  }
  final Stopwatch clock = Stopwatch()..start();
  final HttpClient client = HttpClient();
  try {
    final HttpClientRequest request = await client.getUrl(
      Uri.parse('$url/$relative'),
    );
    final HttpClientResponse response = await request.close();
    if (response.statusCode != 200) {
      await response.drain<void>();
      return null;
    }
    await file.parent.create(recursive: true);
    final File partial = File('$path.part');
    final IOSink sink = partial.openWrite();
    await response.pipe(sink);
    await partial.rename(path);
    modelDownloadBytes += await file.length();
    return path;
  } finally {
    client.close();
    modelDownloadMs += clock.elapsedMilliseconds;
  }
}

/// Nothing to repair outside the browser.
Future<void> afterSherpaInit() async {}

/// A path given to the probe: an absolute one as it is, a relative one under
/// the application's temporary folder (on the iOS simulator and Android the
/// absolute path of that folder is only known once the app is installed),
/// and an `http(s)` URL downloaded into that folder first (a phone's release
/// build has no other way in: adb cannot write into its folders).
Future<String> localPath(String given) async {
  final String temp = (await getTemporaryDirectory()).path;
  if (given.startsWith('http://') || given.startsWith('https://')) {
    final File file = File('$temp/${Uri.parse(given).pathSegments.last}');
    final HttpClient client = HttpClient();
    try {
      final HttpClientResponse response = await (await client.getUrl(
        Uri.parse(given),
      )).close();
      if (response.statusCode != 200) {
        throw HttpException(
          'HTTP ${response.statusCode}',
          uri: Uri.parse(given),
        );
      }
      await response.pipe(file.openWrite());
    } finally {
      client.close();
    }
    return file.path;
  }
  if (given.startsWith('/') || given.contains(':')) {
    return given;
  }
  return '$temp/$given';
}

/// Speaker separation through the browser's JS layer: only on the web
/// (`probe_out_web.dart`); the native platforms use sherpa_onnx's Dart API.
Object? webDiarization(String segmentation, String embedding, int threads) =>
    null;

/// Not used outside the browser.
List<({double start, double end, int speaker})> webDiarizationProcess(
  Object diarization,
  Float32List samples,
) => throw UnsupportedError('only in the browser');

/// Not used outside the browser.
void webDiarizationFree(Object diarization) {}
