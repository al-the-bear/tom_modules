import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:record/record.dart';
import 'package:tom_media_extract_probe/tom_media_extract_probe.dart';

import 'probe_out.dart';
import 'report.dart';
import 'speech_engine.dart';
import 'transcript.dart';

/// The speech fixtures of `assets/speech/` (`tool/make_speech_fixtures.py`):
/// 16 kHz mono FLAC, the reference text beside each, and one video.
const List<String> speechFixtures = <String>[
  'en_clean.flac',
  'en_noisy.flac',
  'en_two.flac',
  'de_clean.flac',
  'de_noisy.flac',
  'de_two.flac',
  'en_clean.mp4',
];

/// The engines to run, comma separated (`whisper-tiny`, …, `parakeet-v3`,
/// `platform`); empty runs every model found and the platform's recognizer.
const String _engines = String.fromEnvironment('PROBE_ENGINES');

/// Threads the on-device engine may use.
const int _threads = int.fromEnvironment('PROBE_THREADS', defaultValue: 4);

/// Parts to leave out, comma separated: `recorded`, or a fixture's name.
const String _skip = String.fromEnvironment('PROBE_SKIP');

const bool _exitWhenDone = bool.fromEnvironment('PROBE_EXIT');

bool _wanted(String engine) =>
    _engines.isEmpty || _engines.split(',').contains(engine);

bool _skipped(String part) => _skip.split(',').contains(part);

String fixtureStem(String name) => name.substring(0, name.lastIndexOf('.'));

/// The automated transcript run: every engine over every fixture, measured.
class TranscriptAutoRun extends StatefulWidget {
  const TranscriptAutoRun({super.key});

  @override
  State<TranscriptAutoRun> createState() => _TranscriptAutoRunState();
}

class _TranscriptAutoRunState extends State<TranscriptAutoRun> {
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

  Future<void> _run() async {
    final Map<String, Object?> report = <String, Object?>{
      'platform': platformName,
      'platformVersion': platformVersion,
      'web': kIsWeb,
      'threads': _threads,
      'started': DateTime.now().toIso8601String(),
      'modelFolder': await modelFolder(),
    };
    // The sound of every fixture, decoded once.
    final Map<String, Float32List> sounds = <String, Float32List>{};
    final Map<String, String> references = <String, String>{};
    final Map<String, List<double>> starts = <String, List<double>>{};
    final Map<String, String> sources = <String, String>{};
    for (final String name in speechFixtures) {
      if (_skipped(name)) {
        continue;
      }
      final String stem = fixtureStem(name);
      try {
        final String source = await assetSource('assets/speech/$name');
        final Stopwatch clock = Stopwatch()..start();
        sounds[name] = toFloat(
          await _extract.audioPcm(source, sampleRate: 16000, channels: 1),
        );
        sources[name] = source;
        references[name] = await rootBundle.loadString(
          'assets/speech/$stem.txt',
        );
        final Map<String, Object?> spans = jsonDecode(
          await rootBundle.loadString('assets/speech/$stem.json'),
        ) as Map<String, Object?>;
        starts[name] = <double>[
          for (final Object? s in spans['sentences']! as List<Object?>)
            ((s! as Map<String, Object?>)['start']! as num).toDouble(),
        ];
        _say(
          '$name: ${(sounds[name]!.length / 16000).toStringAsFixed(1)} s '
          'decoded in ${clock.elapsedMilliseconds} ms',
        );
      } on Object catch (error) {
        _say('$name cannot be read: $error');
      }
    }

    final List<Map<String, Object?>> engines = <Map<String, Object?>>[];
    for (final SpeechModel model in speechModels) {
      if (_wanted(model.name)) {
        engines.add(await _model(model, sounds, references, starts));
      }
    }
    if (_wanted('platform') && !kIsWeb) {
      engines.add(await _platform(sources, references));
    }
    report['engines'] = engines;
    if (!_skipped('recorded')) {
      report['recorded'] = await _recorded();
    }
    report['finished'] = DateTime.now().toIso8601String();
    final String? path = await emitReport('transcript_report.json', report);
    _say('Done. ${path ?? ''}');
    if (_exitWhenDone) {
      quit(0);
    }
  }

  Future<Map<String, Object?>> _model(
    SpeechModel model,
    Map<String, Float32List> sounds,
    Map<String, String> references,
    Map<String, List<double>> starts,
  ) async {
    final Map<String, Object?> out = <String, Object?>{
      'engine': 'sherpa-onnx',
      'model': model.name,
      'licence': model.licence,
    };
    final int before = residentBytes ?? 0;
    final int downloadMs = modelDownloadMs;
    final int downloadBytes = modelDownloadBytes;
    final Stopwatch clock = Stopwatch()..start();
    SherpaTranscriber? engine;
    try {
      engine = await SherpaTranscriber.open(model, threads: _threads);
    } on Object catch (error) {
      out['error'] = 'open: $error';
      _say('${model.name} cannot be opened: $error');
      return out;
    }
    if (engine == null) {
      out['error'] = 'not in the model folder';
      _say('${model.name}: not in the model folder');
      return out;
    }
    out['downloadMs'] = modelDownloadMs - downloadMs;
    out['downloadBytes'] = modelDownloadBytes - downloadBytes;
    out['loadMs'] = clock.elapsedMilliseconds - (modelDownloadMs - downloadMs);
    out['rssAfterLoadBytes'] = (residentBytes ?? 0) - before;
    final List<Map<String, Object?>> runs = <Map<String, Object?>>[];
    for (final MapEntry<String, Float32List> sound in sounds.entries) {
      final Map<String, Object?> run = <String, Object?>{'fixture': sound.key};
      // Let the screen paint the last line before the engine blocks it.
      await Future<void>.delayed(const Duration(milliseconds: 20));
      clock
        ..reset()
        ..start();
      final Transcript transcript = engine.transcribe(sound.value);
      final int ms = clock.elapsedMilliseconds;
      final double seconds = sound.value.length / 16000;
      final ({double wer, int errors, int words}) wer = wordErrorRate(
        references[sound.key]!,
        transcript.toPlainText(),
      );
      run['ms'] = ms;
      run['rtf'] = double.parse((ms / 1000 / seconds).toStringAsFixed(3));
      run['wer'] = double.parse(wer.wer.toStringAsFixed(3));
      run['errors'] = wer.errors;
      run['referenceWords'] = wer.words;
      run['language'] = transcript.language;
      run['segments'] = transcript.segments.length;
      run['wordTimes'] = transcript.segments.fold<int>(
        0,
        (int n, TranscriptSegment s) => n + s.words.length,
      );
      run['startError'] = _startError(transcript, starts[sound.key]!);
      run['text'] = transcript.toPlainText();
      if (sound.key == 'en_two.flac' && model.name == 'whisper-base') {
        run['srt'] = transcript.toSrt();
        run['vtt'] = transcript.toVtt();
        run['json'] = transcript.toJson();
      }
      runs.add(run);
      _say(
        '${model.name} ${sound.key}: WER ${(wer.wer * 100).toStringAsFixed(1)} % '
        '(${wer.errors}/${wer.words}), RTF ${run['rtf']}, '
        '${transcript.segments.length} segments, language ${transcript.language}, '
        '${run['wordTimes']} word times',
      );
    }
    out['rssAfterRunsBytes'] = (residentBytes ?? 0) - before;
    out['runs'] = runs;
    engine.free();
    return out;
  }

  /// Mean distance in seconds from each reference sentence's start to the
  /// nearest segment start.
  double? _startError(Transcript transcript, List<double> starts) {
    if (transcript.segments.isEmpty || starts.isEmpty) {
      return null;
    }
    double sum = 0;
    for (final double start in starts) {
      double best = double.infinity;
      for (final TranscriptSegment s in transcript.segments) {
        final double d = (s.start.inMilliseconds / 1000 - start).abs();
        if (d < best) {
          best = d;
        }
      }
      sum += best;
    }
    return double.parse((sum / starts.length).toStringAsFixed(2));
  }

  /// The platform's own recognizer over the fixtures, given as WAV files.
  Future<Map<String, Object?>> _platform(
    Map<String, String> sources,
    Map<String, String> references,
  ) async {
    final Map<String, Object?> out = <String, Object?>{'engine': 'platform'};
    final List<Map<String, Object?>> runs = <Map<String, Object?>>[];
    for (final MapEntry<String, String> source in sources.entries) {
      if (source.key.endsWith('.mp4')) {
        continue;
      }
      final String locale = source.key.startsWith('de') ? 'de-DE' : 'en-US';
      final Map<String, Object?> run = <String, Object?>{
        'fixture': source.key,
        'locale': locale,
      };
      try {
        final String wav =
            '${await probeFolder()}/speech_${fixtureStem(source.key)}.wav';
        await _extract.audioToWav(
          source.value,
          wav,
          sampleRate: 16000,
          channels: 1,
        );
        final Stopwatch clock = Stopwatch()..start();
        final Map<String, Object?> answer = await _extract
            .transcribe(wav, locale: locale)
            .timeout(const Duration(minutes: 3));
        final int ms = clock.elapsedMilliseconds;
        final ({double wer, int errors, int words}) wer = wordErrorRate(
          references[source.key]!,
          answer['text']! as String,
        );
        run['ms'] = ms;
        run['onDevice'] = answer['onDevice'];
        run['wer'] = double.parse(wer.wer.toStringAsFixed(3));
        run['errors'] = wer.errors;
        run['referenceWords'] = wer.words;
        run['wordTimes'] = (answer['words'] as List<Object?>?)?.length ?? 0;
        run['text'] = answer['text'];
        await deleteFile(wav);
        _say(
          'platform ${source.key}: WER ${(wer.wer * 100).toStringAsFixed(1)} % '
          'in $ms ms, on the device ${answer['onDevice']}',
        );
      } on TimeoutException {
        // Seen when the permission request never answers: a process started
        // from a terminal on macOS gets no dialog.
        run['error'] = 'no answer within 3 minutes';
        _say('platform ${source.key}: no answer within 3 minutes');
        runs.add(run);
        break;
      } on MissingPluginException {
        run['error'] = 'this platform has no file recognition in the probe';
        _say('platform: no file recognition here');
        runs.add(run);
        break;
      } on Object catch (error) {
        run['error'] = '$error';
        _say('platform ${source.key} failed: $error');
      }
      runs.add(run);
    }
    out['runs'] = runs;
    return out;
  }

  /// Records five seconds and transcribes them with the smallest model.
  Future<Map<String, Object?>> _recorded() async {
    final Map<String, Object?> out = <String, Object?>{};
    final AudioRecorder recorder = AudioRecorder();
    try {
      if (!await recorder.hasPermission().timeout(
        const Duration(seconds: 45),
      )) {
        out['error'] = 'no microphone permission';
        return out;
      }
      final String folder = await probeFolder();
      final String name = 'speech_recorded.wav';
      await recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.wav,
          sampleRate: 16000,
          numChannels: 1,
        ),
        path: folder.isEmpty ? name : '$folder/$name',
      );
      _say('recording five seconds…');
      await Future<void>.delayed(const Duration(seconds: 5));
      final String? path = await recorder.stop();
      final Float32List samples = toFloat(
        await _extract.audioPcm(path!, sampleRate: 16000, channels: 1),
      );
      final SherpaTranscriber? engine = await SherpaTranscriber.open(
        speechModels.first,
        threads: _threads,
      );
      if (engine == null) {
        out['error'] = 'whisper-tiny is not in the model folder';
        return out;
      }
      final Stopwatch clock = Stopwatch()..start();
      final Transcript transcript = engine.transcribe(samples);
      out['seconds'] = samples.length / 16000;
      out['ms'] = clock.elapsedMilliseconds;
      out['segments'] = transcript.segments.length;
      out['text'] = transcript.toPlainText();
      engine.free();
      await deleteFile(path);
      _say(
        'recorded: ${out['seconds']} s, ${transcript.segments.length} '
        'segments: "${transcript.toPlainText()}"',
      );
    } on Object catch (error) {
      out['error'] = '$error';
      _say('recorded failed: $error');
    } finally {
      await recorder.dispose();
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Transcript: automated run')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: <Widget>[for (final String line in _log) Text(line)],
      ),
    );
  }
}
