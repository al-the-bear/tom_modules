import 'dart:typed_data';

import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import 'probe_out.dart';
import 'transcript.dart';

/// A speech model of sherpa-onnx's releases, unpacked into the model folder
/// (`asr-models` release of k2-fsa/sherpa-onnx; `tool/fetch_speech_models.sh`).
class SpeechModel {
  const SpeechModel.whisper(this.name, this.folder, String size)
    : kind = 'whisper',
      _size = size;

  const SpeechModel.transducer(this.name, this.folder)
    : kind = 'nemo_transducer',
      _size = '';

  final String name;
  final String folder;
  final String kind;
  final String _size;

  /// The files the engine opens, relative to the model folder.
  List<String> get modelFiles => kind == 'whisper'
      ? <String>[
          '$folder/$_size-encoder.int8.onnx',
          '$folder/$_size-decoder.int8.onnx',
          '$folder/$_size-tokens.txt',
        ]
      : <String>[
          '$folder/encoder.int8.onnx',
          '$folder/decoder.int8.onnx',
          '$folder/joiner.int8.onnx',
          '$folder/tokens.txt',
        ];

  /// Model licence, as its publisher states it.
  String get licence => kind == 'whisper' ? 'MIT' : 'CC-BY-4.0';
}

const List<SpeechModel> speechModels = <SpeechModel>[
  SpeechModel.whisper('whisper-tiny', 'sherpa-onnx-whisper-tiny', 'tiny'),
  SpeechModel.whisper('whisper-base', 'sherpa-onnx-whisper-base', 'base'),
  SpeechModel.whisper('whisper-small', 'sherpa-onnx-whisper-small', 'small'),
  SpeechModel.transducer(
    'parakeet-v3',
    'sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8',
  ),
];

/// The voice activity detector that cuts long sound into segments.
const String vadFile = 'silero_vad.onnx';

bool _initialized = false;

/// Loads sherpa-onnx once (and repairs its web half, see `afterSherpaInit`).
Future<void> initSherpa() => _init();

Future<void> _init() async {
  if (!_initialized) {
    await sherpa.initBindingsAsync();
    await afterSherpaInit();
    _initialized = true;
  }
}

/// A loaded model: voice activity detection cuts the sound into segments of
/// speech, the recognizer transcribes each.
class SherpaTranscriber {
  SherpaTranscriber._(this.model, this._recognizer, this._vadPath);

  final SpeechModel model;
  final sherpa.OfflineRecognizer _recognizer;
  final String _vadPath;

  /// Opens [model]; null when its files are not in the model folder.
  static Future<SherpaTranscriber?> open(
    SpeechModel model, {
    int threads = 2,
  }) async {
    await _init();
    final List<String> paths = <String>[];
    for (final String file in <String>[...model.modelFiles, vadFile]) {
      final String? path = await modelFile(file);
      if (path == null) {
        return null;
      }
      paths.add(path);
    }
    final sherpa.OfflineModelConfig config = model.kind == 'whisper'
        ? sherpa.OfflineModelConfig(
            whisper: sherpa.OfflineWhisperModelConfig(
              encoder: paths[0],
              decoder: paths[1],
              enableTokenTimestamps: true,
            ),
            tokens: paths[2],
            numThreads: threads,
            debug: false,
          )
        : sherpa.OfflineModelConfig(
            transducer: sherpa.OfflineTransducerModelConfig(
              encoder: paths[0],
              decoder: paths[1],
              joiner: paths[2],
            ),
            tokens: paths[3],
            modelType: 'nemo_transducer',
            numThreads: threads,
            debug: false,
          );
    final sherpa.OfflineRecognizer recognizer = sherpa.OfflineRecognizer(
      sherpa.OfflineRecognizerConfig(model: config),
    );
    return SherpaTranscriber._(model, recognizer, paths.last);
  }

  /// Transcribes 16 kHz mono samples.
  Transcript transcribe(Float32List samples) {
    final sherpa.VoiceActivityDetector vad = sherpa.VoiceActivityDetector(
      config: sherpa.VadModelConfig(
        sileroVad: sherpa.SileroVadModelConfig(
          model: _vadPath,
          minSilenceDuration: 0.4,
          maxSpeechDuration: 25,
        ),
        numThreads: 1,
        debug: false,
      ),
      bufferSizeInSeconds: samples.length / 16000 + 30,
    );
    final List<TranscriptSegment> segments = <TranscriptSegment>[];
    String? language;
    void drain() {
      while (!vad.isEmpty()) {
        final sherpa.SpeechSegment piece = vad.front();
        vad.pop();
        // The detector reports speech a little late and stops a little
        // early: a quarter second more on each side keeps first and last
        // syllables.
        const int pad = 4000;
        final int from = (piece.start - pad).clamp(0, samples.length);
        final int to = (piece.start + piece.samples.length + pad).clamp(
          from,
          samples.length,
        );
        final ({TranscriptSegment segment, String language}) result =
            _recognize(Float32List.fromList(samples.sublist(from, to)), from);
        if (!_isNoiseLabel(result.segment.text)) {
          segments.add(result.segment);
        }
        if (result.language.isNotEmpty) {
          language ??= result.language;
        }
      }
    }

    const int window = 512;
    for (int at = 0; at + window <= samples.length; at += window) {
      // A copy, not a view: sherpa_onnx 2.0.3's web half hands the whole
      // underlying buffer to the engine and ignores a view's offset.
      vad.acceptWaveform(
        Float32List.fromList(samples.sublist(at, at + window)),
      );
      drain();
    }
    vad.flush();
    drain();
    vad.free();
    return Transcript(
      engine: 'sherpa-onnx ${model.name}',
      language: language,
      segments: segments,
    );
  }

  ({TranscriptSegment segment, String language}) _recognize(
    Float32List samples,
    int startSample,
  ) {
    final sherpa.OfflineStream stream = _recognizer.createStream();
    stream.acceptWaveform(samples: samples, sampleRate: 16000);
    _recognizer.decode(stream);
    final sherpa.OfflineRecognizerResult result = _recognizer.getResult(stream);
    stream.free();
    final double offset = startSample / 16000;
    final Duration start = _seconds(offset);
    final Duration end = _seconds(offset + samples.length / 16000);
    return (
      segment: TranscriptSegment(
        start: start,
        end: end,
        text: result.text.trim(),
        words: _words(result.tokens, result.timestamps, offset),
      ),
      language: result.lang.replaceAll(RegExp(r'[<|>]'), ''),
    );
  }

  /// Whisper writes what it hears in a stretch without words as a label:
  /// `(static)`, `[BLANK_AUDIO]`, `(music)`. Such a segment is dropped.
  static bool _isNoiseLabel(String text) {
    final String t = text.trim();
    return t.isEmpty || RegExp(r'^[\(\[][^\)\]]*[\)\]]?[.!]?$').hasMatch(t);
  }

  /// Words from tokens: a token beginning with a space (Whisper) or `▁`
  /// (SentencePiece) starts a word; the word starts at its first token.
  static List<TranscriptWord> _words(
    List<String> tokens,
    List<double> times,
    double offset,
  ) {
    if (tokens.isEmpty || times.length != tokens.length) {
      return const <TranscriptWord>[];
    }
    final List<TranscriptWord> words = <TranscriptWord>[];
    final StringBuffer word = StringBuffer();
    double? start;
    void close(double? end) {
      final String text = word.toString().trim();
      if (text.isNotEmpty && start != null) {
        words.add(
          TranscriptWord(
            text: text,
            start: _seconds(offset + start!),
            end: end == null ? null : _seconds(offset + end),
          ),
        );
      }
      word.clear();
      start = null;
    }

    for (int i = 0; i < tokens.length; i++) {
      final String token = tokens[i];
      if (token.startsWith('<|') || token.startsWith('[')) {
        continue;
      }
      if (token.startsWith(' ') || token.startsWith('▁')) {
        close(times[i]);
      }
      start ??= times[i];
      word.write(token.replaceAll('▁', ' '));
    }
    close(null);
    return words;
  }

  void free() => _recognizer.free();
}

Duration _seconds(double seconds) =>
    Duration(microseconds: (seconds * 1000000).round());

/// 16-bit samples as floats in -1..1.
Float32List toFloat(Uint8List pcm) {
  final ByteData data = ByteData.sublistView(pcm);
  final Float32List out = Float32List(pcm.lengthInBytes ~/ 2);
  for (int i = 0; i < out.length; i++) {
    out[i] = data.getInt16(i * 2, Endian.little) / 32768;
  }
  return out;
}
