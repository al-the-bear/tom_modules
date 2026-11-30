import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tom_media_extract_probe/tom_media_extract_probe.dart';

import 'analysis.dart';
import 'analysis_models.dart';
import 'probe_out.dart';
import 'report.dart';
import 'speech_engine.dart';
import 'transcript.dart';

/// The analysis fixtures: the speech fixtures of the transcript probe and
/// the generated music and test tone (`tool/make_analysis_fixtures.py`).
const List<String> analysisFixtures = <String>[
  'speech/en_clean.flac',
  'speech/en_noisy.flac',
  'speech/en_two.flac',
  'speech/de_clean.flac',
  'speech/de_noisy.flac',
  'speech/de_two.flac',
  'speech/en_clean.mp4',
  'speech/en_dialogue.flac',
  'music/m090_a_minor.flac',
  'music/m120_c_major.flac',
  'music/m140_e_major.flac',
  'music/tone_1k.flac',
];

/// A long file to stream through the pure-Dart analyses and the voice
/// activity detector (`tool/make_fixtures.sh long <out>` writes one hour):
/// an absolute path, one relative to the application's temporary folder, or
/// an `http(s)` URL, downloaded there first (not counted in the time).
const String _longFile = String.fromEnvironment('PROBE_LONG_FILE');

/// Parts to leave out, comma separated: `separation`, `tagging`,
/// `transcript`, or a fixture's name.
const String _skip = String.fromEnvironment('PROBE_SKIP');

const int _threads = int.fromEnvironment('PROBE_THREADS', defaultValue: 4);

const bool _exitWhenDone = bool.fromEnvironment('PROBE_EXIT');

bool _skipped(String part) => _skip.split(',').contains(part);

/// Seconds of sound read at a time when streaming.
const int chunkSeconds = 30;

/// Streams a source through the pure-Dart analyses at 48 kHz and,
/// optionally, the voice activity detector at 16 kHz, a chunk at a time.
Future<
  ({
    StreamingAnalyzer analyzer,
    List<Span>? speech,
    int pureMs,
    int vadMs,
    List<int> chunkMs,
  })
>
streamAnalysis(
  MediaExtract extract,
  String source,
  int durationMs, {
  required bool withSpeech,
}) async {
  final StreamingAnalyzer analyzer = StreamingAnalyzer(
    sampleRate: 48000,
    expectedSamples: durationMs * 48,
  );
  final SpeechDetector? detector = withSpeech
      ? await SpeechDetector.open()
      : null;
  final Stopwatch pure = Stopwatch();
  final Stopwatch vad = Stopwatch();
  // Milliseconds of sound each chunk actually brought.
  final List<int> chunkMs = <int>[];
  // Read until a chunk comes back short: the duration a platform reports is
  // not exact (Windows gives a FLAC file's in whole seconds, AVFoundation's
  // is longer than the samples), so it only sizes the displays.
  for (int at = 0; ; at += chunkSeconds * 1000) {
    const int length = chunkSeconds * 1000;
    pure.start();
    final Float32List block = toFloat(
      await extract.audioPcm(
        source,
        sampleRate: 48000,
        channels: 1,
        startMs: at,
        durationMs: length,
      ),
    );
    chunkMs.add(block.length ~/ 48);
    analyzer.add(block);
    pure.stop();
    // The end of the sound: a chunk clearly short. A chunk a few
    // milliseconds short is not the end (Android's AAC decoder drops some
    // after a seek); a file ending just inside a chunk brings an empty
    // chunk next.
    final bool last = block.length < length * 48 * 0.9;
    if (detector != null) {
      vad.start();
      detector.add(
        toFloat(
          await extract.audioPcm(
            source,
            sampleRate: 16000,
            channels: 1,
            startMs: at,
            durationMs: length,
          ),
        ),
      );
      vad.stop();
    }
    if (last) {
      break;
    }
  }
  analyzer.finish();
  return (
    analyzer: analyzer,
    speech: detector?.finish(),
    pureMs: pure.elapsedMilliseconds,
    vadMs: vad.elapsedMilliseconds,
    chunkMs: chunkMs,
  );
}

/// The speech marks of a fixture's reference values (`speech`).
List<Span> speechMarks(Map<String, Object?> truth) => <Span>[
  for (final List<Object?> s
      in ((truth['speech'] as List<Object?>?) ?? <Object?>[])
          .cast<List<Object?>>())
    (start: (s[0]! as num).toDouble(), end: (s[1]! as num).toDouble()),
];

/// The automated analysis run: every analysis over every fixture, measured
/// against the reference values beside each fixture.
class AnalysisAutoRun extends StatefulWidget {
  const AnalysisAutoRun({super.key});

  @override
  State<AnalysisAutoRun> createState() => _AnalysisAutoRunState();
}

class _AnalysisAutoRunState extends State<AnalysisAutoRun> {
  final List<String> _log = <String>[];
  final MediaExtract _extract = MediaExtract.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_run()));
  }

  void _say(String line) {
    debugPrint('PROBE_LOG $line');
    if (mounted) {
      setState(() => _log.add(line));
    }
  }

  double _round(double? v, [int digits = 1]) =>
      v == null ? double.nan : double.parse(v.toStringAsFixed(digits));

  Future<void> _run() async {
    final Map<String, Object?> report = <String, Object?>{
      'platform': platformName,
      'platformVersion': platformVersion,
      'web': kIsWeb,
      'threads': _threads,
      'started': DateTime.now().toIso8601String(),
      'aiDescription':
          'not measured: no tom_llm provider takes sound '
          '(WirePrompt carries text only)',
    };
    SpeakerSeparation? separation;
    SoundTagger? tagger;
    SherpaTranscriber? transcriber;
    // Each model on its own: one the platform lacks does not keep the others
    // from the run.
    final Map<String, String> modelErrors = <String, String>{};
    Future<T?> openModel<T>(String part, Future<T?> Function() open) async {
      if (_skipped(part)) {
        return null;
      }
      try {
        return await open();
      } on Object catch (error) {
        modelErrors[part] = '$error';
        _say('models: $part: $error');
        return null;
      }
    }

    separation = await openModel(
      'separation',
      () => SpeakerSeparation.open(threads: _threads),
    );
    tagger = await openModel(
      'tagging',
      () => SoundTagger.open(threads: _threads),
    );
    transcriber = await openModel('transcript', () async {
      for (final SpeechModel m in speechModels.reversed.where(
        (SpeechModel m) => m.name == 'whisper-tiny' || m.name == 'whisper-base',
      )) {
        final SherpaTranscriber? t = await SherpaTranscriber.open(
          m,
          threads: _threads,
        );
        if (t != null) {
          return t;
        }
      }
      return null;
    });
    report['models'] = <String, Object?>{
      'separation': separation != null,
      'tagging': tagger != null,
      'transcript': transcriber?.model.name,
      'downloadMs': modelDownloadMs,
      'downloadBytes': modelDownloadBytes,
      if (modelErrors.isNotEmpty) 'errors': modelErrors,
    };
    _say(
      'models: separation ${separation != null}, tagging ${tagger != null}, '
      'transcript ${transcriber?.model.name}',
    );

    final List<Map<String, Object?>> files = <Map<String, Object?>>[];
    for (final String name in analysisFixtures) {
      if (_skipped(name.split('/').last)) {
        continue;
      }
      try {
        files.add(await _fixture(name, separation, tagger, transcriber));
      } on Object catch (error) {
        files.add(<String, Object?>{'name': name, 'error': '$error'});
        _say('$name failed: $error');
      }
    }
    report['fixtures'] = files;
    if (_longFile.isNotEmpty) {
      report['long'] = await _long();
    }
    separation?.free();
    tagger?.free();
    transcriber?.free();
    report['finished'] = DateTime.now().toIso8601String();
    final String? path = await emitReport('analysis_report.json', report);
    _say('Done. ${path ?? ''}');
    if (_exitWhenDone) {
      quit(0);
    }
  }

  Future<Map<String, Object?>> _fixture(
    String name,
    SpeakerSeparation? separation,
    SoundTagger? tagger,
    SherpaTranscriber? transcriber,
  ) async {
    final String stem = name.substring(0, name.lastIndexOf('.'));
    final Map<String, Object?> truth = jsonDecode(
      await rootBundle.loadString('assets/$stem.json'),
    ) as Map<String, Object?>;
    final String source = await assetSource('assets/$name');
    final Map<String, Object?> info = await _extract.info(source);
    final int durationMs = (info['durationMs']! as num).toInt();
    final double minutes = durationMs / 60000;
    final Map<String, Object?> out = <String, Object?>{
      'name': name,
      'seconds': durationMs / 1000,
    };
    final bool speech = name.startsWith('speech/');
    final result = await streamAnalysis(
      _extract,
      source,
      durationMs,
      withSpeech: true,
    );
    final StreamingAnalyzer a = result.analyzer;
    final Map<String, Object?> ref = truth['loudness']! as Map<String, Object?>;
    out['pureMs'] = result.pureMs;
    out['pureMsPerMinute'] = (result.pureMs / minutes).round();
    out['chunkMs'] = result.chunkMs;
    out['levels'] = <String, Object?>{
      'peakDbfs': _round(a.peakDbfs),
      'rmsDbfs': _round(a.rmsDbfs),
      'integratedLufs': _round(a.loudness.integrated),
      'shortTermMaxLufs': _round(a.loudness.shortTermMax),
      'rangeLu': _round(a.loudness.range),
      'reference': ref,
      'integratedError': _round(
        (a.loudness.integrated ?? 0) - (ref['integratedLufs']! as num),
        2,
      ),
      'rangeError': _round(
        (a.loudness.range ?? 0) - (ref['rangeLu']! as num),
        2,
      ),
    };
    out['display'] = <String, Object?>{
      'waveformBuckets': a.waveformMax.length,
      'spectrogramColumns': a.spectrogram.length,
      'spectrogramBands': a.spectrogram.isEmpty
          ? 0
          : a.spectrogram.first.length,
    };
    final double? tempo = a.tempo();
    final ({String key, double correlation})? key = a.key();
    out['music'] = <String, Object?>{
      'tempo': _round(tempo),
      'key': key?.key,
      'keyCorrelation': _round(key?.correlation, 2),
      if (truth['bpm'] != null) 'referenceBpm': truth['bpm'],
      if (truth['key'] != null) 'referenceKey': truth['key'],
    };
    _say(
      '$name: ${a.seconds.toStringAsFixed(1)} s in ${result.pureMs} ms; '
      'I ${_round(a.loudness.integrated)} LUFS (ref ${ref['integratedLufs']}), '
      'LRA ${_round(a.loudness.range)} (ref ${ref['rangeLu']}), '
      'tempo ${_round(tempo)}${truth['bpm'] == null ? '' : ' (ref ${truth['bpm']})'}, '
      'key ${key?.key}${truth['key'] == null ? '' : ' (ref ${truth['key']})'}; '
      'chunks ${result.chunkMs.join('+')} ms of $durationMs',
    );

    final List<Span>? found = result.speech;
    if (found != null) {
      final List<Span> marked = speechMarks(truth);
      final agreement = spanAgreement(found, marked, durationMs / 1000);
      out['speech'] = <String, Object?>{
        'ms': result.vadMs,
        'msPerMinute': (result.vadMs / minutes).round(),
        'segments': found.length,
        'speechSeconds': _round(
          found.fold<double>(0, (double s, Span x) => s + x.end - x.start),
        ),
        if (marked.isNotEmpty) ...<String, Object?>{
          'precision': _round(agreement.precision, 3),
          'recall': _round(agreement.recall, 3),
          'f1': _round(agreement.f1, 3),
        },
      };
      _say(
        '$name speech: ${found.length} stretches in ${result.vadMs} ms'
        '${marked.isEmpty ? '' : ', F1 ${_round(agreement.f1, 3)} '
                  '(precision ${_round(agreement.precision, 3)}, recall '
                  '${_round(agreement.recall, 3)})'}',
      );
    }

    if (speech && (separation != null || tagger != null)) {
      final Stopwatch clock = Stopwatch()..start();
      final samples = toFloat(
        await _extract.audioPcm(source, sampleRate: 16000, channels: 1),
      );
      out['decode16kMs'] = clock.elapsedMilliseconds;
      if (separation != null && !name.endsWith('noisy.flac')) {
        out['speakers'] = await _speakers(
          name,
          samples,
          truth,
          separation,
          transcriber,
          minutes,
        );
      }
      if (tagger != null) {
        out['tags'] = _tags(name, samples, tagger, minutes);
      }
    } else if (tagger != null) {
      final samples = toFloat(
        await _extract.audioPcm(source, sampleRate: 16000, channels: 1),
      );
      out['tags'] = _tags(name, samples, tagger, minutes);
    }
    return out;
  }

  Map<String, Object?> _tags(
    String name,
    Float32List samples,
    SoundTagger tagger,
    double minutes,
  ) {
    final Stopwatch clock = Stopwatch()..start();
    final List<({String name, double probability})> tags = tagger.tag(samples);
    final int ms = clock.elapsedMilliseconds;
    _say(
      '$name tags in $ms ms: '
      '${tags.map((t) => '${t.name} ${t.probability.toStringAsFixed(2)}').join(', ')}',
    );
    return <String, Object?>{
      'ms': ms,
      'msPerMinute': (ms / minutes).round(),
      'top': <Map<String, Object?>>[
        for (final t in tags)
          <String, Object?>{'name': t.name, 'p': _round(t.probability, 3)},
      ],
    };
  }

  Future<Map<String, Object?>> _speakers(
    String name,
    Float32List samples,
    Map<String, Object?> truth,
    SpeakerSeparation separation,
    SherpaTranscriber? transcriber,
    double minutes,
  ) async {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final Stopwatch clock = Stopwatch()..start();
    final turns = separation.process(samples);
    final int ms = clock.elapsedMilliseconds;
    final List<({double start, double end, String speaker})> marked =
        <({double start, double end, String speaker})>[
          for (final Map<String, Object?> s
              in (truth['sentences']! as List<Object?>)
                  .cast<Map<String, Object?>>())
            (
              start: (s['start']! as num).toDouble(),
              end: (s['end']! as num).toDouble(),
              speaker: (s['voice'] ?? s['speaker'])! as String,
            ),
        ];
    final double seconds = samples.length / 16000;
    final error = diarizationError(turns, marked, speechMarks(truth), seconds);
    final int truthSpeakers = marked.map((m) => m.speaker).toSet().length;
    final Map<String, Object?> out = <String, Object?>{
      'ms': ms,
      'msPerMinute': (ms / minutes).round(),
      'turns': turns.length,
      'speakersFound': error.speakersFound,
      'speakersMarked': truthSpeakers,
      'der': _round(error.der, 3),
    };
    _say(
      '$name speakers in $ms ms: ${error.speakersFound} found '
      '($truthSpeakers marked), ${turns.length} turns, '
      'DER ${(error.der * 100).toStringAsFixed(1)} %',
    );
    // Joined with the transcript: each segment takes the speaker it
    // overlaps most, checked against the marked speaker at its middle.
    if (transcriber != null) {
      final Transcript transcript = transcriber.transcribe(samples);
      int right = 0;
      final List<String> lines = <String>[];
      for (final TranscriptSegment s in transcript.segments) {
        final double a = s.start.inMilliseconds / 1000;
        final double b = s.end.inMilliseconds / 1000;
        int? best;
        double most = 0;
        for (final t in turns) {
          final double o =
              (b < t.end ? b : t.end) - (a > t.start ? a : t.start);
          if (o > most) {
            most = o;
            best = t.speaker;
          }
        }
        final double middle = (a + b) / 2;
        String? marker;
        for (final m in marked) {
          if (middle >= m.start && middle < m.end) {
            marker = m.speaker;
          }
        }
        if (best != null && error.mapping[best] == marker) {
          right++;
        }
        lines.add('S${best ?? '?'}: ${s.text}');
      }
      out['transcriptSegments'] = transcript.segments.length;
      out['transcriptSegmentsRightSpeaker'] = right;
      out['joined'] = lines;
      _say(
        '$name joined: $right of ${transcript.segments.length} transcript '
        'segments carry the right speaker',
      );
    }
    return out;
  }

  Future<Map<String, Object?>> _long() async {
    final String file = await localPath(_longFile);
    final Map<String, Object?> out = <String, Object?>{'file': file};
    try {
      final Map<String, Object?> info = await _extract.info(file);
      final int durationMs = (info['durationMs']! as num).toInt();
      final int before = residentBytes ?? 0;
      // The peak while it runs: the resident size after it can be lower than
      // before, the speaker models of the fixtures being freed meanwhile.
      int peak = before;
      final Timer sampler = Timer.periodic(
        const Duration(milliseconds: 250),
        (_) => peak = math.max(peak, residentBytes ?? 0),
      );
      final Stopwatch clock = Stopwatch()..start();
      final result = await streamAnalysis(
        _extract,
        file,
        durationMs,
        withSpeech: true,
      );
      sampler.cancel();
      final StreamingAnalyzer a = result.analyzer;
      out['seconds'] = durationMs / 1000;
      out['analysedSeconds'] = _round(a.seconds);
      out['chunks'] = result.chunkMs.length;
      // The lengths of the chunks before the last that came back short.
      out['shortChunks'] = <int>[
        for (int i = 0; i < result.chunkMs.length - 1; i++)
          if (result.chunkMs[i] < chunkSeconds * 1000 - 1) result.chunkMs[i],
      ];
      out['ms'] = clock.elapsedMilliseconds;
      out['pureMs'] = result.pureMs;
      out['vadMs'] = result.vadMs;
      out['rssBeforeBytes'] = before;
      out['rssPeakGrowthBytes'] = peak - before;
      out['integratedLufs'] = _round(a.loudness.integrated);
      out['waveformBuckets'] = a.waveformMax.length;
      out['spectrogramColumns'] = a.spectrogram.length;
      out['speechSegments'] = result.speech?.length;
      _say(
        'long: ${(durationMs / 60000).toStringAsFixed(0)} min '
        '(${(a.seconds / 60).toStringAsFixed(1)} min analysed in '
        '${result.chunkMs.length} chunks) in '
        '${clock.elapsedMilliseconds} ms (analyses ${result.pureMs} ms, '
        'speech ${result.vadMs} ms), peak memory +'
        '${((peak - before) / 1048576).toStringAsFixed(1)} MB',
      );
    } on Object catch (error) {
      out['error'] = '$error';
      _say('long failed: $error');
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Analysis: automated run')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: <Widget>[for (final String line in _log) Text(line)],
      ),
    );
  }
}
