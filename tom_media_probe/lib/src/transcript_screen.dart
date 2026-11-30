import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tom_media_extract_probe/tom_media_extract_probe.dart';

import 'probe_out.dart';
import 'recording_screen.dart' show lastRecordedAudio, lastRecordedVideo;
import 'speech_engine.dart';
import 'transcript.dart';
import 'transcript_auto_run.dart' show fixtureStem, speechFixtures;

/// A transcript by hand: of a speech fixture, of the sound or video the
/// recording screen saved last, or of a file named by its path (a sound
/// file, or a video whose sound is extracted first).
class TranscriptScreen extends StatefulWidget {
  const TranscriptScreen({super.key});

  @override
  State<TranscriptScreen> createState() => _TranscriptScreenState();
}

class _TranscriptScreenState extends State<TranscriptScreen> {
  static const String _recordedAudio = 'the sound recorded last';
  static const String _recordedVideo = 'the video recorded last';
  static const String _path = 'a file, by its path';
  static const String _platform = 'the platform\'s recognizer';

  final MediaExtract _extract = MediaExtract.instance;
  final TextEditingController _pathField = TextEditingController();
  String _choice = speechFixtures.first;
  String _engine = speechModels.first.name;
  bool _busy = false;
  String _message = '';
  Transcript? _transcript;
  String _view = 'text';

  @override
  void dispose() {
    _pathField.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    setState(() {
      _busy = true;
      _message = 'Working…';
      _transcript = null;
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
        source = await assetSource('assets/speech/$_choice');
      }
      final Stopwatch clock = Stopwatch()..start();
      final Uint8List pcm = await _extract.audioPcm(
        source,
        sampleRate: 16000,
        channels: 1,
      );
      final Float32List samples = toFloat(pcm);
      final int decodeMs = clock.elapsedMilliseconds;
      final Transcript transcript;
      if (_engine == _platform) {
        final String wav = '${await probeFolder()}/speech_by_hand.wav';
        await _extract.audioToWav(source, wav, sampleRate: 16000, channels: 1);
        clock.reset();
        final Map<String, Object?> answer = await _extract.transcribe(
          wav,
          locale: _choice.startsWith('de') ? 'de-DE' : 'en-US',
        );
        transcript = Transcript(
          engine: 'platform',
          segments: <TranscriptSegment>[
            TranscriptSegment(
              start: Duration.zero,
              end: Duration(milliseconds: samples.length * 1000 ~/ 16000),
              text: answer['text']! as String,
            ),
          ],
        );
      } else {
        final SpeechModel model = speechModels.firstWhere(
          (SpeechModel m) => m.name == _engine,
        );
        final SherpaTranscriber? engine = await SherpaTranscriber.open(model);
        if (engine == null) {
          throw StateError(
            '${model.name} is not in the model folder ${await modelFolder()}',
          );
        }
        clock.reset();
        transcript = engine.transcribe(samples);
        engine.free();
      }
      final int ms = clock.elapsedMilliseconds;
      String accuracy = '';
      if (speechFixtures.contains(_choice)) {
        final String reference = await rootBundle.loadString(
          'assets/speech/${fixtureStem(_choice)}.txt',
        );
        final ({double wer, int errors, int words}) wer = wordErrorRate(
          reference,
          transcript.toPlainText(),
        );
        accuracy =
            ', word error rate ${(wer.wer * 100).toStringAsFixed(1)} % '
            '(${wer.errors} of ${wer.words} words)';
      }
      setState(() {
        _transcript = transcript;
        _message =
            'Sound decoded in $decodeMs ms; ${(samples.length / 16000).toStringAsFixed(1)} s '
            'transcribed in $ms ms (real-time factor '
            '${(ms / 1000 / (samples.length / 16000)).toStringAsFixed(2)}), '
            'language ${transcript.language ?? '?'}$accuracy.';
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
    final Transcript? transcript = _transcript;
    return Scaffold(
      appBar: AppBar(title: const Text('Transcript')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          DropdownButton<String>(
            isExpanded: true,
            value: _choice,
            items: <DropdownMenuItem<String>>[
              for (final String name in <String>[
                ...speechFixtures,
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
          DropdownButton<String>(
            isExpanded: true,
            value: _engine,
            items: <DropdownMenuItem<String>>[
              for (final String name in <String>[
                for (final SpeechModel m in speechModels) m.name,
                if (!kIsWeb) _platform,
              ])
                DropdownMenuItem<String>(value: name, child: Text(name)),
            ],
            onChanged: _busy
                ? null
                : (String? value) => setState(() => _engine = value ?? _engine),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _busy ? null : _run,
            child: const Text('Transcribe'),
          ),
          if (_busy) const LinearProgressIndicator(),
          const SizedBox(height: 8),
          SelectableText(_message),
          if (transcript != null) ...<Widget>[
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const <ButtonSegment<String>>[
                ButtonSegment<String>(value: 'text', label: Text('Text')),
                ButtonSegment<String>(value: 'srt', label: Text('SRT')),
                ButtonSegment<String>(value: 'vtt', label: Text('WebVTT')),
              ],
              selected: <String>{_view},
              onSelectionChanged: (Set<String> value) =>
                  setState(() => _view = value.first),
            ),
            const SizedBox(height: 8),
            SelectableText(switch (_view) {
              'srt' => transcript.toSrt(),
              'vtt' => transcript.toVtt(),
              _ => transcript.toPlainText(),
            }, style: const TextStyle(fontFamily: 'monospace')),
          ],
        ],
      ),
    );
  }
}
