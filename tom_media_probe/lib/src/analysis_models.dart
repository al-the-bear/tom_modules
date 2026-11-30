import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import 'probe_out.dart';
import 'speech_engine.dart' show initSherpa, vadFile;

/// The model files of the analyses over sherpa-onnx, relative to the model
/// folder (`tool/fetch_analysis_models.sh`).
const String segmentationModel =
    'sherpa-onnx-pyannote-segmentation-3-0/model.int8.onnx';
const String embeddingModel =
    '3dspeaker_speech_campplus_sv_en_voxceleb_16k.onnx';
const String taggingModel =
    'sherpa-onnx-ced-mini-audio-tagging-2024-04-19/model.int8.onnx';
const String taggingLabels =
    'sherpa-onnx-ced-mini-audio-tagging-2024-04-19/class_labels_indices.csv';

/// A stretch of time, in seconds.
typedef Span = ({double start, double end});

/// Speech stretches by the Silero voice activity detector, fed in blocks
/// (16 kHz mono) so that a long file need not be held.
class SpeechDetector {
  SpeechDetector._(this._vad);

  final sherpa.VoiceActivityDetector _vad;
  final List<Span> spans = <Span>[];

  static Future<SpeechDetector?> open() async {
    await initSherpa();
    final String? path = await modelFile(vadFile);
    if (path == null) {
      return null;
    }
    return SpeechDetector._(
      sherpa.VoiceActivityDetector(
        config: sherpa.VadModelConfig(
          sileroVad: sherpa.SileroVadModelConfig(
            model: path,
            minSilenceDuration: 0.3,
            minSpeechDuration: 0.1,
            maxSpeechDuration: 30,
          ),
          numThreads: 1,
          debug: false,
        ),
        bufferSizeInSeconds: 60,
      ),
    );
  }

  void add(Float32List block) {
    const int window = 512;
    for (int at = 0; at + window <= block.length; at += window) {
      // A copy: the web half of sherpa_onnx 2.0.3 ignores a view's offset.
      _vad.acceptWaveform(Float32List.fromList(block.sublist(at, at + window)));
      _drain();
    }
  }

  void _drain() {
    while (!_vad.isEmpty()) {
      final sherpa.SpeechSegment s = _vad.front();
      _vad.pop();
      spans.add((
        start: s.start / 16000,
        end: (s.start + s.samples.length) / 16000,
      ));
    }
  }

  List<Span> finish() {
    _vad.flush();
    _drain();
    _vad.free();
    return spans;
  }
}

/// Who speaks when: pyannote's segmentation model and a speaker embedding
/// (3D-Speaker CAM++), clustered by sherpa-onnx. Needs the whole sound. In
/// the browser through sherpa-onnx's JS wrapper ([webDiarization]), whose
/// Dart layer refuses it there.
class SpeakerSeparation {
  SpeakerSeparation._(this._diarization, this._web);

  final sherpa.OfflineSpeakerDiarization? _diarization;
  final Object? _web;

  static Future<SpeakerSeparation?> open({int threads = 2}) async {
    await initSherpa();
    final String? segmentation = await modelFile(segmentationModel);
    final String? embedding = await modelFile(embeddingModel);
    if (segmentation == null || embedding == null) {
      return null;
    }
    if (kIsWeb) {
      final Object? web = webDiarization(segmentation, embedding, threads);
      return web == null ? null : SpeakerSeparation._(null, web);
    }
    return SpeakerSeparation._(
      sherpa.OfflineSpeakerDiarization(
        sherpa.OfflineSpeakerDiarizationConfig(
          segmentation: sherpa.OfflineSpeakerSegmentationModelConfig(
            pyannote: sherpa.OfflineSpeakerSegmentationPyannoteModelConfig(
              model: segmentation,
            ),
            numThreads: threads,
            debug: false,
          ),
          embedding: sherpa.SpeakerEmbeddingExtractorConfig(
            model: embedding,
            numThreads: threads,
            debug: false,
          ),
          clustering: const sherpa.FastClusteringConfig(threshold: 0.5),
        ),
      ),
      null,
    );
  }

  /// Speaker turns of 16 kHz mono samples: start, end and a speaker number.
  List<({double start, double end, int speaker})> process(Float32List samples) {
    final Object? web = _web;
    if (web != null) {
      return webDiarizationProcess(web as dynamic, samples);
    }
    return <({double start, double end, int speaker})>[
      for (final sherpa.OfflineSpeakerDiarizationSegment s
          in _diarization!.process(samples: samples))
        (start: s.start, end: s.end, speaker: s.speaker),
    ];
  }

  void free() {
    final Object? web = _web;
    if (web != null) {
      webDiarizationFree(web as dynamic);
    } else {
      _diarization!.free();
    }
  }
}

/// Sound events by name (AudioSet's 527 classes) from CED mini; not
/// available in sherpa-onnx's web build.
class SoundTagger {
  SoundTagger._(this._tagger);

  final sherpa.AudioTagging _tagger;

  static Future<SoundTagger?> open({int threads = 2}) async {
    if (kIsWeb) {
      return null;
    }
    await initSherpa();
    final String? model = await modelFile(taggingModel);
    final String? labels = await modelFile(taggingLabels);
    if (model == null || labels == null) {
      return null;
    }
    return SoundTagger._(
      sherpa.AudioTagging(
        config: sherpa.AudioTaggingConfig(
          model: sherpa.AudioTaggingModelConfig(
            ced: model,
            numThreads: threads,
            debug: false,
          ),
          labels: labels,
        ),
      ),
    );
  }

  /// The [top] most likely events with their probability. CED takes at most
  /// ten seconds at once (its position table), so a longer sound is tagged in
  /// ten-second windows and each event keeps its highest probability.
  List<({String name, double probability})> tag(
    Float32List samples, {
    int top = 5,
  }) {
    const int window = 10 * 16000;
    final Map<String, double> best = <String, double>{};
    for (int at = 0; at < samples.length; at += window) {
      final int end = math.min(at + window, samples.length);
      if (end - at < 16000 && at > 0) {
        break;
      }
      final sherpa.OfflineStream stream = _tagger.createStream();
      stream.acceptWaveform(
        samples: Float32List.fromList(samples.sublist(at, end)),
        sampleRate: 16000,
      );
      for (final sherpa.AudioEvent e in _tagger.compute(
        stream: stream,
        topK: top,
      )) {
        best[e.name] = math.max(best[e.name] ?? 0, e.prob);
      }
      stream.free();
    }
    final List<MapEntry<String, double>> sorted = best.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return <({String name, double probability})>[
      for (final MapEntry<String, double> e in sorted.take(top))
        (name: e.key, probability: e.value),
    ];
  }

  void free() => _tagger.free();
}

/// Frame-level agreement (10 ms frames) of detected stretches with marked
/// ones: precision, recall and their F1.
({double precision, double recall, double f1}) spanAgreement(
  List<Span> found,
  List<Span> marked,
  double seconds,
) {
  final int n = (seconds * 100).ceil();
  final Uint8List a = Uint8List(n);
  final Uint8List b = Uint8List(n);
  void fill(Uint8List into, List<Span> spans) {
    for (final Span s in spans) {
      for (int i = (s.start * 100).floor(); i < (s.end * 100).ceil(); i++) {
        if (i >= 0 && i < n) {
          into[i] = 1;
        }
      }
    }
  }

  fill(a, found);
  fill(b, marked);
  int both = 0, onlyFound = 0, onlyMarked = 0;
  for (int i = 0; i < n; i++) {
    if (a[i] == 1 && b[i] == 1) {
      both++;
    } else if (a[i] == 1) {
      onlyFound++;
    } else if (b[i] == 1) {
      onlyMarked++;
    }
  }
  final double precision = both + onlyFound == 0
      ? 0
      : both / (both + onlyFound);
  final double recall = both + onlyMarked == 0 ? 0 : both / (both + onlyMarked);
  return (
    precision: precision,
    recall: recall,
    f1: precision + recall == 0
        ? 0
        : 2 * precision * recall / (precision + recall),
  );
}

/// The diarization error rate over 10 ms frames, without a collar: missed
/// speech, false alarm and wrong speaker, over the marked speech. Found
/// speakers are mapped to marked ones by largest overlap.
({double der, int speakersFound, Map<int, String> mapping}) diarizationError(
  List<({double start, double end, int speaker})> found,
  List<({double start, double end, String speaker})> marked,
  List<Span> speech,
  double seconds,
) {
  final int n = (seconds * 100).ceil();
  final List<String?> truth = List<String?>.filled(n, null);
  for (final Span s in speech) {
    for (int i = (s.start * 100).floor(); i < (s.end * 100).ceil(); i++) {
      if (i < 0 || i >= n) {
        continue;
      }
      for (final m in marked) {
        if (i >= m.start * 100 && i < m.end * 100) {
          truth[i] = m.speaker;
        }
      }
    }
  }
  final List<int?> hyp = List<int?>.filled(n, null);
  for (final f in found) {
    for (int i = (f.start * 100).floor(); i < (f.end * 100).ceil(); i++) {
      if (i >= 0 && i < n) {
        hyp[i] = f.speaker;
      }
    }
  }
  final Map<(int, String), int> overlap = <(int, String), int>{};
  for (int i = 0; i < n; i++) {
    final int? h = hyp[i];
    final String? t = truth[i];
    if (h != null && t != null) {
      overlap[(h, t)] = (overlap[(h, t)] ?? 0) + 1;
    }
  }
  final List<MapEntry<(int, String), int>> pairs = overlap.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  final Map<int, String> mapping = <int, String>{};
  final Set<String> taken = <String>{};
  for (final MapEntry<(int, String), int> p in pairs) {
    if (!mapping.containsKey(p.key.$1) && !taken.contains(p.key.$2)) {
      mapping[p.key.$1] = p.key.$2;
      taken.add(p.key.$2);
    }
  }
  int speechFrames = 0, missed = 0, falseAlarm = 0, confusion = 0;
  for (int i = 0; i < n; i++) {
    final String? t = truth[i];
    final int? h = hyp[i];
    if (t != null) {
      speechFrames++;
      if (h == null) {
        missed++;
      } else if (mapping[h] != t) {
        confusion++;
      }
    } else if (h != null) {
      falseAlarm++;
    }
  }
  return (
    der: speechFrames == 0
        ? 0
        : (missed + falseAlarm + confusion) / speechFrames,
    speakersFound: found.map((f) => f.speaker).toSet().length,
    mapping: mapping,
  );
}
