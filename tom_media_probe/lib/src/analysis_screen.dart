import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:tom_media_extract_probe/tom_media_extract_probe.dart';

import 'analysis.dart';
import 'analysis_auto_run.dart' show analysisFixtures, streamAnalysis;
import 'analysis_models.dart';
import 'probe_out.dart';
import 'recording_screen.dart' show lastRecordedAudio, lastRecordedVideo;
import 'speech_engine.dart';

/// Analysis by hand, over the same inputs as the transcript screen: levels
/// and loudness, a waveform and a spectrogram, tempo and key, speech
/// stretches, speakers and sound events.
class AnalysisScreen extends StatefulWidget {
  const AnalysisScreen({super.key, this.analyseOnOpen = false});

  /// Analyse the first fixture as soon as the screen is shown.
  final bool analyseOnOpen;

  @override
  State<AnalysisScreen> createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends State<AnalysisScreen> {
  static const String _recordedAudio = 'the sound recorded last';
  static const String _recordedVideo = 'the video recorded last';
  static const String _path = 'a file, by its path';

  final MediaExtract _extract = MediaExtract.instance;
  final TextEditingController _pathField = TextEditingController();
  String _choice = analysisFixtures.first;
  bool _busy = false;
  String _message = '';
  StreamingAnalyzer? _analyzer;
  List<Span> _speech = <Span>[];
  List<({double start, double end, int speaker})> _turns =
      <({double start, double end, int speaker})>[];
  double _seconds = 0;

  @override
  void initState() {
    super.initState();
    if (widget.analyseOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_run()));
    }
  }

  @override
  void dispose() {
    _pathField.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    setState(() {
      _busy = true;
      _message = 'Working…';
      _analyzer = null;
      _speech = <Span>[];
      _turns = <({double start, double end, int speaker})>[];
    });
    try {
      final String source;
      if (_choice == _recordedAudio || _choice == _recordedVideo) {
        final String? last = _choice == _recordedAudio
            ? lastRecordedAudio
            : lastRecordedVideo;
        if (last == null) {
          throw StateError('nothing was recorded yet on the Recording screen');
        }
        source = last;
      } else if (_choice == _path) {
        source = _pathField.text.trim();
      } else {
        source = await assetSource('assets/$_choice');
      }
      final Map<String, Object?> info = await _extract.info(source);
      final int durationMs = (info['durationMs']! as num).toInt();
      final Stopwatch clock = Stopwatch()..start();
      final result = await streamAnalysis(
        _extract,
        source,
        durationMs,
        withSpeech: true,
      );
      final StreamingAnalyzer a = result.analyzer;
      final StringBuffer text = StringBuffer()
        ..writeln(
          'Peak ${a.peakDbfs.toStringAsFixed(1)} dBFS, RMS '
          '${a.rmsDbfs.toStringAsFixed(1)} dBFS; loudness '
          '${a.loudness.integrated?.toStringAsFixed(1)} LUFS integrated, '
          '${a.loudness.shortTermMax?.toStringAsFixed(1)} LUFS short-term '
          'maximum, range ${a.loudness.range?.toStringAsFixed(1)} LU.',
        )
        ..writeln(
          'Tempo ${a.tempo()?.toStringAsFixed(1)} BPM, key ${a.key()?.key}.',
        )
        ..writeln(
          '${result.speech?.length ?? 0} stretches of speech; levels, '
          'waveform and spectrogram in ${result.pureMs} ms, speech in '
          '${result.vadMs} ms.',
        );
      final Float32List samples = toFloat(
        await _extract.audioPcm(source, sampleRate: 16000, channels: 1),
      );
      final SpeakerSeparation? separation = await SpeakerSeparation.open();
      List<({double start, double end, int speaker})> turns =
          <({double start, double end, int speaker})>[];
      if (separation != null) {
        turns = separation.process(samples);
        separation.free();
        text.writeln(
          '${turns.map((t) => t.speaker).toSet().length} speakers in '
          '${turns.length} turns.',
        );
      }
      final SoundTagger? tagger = await SoundTagger.open();
      if (tagger != null) {
        text.writeln(
          'Sounds: ${tagger.tag(samples).map((t) => '${t.name} '
              '${(t.probability * 100).round()} %').join(', ')}.',
        );
        tagger.free();
      }
      text.write('All in ${clock.elapsedMilliseconds} ms.');
      setState(() {
        _analyzer = a;
        _speech = result.speech ?? <Span>[];
        _turns = turns;
        _seconds = durationMs / 1000;
        _message = text.toString();
      });
    } on Object catch (error) {
      setState(() => _message = 'Failed: $error');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final StreamingAnalyzer? a = _analyzer;
    return Scaffold(
      appBar: AppBar(title: const Text('Analysis')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          DropdownButton<String>(
            isExpanded: true,
            value: _choice,
            items: <DropdownMenuItem<String>>[
              for (final String name in <String>[
                ...analysisFixtures,
                _recordedAudio,
                _recordedVideo,
                if (!kIsWeb) _path,
              ])
                DropdownMenuItem<String>(value: name, child: Text(name)),
            ],
            onChanged: _busy
                ? null
                : (String? value) => setState(() => _choice = value ?? _choice),
          ),
          if (_choice == _path)
            TextField(
              controller: _pathField,
              decoration: const InputDecoration(
                labelText: 'Path of a sound file or a video',
              ),
            ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _busy ? null : _run,
            child: const Text('Analyse'),
          ),
          if (_busy) const LinearProgressIndicator(),
          const SizedBox(height: 8),
          SelectableText(_message),
          if (a != null) ...<Widget>[
            const SizedBox(height: 12),
            SizedBox(
              height: 90,
              child: CustomPaint(
                painter: _WaveformPainter(
                  a.waveformMin,
                  a.waveformMax,
                  _speech,
                  _turns,
                  _seconds,
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 120,
              child: CustomPaint(painter: _SpectrogramPainter(a.spectrogram)),
            ),
          ],
        ],
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  _WaveformPainter(this.min, this.max, this.speech, this.turns, this.seconds);

  final List<double> min;
  final List<double> max;
  final List<Span> speech;
  final List<({double start, double end, int speaker})> turns;
  final double seconds;

  static const List<Color> _speakers = <Color>[
    Colors.orange,
    Colors.purple,
    Colors.blue,
    Colors.red,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (max.isEmpty || seconds <= 0) {
      return;
    }
    final double middle = size.height / 2;
    for (final Span s in speech) {
      canvas.drawRect(
        Rect.fromLTRB(
          s.start / seconds * size.width,
          0,
          s.end / seconds * size.width,
          6,
        ),
        Paint()..color = Colors.green,
      );
    }
    for (final t in turns) {
      canvas.drawRect(
        Rect.fromLTRB(
          t.start / seconds * size.width,
          size.height - 6,
          t.end / seconds * size.width,
          size.height,
        ),
        Paint()..color = _speakers[t.speaker % _speakers.length],
      );
    }
    final Paint line = Paint()..color = Colors.teal;
    for (int i = 0; i < max.length; i++) {
      final double x = i / max.length * size.width;
      canvas.drawLine(
        Offset(x, middle - max[i] * (middle - 8)),
        Offset(x, middle - min[i] * (middle - 8)),
        line,
      );
    }
  }

  @override
  bool shouldRepaint(_WaveformPainter old) => true;
}

class _SpectrogramPainter extends CustomPainter {
  _SpectrogramPainter(this.columns);

  final List<Float32List> columns;

  @override
  void paint(Canvas canvas, Size size) {
    if (columns.isEmpty) {
      return;
    }
    final int bands = columns.first.length;
    double top = -200;
    for (final Float32List c in columns) {
      for (final double v in c) {
        top = math.max(top, v);
      }
    }
    final double w = size.width / columns.length;
    final double h = size.height / bands;
    for (int x = 0; x < columns.length; x++) {
      for (int b = 0; b < bands; b++) {
        final double level = ((columns[x][b] - (top - 80)) / 80).clamp(0, 1);
        canvas.drawRect(
          Rect.fromLTWH(x * w, size.height - (b + 1) * h, w + 0.5, h + 0.5),
          Paint()..color = Color.lerp(Colors.black, Colors.yellow, level)!,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_SpectrogramPainter old) => true;
}
