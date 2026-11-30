import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fftea/fftea.dart';

/// The pure-Dart analyses, fed block by block so that a file of any length
/// passes through without being held in memory: levels, loudness after
/// EBU R128, a waveform and a spectrogram for display, and the onset
/// envelope and chroma that tempo and key are read from.
///
/// Feed blocks of mono samples in -1..1 with [add], then read the results.
class StreamingAnalyzer {
  StreamingAnalyzer({
    required this.sampleRate,
    required this.expectedSamples,
    this.waveformBuckets = 1000,
    this.spectrogramColumns = 600,
    this.spectrogramBands = 64,
  }) : _loudness = LoudnessMeter(sampleRate),
       _bucketSize = math.max(1, (expectedSamples / waveformBuckets).ceil()),
       _fft = FFT(_fftSize),
       _window = Float64List.fromList(
         List<double>.generate(
           _fftSize,
           (int i) => 0.5 - 0.5 * math.cos(2 * math.pi * i / _fftSize),
         ),
       ) {
    _framesPerColumn = math.max(
      1,
      (expectedSamples / _hop / spectrogramColumns).ceil(),
    );
    _bandBins = _bands(sampleRate, spectrogramBands);
    _pitchClassOf = _pitchClasses(sampleRate);
    _noteWeight = _noteWeights(sampleRate);
  }

  static const int _fftSize = 2048;
  static const int _hop = 512;

  final int sampleRate;
  final int expectedSamples;
  final int waveformBuckets;
  final int spectrogramColumns;
  final int spectrogramBands;

  final LoudnessMeter _loudness;
  final int _bucketSize;
  final FFT _fft;
  final Float64List _window;
  late final int _framesPerColumn;

  /// Per band its first and last FFT bin (two entries a band).
  late final Int32List _bandBins;
  late final Int8List _pitchClassOf;
  late final Float64List _noteWeight;

  int _samples = 0;
  double _peak = 0;
  double _sumSquares = 0;

  final List<double> waveformMin = <double>[];
  final List<double> waveformMax = <double>[];
  double _bucketMin = 1;
  double _bucketMax = -1;
  int _inBucket = 0;

  final Float64List _frame = Float64List(_fftSize);
  int _framed = 0;
  int _ringAt = 0;
  int _sinceHop = 0;
  Float64List? _lastLog;
  final List<double> onsets = <double>[];
  final Float64List chroma = Float64List(12);
  final List<Float32List> spectrogram = <Float32List>[];
  Float64List? _column;
  int _inColumn = 0;

  /// Adds a block of samples.
  void add(Float32List block) {
    _loudness.add(block);
    for (int i = 0; i < block.length; i++) {
      final double s = block[i];
      final double a = s.abs();
      if (a > _peak) {
        _peak = a;
      }
      _sumSquares += s * s;
      if (s < _bucketMin) {
        _bucketMin = s;
      }
      if (s > _bucketMax) {
        _bucketMax = s;
      }
      if (++_inBucket == _bucketSize) {
        waveformMin.add(_bucketMin);
        waveformMax.add(_bucketMax);
        _bucketMin = 1;
        _bucketMax = -1;
        _inBucket = 0;
      }
      // A ring of the last _fftSize samples; _ringAt is the oldest.
      _frame[_ringAt] = s;
      _ringAt = (_ringAt + 1) % _fftSize;
      if (_framed < _fftSize) {
        _framed++;
      }
      if (_framed == _fftSize && ++_sinceHop >= _hop) {
        _sinceHop = 0;
        _spectrum();
      }
    }
    _samples += block.length;
  }

  void _spectrum() {
    final Float64List windowed = Float64List(_fftSize);
    for (int i = 0; i < _fftSize; i++) {
      windowed[i] = _frame[(_ringAt + i) % _fftSize] * _window[i];
    }
    final Float64List power = _fft
        .realFft(windowed)
        .discardConjugates()
        .squareMagnitudes();
    final Float64List log = Float64List(power.length);
    final Float64List notes = Float64List(power.length);
    double flux = 0;
    final Float64List column = _column ??= Float64List(spectrogramBands);
    for (int b = 0; b < spectrogramBands; b++) {
      final int first = _bandBins[2 * b];
      final int last = _bandBins[2 * b + 1];
      double sum = 0;
      for (int k = first; k <= last; k++) {
        sum += power[k];
      }
      column[b] += sum / (last - first + 1);
    }
    for (int k = 1; k < power.length; k++) {
      log[k] = math.log(1 + 1000 * math.sqrt(power[k]));
      final Float64List? last = _lastLog;
      if (last != null && log[k] > last[k]) {
        flux += log[k] - last[k];
      }
      final int pc = _pitchClassOf[k];
      if (pc >= 0) {
        notes[k] = math.sqrt(power[k]) * _noteWeight[k];
      }
    }
    // Within a frame, each pitch class takes the energy of its notes after
    // each note's strongest neighbour is subtracted, so a broad noise (a
    // drum, a consonant) adds little and a held tone adds much.
    double frameTotal = 0;
    for (int k = 1; k < notes.length; k++) {
      frameTotal += notes[k];
    }
    if (frameTotal > 0) {
      final Float64List frameChroma = Float64List(12);
      for (int k = 2; k < notes.length - 1; k++) {
        final int pc = _pitchClassOf[k];
        if (pc >= 0) {
          final double peak = notes[k] - math.max(notes[k - 1], notes[k + 1]);
          if (peak > 0) {
            frameChroma[pc] += notes[k];
          }
        }
      }
      for (int i = 0; i < 12; i++) {
        chroma[i] += frameChroma[i] / frameTotal;
      }
    }
    _lastLog = log;
    onsets.add(flux);
    if (++_inColumn == _framesPerColumn) {
      _closeColumn();
    }
  }

  void _closeColumn() {
    final Float64List column = _column!;
    spectrogram.add(
      Float32List.fromList(<double>[
        for (final double e in column)
          10 * math.log(e / _inColumn + 1e-12) / math.ln10,
      ]),
    );
    _column = null;
    _inColumn = 0;
  }

  /// Ends the stream: the last bucket and column are closed.
  void finish() {
    if (_inBucket > 0) {
      waveformMin.add(_bucketMin);
      waveformMax.add(_bucketMax);
      _inBucket = 0;
    }
    if (_inColumn > 0) {
      _closeColumn();
    }
  }

  double get seconds => _samples / sampleRate;

  double get peakDbfs => _db(_peak);

  double get rmsDbfs =>
      _samples == 0 ? -160 : 10 * math.log(_sumSquares / _samples) / math.ln10;

  LoudnessMeter get loudness => _loudness;

  /// Frames per second of the onset envelope.
  double get onsetRate => sampleRate / _hop;

  /// Tempo in beats per minute from the onset envelope's autocorrelation
  /// between 50 and 220 BPM, weighted towards 120 BPM to resolve doubling
  /// and halving; null for too little sound.
  double? tempo() {
    final int n = math.min(onsets.length, (onsetRate * 120).round());
    if (n < onsetRate * 6) {
      return null;
    }
    final Float64List env = Float64List(n);
    double mean = 0;
    for (int i = 0; i < n; i++) {
      mean += onsets[i];
    }
    mean /= n;
    for (int i = 0; i < n; i++) {
      env[i] = math.max(0, onsets[i] - mean);
    }
    final int minLag = (onsetRate * 60 / 220).floor();
    final int maxLag = (onsetRate * 60 / 50).ceil();
    final int top = math.min(4 * maxLag + 2, n - 1);
    final Float64List acf = Float64List(top + 1);
    for (int lag = minLag - 1; lag <= top; lag++) {
      double s = 0;
      for (int i = lag; i < n; i++) {
        s += env[i] * env[i - lag];
      }
      acf[lag] = s / (n - lag);
    }
    int best = minLag;
    double bestScore = -1;
    for (int lag = minLag; lag <= maxLag; lag++) {
      final double bpm = 60 * onsetRate / lag;
      final double prior = math.exp(
        -0.5 * math.pow(math.log(bpm / 120) / math.ln2 / 0.9, 2),
      );
      // A beat's lag also peaks at its multiples; an eighth note's does at
      // every other one only. Summing the multiples picks the beat.
      double comb = 0;
      for (int m = 1; m <= 4 && m * lag <= top; m++) {
        comb += acf[m * lag] / m;
      }
      final double score = comb * prior;
      if (score > bestScore) {
        bestScore = score;
        best = lag;
      }
    }
    // Parabolic interpolation around the peak for a fraction of a lag.
    final double a = acf[best - 1];
    final double b = acf[best];
    final double c = acf[best + 1];
    final double denominator = a - 2 * b + c;
    final double shift = denominator == 0 ? 0 : 0.5 * (a - c) / denominator;
    return 60 * onsetRate / (best + shift.clamp(-0.5, 0.5));
  }

  static const List<String> _names = <String>[
    'C',
    'C#',
    'D',
    'D#',
    'E',
    'F',
    'F#',
    'G',
    'G#',
    'A',
    'A#',
    'B',
  ];

  // Krumhansl and Kessler's key profiles.
  static const List<double> _major = <double>[
    6.35,
    2.23,
    3.48,
    2.33,
    4.38,
    4.09,
    2.52,
    5.19,
    2.39,
    3.66,
    2.29,
    2.88,
  ];
  static const List<double> _minor = <double>[
    6.33,
    2.68,
    3.52,
    5.38,
    2.60,
    3.53,
    2.54,
    4.75,
    3.98,
    2.69,
    3.34,
    3.17,
  ];

  /// The key whose profile correlates best with the chroma, and the
  /// correlation.
  ({String key, double correlation})? key() {
    final double total = chroma.fold(0, (double s, double v) => s + v);
    if (total <= 0) {
      return null;
    }
    String best = '';
    double bestR = -2;
    for (int tonic = 0; tonic < 12; tonic++) {
      for (final bool minor in <bool>[false, true]) {
        final List<double> profile = minor ? _minor : _major;
        final double r = _correlation(<double>[
          for (int i = 0; i < 12; i++) chroma[(i + tonic) % 12],
        ], profile);
        if (r > bestR) {
          bestR = r;
          best = '${_names[tonic]} ${minor ? 'minor' : 'major'}';
        }
      }
    }
    return (key: best, correlation: bestR);
  }

  static double _correlation(List<double> x, List<double> y) {
    final double mx = x.reduce((double a, double b) => a + b) / x.length;
    final double my = y.reduce((double a, double b) => a + b) / y.length;
    double sxy = 0, sxx = 0, syy = 0;
    for (int i = 0; i < x.length; i++) {
      sxy += (x[i] - mx) * (y[i] - my);
      sxx += (x[i] - mx) * (x[i] - mx);
      syy += (y[i] - my) * (y[i] - my);
    }
    return sxy / math.sqrt(sxx * syy);
  }

  /// Logarithmically spaced bands from 50 Hz to the Nyquist frequency, as
  /// the first and last FFT bin of each. A low band narrower than a bin
  /// takes the bin it lies in (neighbouring low bands may share one), so no
  /// band is empty; a band's value is the mean power of its bins.
  static Int32List _bands(int rate, int bands) {
    final int lastBin = _fftSize ~/ 2;
    final double binHz = rate / _fftSize;
    final double low = math.log(50);
    final double high = math.log(rate / 2);
    double edge(int b) => math.exp(low + (high - low) * b / bands);
    final Int32List out = Int32List(2 * bands);
    for (int b = 0; b < bands; b++) {
      final int first = (edge(b) / binHz).round().clamp(1, lastBin);
      final int last = ((edge(b + 1) / binHz).round() - 1).clamp(
        first,
        lastBin,
      );
      out[2 * b] = first;
      out[2 * b + 1] = last;
    }
    return out;
  }

  /// 1 over the number of bins that fall on the same note, so that every
  /// note counts alike however many bins it spans.
  static Float64List _noteWeights(int rate) {
    final int bins = _fftSize ~/ 2 + 1;
    final Map<int, int> perNote = <int, int>{};
    final Int32List noteOf = Int32List(bins);
    for (int k = 1; k < bins; k++) {
      final double f = k * rate / _fftSize;
      noteOf[k] = (12 * math.log(f / 440) / math.ln2 + 69).round();
      perNote[noteOf[k]] = (perNote[noteOf[k]] ?? 0) + 1;
    }
    return Float64List.fromList(<double>[
      for (int k = 0; k < bins; k++) k == 0 ? 0 : 1 / perNote[noteOf[k]]!,
    ]);
  }

  /// The pitch class of each bin between 65 Hz and 2.1 kHz, -1 elsewhere.
  static Int8List _pitchClasses(int rate) {
    final int bins = _fftSize ~/ 2 + 1;
    final Int8List out = Int8List(bins)..fillRange(0, bins, -1);
    for (int k = 1; k < bins; k++) {
      final double f = k * rate / _fftSize;
      if (f < 65 || f > 2100) {
        continue;
      }
      final int midi = (12 * math.log(f / 440) / math.ln2 + 69).round();
      out[k] = midi % 12;
    }
    return out;
  }
}

double _db(double amplitude) =>
    amplitude <= 0 ? -160 : 20 * math.log(amplitude) / math.ln10;

/// Loudness after EBU R128 / ITU-R BS.1770-4 for one channel: K-weighting
/// (two biquads, their coefficients computed for the sample rate as
/// libebur128 does), 400 ms momentary blocks every 100 ms, integrated
/// loudness with the absolute (-70 LUFS) and relative (-10 LU) gates,
/// short-term loudness over 3 s, and the loudness range (10th to 95th
/// percentile of the gated short-term values).
class LoudnessMeter {
  LoudnessMeter(this.sampleRate) {
    double f0 = 1681.974450955533;
    const double g = 3.999843853973347;
    double q = 0.7071752369554196;
    double k = math.tan(math.pi * f0 / sampleRate);
    final double vh = math.pow(10, g / 20).toDouble();
    final double vb = math.pow(vh, 0.4996667741545416).toDouble();
    double a0 = 1 + k / q + k * k;
    _b1 = <double>[
      (vh + vb * k / q + k * k) / a0,
      2 * (k * k - vh) / a0,
      (vh - vb * k / q + k * k) / a0,
    ];
    _a1 = <double>[2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0];
    f0 = 38.13547087602444;
    q = 0.5003270373238773;
    k = math.tan(math.pi * f0 / sampleRate);
    a0 = 1 + k / q + k * k;
    _b2 = <double>[1, -2, 1];
    _a2 = <double>[2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0];
    _subBlock = (sampleRate / 10).round();
  }

  final int sampleRate;
  late final List<double> _b1, _a1, _b2, _a2;
  late final int _subBlock;
  double _x1 = 0, _x2 = 0, _y1 = 0, _y2 = 0;
  double _u1 = 0, _u2 = 0, _z1 = 0, _z2 = 0;
  double _energy = 0;
  int _inSub = 0;

  /// Mean square of each 100 ms sub-block, K-weighted.
  final List<double> _subs = <double>[];

  void add(Float32List block) {
    for (int i = 0; i < block.length; i++) {
      final double x = block[i];
      final double y =
          _b1[0] * x +
          _b1[1] * _x1 +
          _b1[2] * _x2 -
          _a1[0] * _y1 -
          _a1[1] * _y2;
      _x2 = _x1;
      _x1 = x;
      _y2 = _y1;
      _y1 = y;
      final double z =
          _b2[0] * y +
          _b2[1] * _u1 +
          _b2[2] * _u2 -
          _a2[0] * _z1 -
          _a2[1] * _z2;
      _u2 = _u1;
      _u1 = y;
      _z2 = _z1;
      _z1 = z;
      _energy += z * z;
      if (++_inSub == _subBlock) {
        _subs.add(_energy / _subBlock);
        _energy = 0;
        _inSub = 0;
      }
    }
  }

  static double _lufs(double meanSquare) =>
      meanSquare <= 0 ? -160 : -0.691 + 10 * math.log(meanSquare) / math.ln10;

  List<double> _windows(int subBlocks) => <double>[
    for (int end = subBlocks; end <= _subs.length; end++)
      _subs
              .sublist(end - subBlocks, end)
              .reduce((double a, double b) => a + b) /
          subBlocks,
  ];

  /// Integrated loudness in LUFS; null when nothing passes the gates.
  double? get integrated {
    final List<double> blocks = _windows(4)
        .where((double ms) => _lufs(ms) > -70)
        .toList();
    if (blocks.isEmpty) {
      return null;
    }
    final double relative =
        _lufs(blocks.reduce((double a, double b) => a + b) / blocks.length) -
        10;
    final List<double> gated = blocks
        .where((double ms) => _lufs(ms) > relative)
        .toList();
    return _lufs(gated.reduce((double a, double b) => a + b) / gated.length);
  }

  /// The largest short-term (3 s) loudness.
  double? get shortTermMax {
    final List<double> windows = _windows(30);
    return windows.isEmpty
        ? null
        : _lufs(windows.reduce((double a, double b) => math.max(a, b)));
  }

  /// The loudness range in LU.
  double? get range {
    final List<double> shorts = _windows(30)
        .where((double ms) => _lufs(ms) > -70)
        .toList();
    if (shorts.isEmpty) {
      return null;
    }
    final double relative =
        _lufs(shorts.reduce((double a, double b) => a + b) / shorts.length) -
        20;
    final List<double> gated =
        shorts.map(_lufs).where((double l) => l > relative).toList()..sort();
    double at(double p) => gated[((gated.length - 1) * p).round()];
    return at(0.95) - at(0.10);
  }
}
