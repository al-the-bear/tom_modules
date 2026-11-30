import 'dart:js_interop';
import 'dart:typed_data';
import 'dart:js_interop_unsafe';
import 'dart:ui_web' as ui_web;

import 'package:flutter/services.dart';

import 'package:web/web.dart' as web;

/// The web has no folder: recordings are blobs and the report is printed.
Future<String> probeFolder() async => '';

Future<String?> writeReport(String name, String json) async => null;

String get platformName => 'web';

String get platformVersion => '';

int? get residentBytes => null;

void quit(int code) {}

Future<void> deleteFile(String path) async {}

final Map<String, String> _blobs = <String, String>{};

/// A bundled asset as something an extractor can open: a blob URL of its
/// content. The asset's own URL will not do: a `<video>` can only seek when
/// the server answers range requests, and Flutter's development server does
/// not.
Future<String> assetSource(String key) async {
  final String? known = _blobs[key];
  if (known != null) {
    return known;
  }
  final web.Response response = await web.window
      .fetch(ui_web.assetManager.getAssetUrl(key).toJS)
      .toDart;
  final web.Blob blob = await response.blob().toDart;
  return _blobs[key] = web.URL.createObjectURL(blob);
}

Future<int?> fileLength(String path) async => null;

bool fileExists(String path) => false;

Future<void> keepBytes(String name, List<int> bytes) async {}

/// Where the browser fetches the speech models from:
/// `--dart-define=PROBE_MODELS=<url>`, else a local server on port 8765
/// (`tool/serve_models.py`).
Future<String> modelFolder() async {
  const String given = String.fromEnvironment('PROBE_MODELS');
  return given.isNotEmpty ? given : 'http://localhost:8765';
}

final Map<String, String> _written = <String, String>{};

/// Fetches a model file and writes it into the engine's in-memory file
/// system (Emscripten's `FS`), where the engine opens it. Null when the
/// server does not have it.
Future<String?> modelFile(String relative) async {
  final String? known = _written[relative];
  if (known != null) {
    return known;
  }
  final Stopwatch clock = Stopwatch()..start();
  final web.Response response = await web.window
      .fetch('${await modelFolder()}/$relative'.toJS)
      .toDart;
  if (!response.ok) {
    return null;
  }
  final JSArrayBuffer bytes = await response.arrayBuffer().toDart;
  modelDownloadBytes += bytes.toDart.lengthInBytes;
  final JSObject fs = (globalContext.getProperty<JSObject>('Module'.toJS))
      .getProperty<JSObject>('FS'.toJS);
  final String path = '/models/$relative';
  final List<String> parts = path.split('/')..removeLast();
  String folder = '';
  for (final String part in parts.where((String p) => p.isNotEmpty)) {
    folder = '$folder/$part';
    try {
      fs.callMethod('mkdir'.toJS, folder.toJS);
    } on Object {
      // There already.
    }
  }
  fs.callMethod('writeFile'.toJS, path.toJS, JSUint8Array(bytes));
  modelDownloadMs += clock.elapsedMilliseconds;
  return _written[relative] = path;
}

int modelDownloadMs = 0;

int modelDownloadBytes = 0;

bool _repaired = false;

/// sherpa_onnx_web 2.0.3 evaluates its JS wrappers with an indirect `eval`,
/// where a `class` declaration stays local to that evaluation: its Dart
/// side then finds no `OfflineRecognizer`, `OfflineStream`, `CircularBuffer`,
/// `Vad` or `OfflineSpeakerDiarization` on `globalThis` and every recognizer
/// fails. The probe evaluates the wrappers it needs once more with each
/// class assigned to `globalThis`.
Future<void> afterSherpaInit() async {
  if (_repaired) {
    return;
  }
  final JSFunction eval = globalContext.getProperty<JSFunction>('eval'.toJS);
  for (final String name in <String>[
    'sherpa-onnx-asr.js',
    'sherpa-onnx-vad.js',
    'sherpa-onnx-speaker-diarization.js',
  ]) {
    final String source = await rootBundle.loadString(
      'packages/sherpa_onnx_web/assets/$name',
    );
    final String exported = source.replaceAllMapped(
      RegExp(r'^class (\w+) ', multiLine: true),
      (Match m) => 'globalThis.${m[1]} = class ${m[1]} ',
    );
    eval.callAsFunction(null, exported.toJS);
  }
  _repaired = true;
}

/// The browser has no files of its own: a path is passed on as it is.
Future<String> localPath(String given) async => given;

/// Speaker separation in the browser. sherpa_onnx 2.0.3's Dart layer refuses
/// `OfflineSpeakerDiarization` on the web, though its WebAssembly build holds
/// it and its `sherpa-onnx-speaker-diarization.js` wraps it: the probe calls
/// that class itself (made global by [afterSherpaInit]). Answers the JS
/// object, null when the class is missing.
JSObject? webDiarization(String segmentation, String embedding, int threads) {
  final JSFunction? type = globalContext.getProperty<JSFunction?>(
    'OfflineSpeakerDiarization'.toJS,
  );
  if (type == null) {
    return null;
  }
  final JSObject config =
      <String, Object?>{
            'segmentation': <String, Object?>{
              'pyannote': <String, Object?>{'model': segmentation},
              'numThreads': threads,
              'debug': 0,
            },
            'embedding': <String, Object?>{
              'model': embedding,
              'numThreads': threads,
              'debug': 0,
            },
            'clustering': <String, Object?>{
              'numClusters': -1,
              'threshold': 0.5,
            },
            'minDurationOn': 0.3,
            'minDurationOff': 0.5,
          }.jsify()!
          as JSObject;
  return type.callAsConstructor<JSObject>(
    config,
    globalContext.getProperty<JSObject>('Module'.toJS),
  );
}

/// Speaker turns of 16 kHz mono samples from [webDiarization]'s object.
List<({double start, double end, int speaker})> webDiarizationProcess(
  JSObject diarization,
  Float32List samples,
) {
  final JSArray<JSObject> found = diarization.callMethod<JSArray<JSObject>>(
    'process'.toJS,
    // A copy: the wrapper reads the whole underlying buffer of a view.
    Float32List.fromList(samples).toJS,
  );
  return <({double start, double end, int speaker})>[
    for (final JSObject s in found.toDart)
      (
        start: (s.getProperty<JSNumber>('start'.toJS)).toDartDouble,
        end: (s.getProperty<JSNumber>('end'.toJS)).toDartDouble,
        speaker: (s.getProperty<JSNumber>('speaker'.toJS)).toDartInt,
      ),
  ];
}

/// Frees [webDiarization]'s object.
void webDiarizationFree(JSObject diarization) {
  diarization.callMethod<JSAny?>('free'.toJS);
}
