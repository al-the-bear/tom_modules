import 'dart:math' as math;

/// A transcript as a library would return it: the language and the
/// segments, each with its time, its text and, where the engine gives them,
/// a confidence and its words.
class Transcript {
  Transcript({required this.engine, required this.segments, this.language});

  /// Which engine and model wrote it, e.g. `sherpa-onnx whisper-base`.
  final String engine;

  /// The language the engine detected or was told, as it names it.
  final String? language;

  final List<TranscriptSegment> segments;

  /// The text alone, one segment a line.
  String toPlainText() =>
      segments.map((TranscriptSegment s) => s.text.trim()).join('\n');

  /// SubRip: numbered cues, `00:00:01,250 --> 00:00:04,000`.
  String toSrt() {
    final StringBuffer out = StringBuffer();
    for (int i = 0; i < segments.length; i++) {
      final TranscriptSegment s = segments[i];
      out
        ..writeln(i + 1)
        ..writeln('${_time(s.start, ',')} --> ${_time(s.end, ',')}')
        ..writeln(s.text.trim())
        ..writeln();
    }
    return out.toString();
  }

  /// WebVTT: a header, then cues `00:00:01.250 --> 00:00:04.000`.
  String toVtt() {
    final StringBuffer out = StringBuffer('WEBVTT\n\n');
    for (final TranscriptSegment s in segments) {
      out
        ..writeln('${_time(s.start, '.')} --> ${_time(s.end, '.')}')
        ..writeln(s.text.trim())
        ..writeln();
    }
    return out.toString();
  }

  static String _time(Duration d, String separator) {
    String two(int v) => v.toString().padLeft(2, '0');
    final int ms = d.inMilliseconds;
    return '${two(ms ~/ 3600000)}:${two(ms ~/ 60000 % 60)}:'
        '${two(ms ~/ 1000 % 60)}$separator'
        '${(ms % 1000).toString().padLeft(3, '0')}';
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'engine': engine,
    'language': language,
    'segments': <Map<String, Object?>>[
      for (final TranscriptSegment s in segments) s.toJson(),
    ],
  };
}

class TranscriptSegment {
  TranscriptSegment({
    required this.start,
    required this.end,
    required this.text,
    this.confidence,
    this.words = const <TranscriptWord>[],
  });

  final Duration start;
  final Duration end;
  final String text;

  /// 0 to 1 where the engine gives one; null where it does not.
  final double? confidence;

  /// Empty where the engine gives no word times.
  final List<TranscriptWord> words;

  Map<String, Object?> toJson() => <String, Object?>{
    'start': start.inMilliseconds / 1000,
    'end': end.inMilliseconds / 1000,
    'text': text,
    if (confidence != null) 'confidence': confidence,
    if (words.isNotEmpty)
      'words': <Map<String, Object?>>[
        for (final TranscriptWord w in words) w.toJson(),
      ],
  };
}

class TranscriptWord {
  TranscriptWord({required this.text, required this.start, this.end});

  final String text;
  final Duration start;

  /// Null where the engine gives only the start of each word.
  final Duration? end;

  Map<String, Object?> toJson() => <String, Object?>{
    'text': text,
    'start': start.inMilliseconds / 1000,
    if (end != null) 'end': end!.inMilliseconds / 1000,
  };
}

/// The words of a text for comparing: lower case, letters and digits only.
/// Numbers keep their digits (`11.00` is `11 00`); a reference with digits
/// and a transcript with the number in words therefore differ, which the
/// word error rate counts.
List<String> normalizedWords(String text) => text
    .toLowerCase()
    .replaceAll(RegExp(r"[^\p{L}\p{N}']+", unicode: true), ' ')
    .replaceAll(RegExp(r"(^|\s)'|'(\s|$)"), ' ')
    .split(RegExp(r'\s+'))
    .where((String w) => w.isNotEmpty)
    .toList();

/// Word error rate: substitutions, deletions and insertions over the words
/// of the reference.
({double wer, int errors, int words}) wordErrorRate(
  String reference,
  String hypothesis,
) {
  final List<String> r = normalizedWords(reference);
  final List<String> h = normalizedWords(hypothesis);
  List<int> previous = List<int>.generate(h.length + 1, (int i) => i);
  for (int i = 1; i <= r.length; i++) {
    final List<int> current = List<int>.filled(h.length + 1, 0)..[0] = i;
    for (int j = 1; j <= h.length; j++) {
      current[j] = math.min(
        math.min(previous[j] + 1, current[j - 1] + 1),
        previous[j - 1] + (r[i - 1] == h[j - 1] ? 0 : 1),
      );
    }
    previous = current;
  }
  final int errors = previous[h.length];
  return (
    wer: r.isEmpty ? 0 : errors / r.length,
    errors: errors,
    words: r.length,
  );
}
