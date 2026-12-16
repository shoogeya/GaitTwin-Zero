import 'dart:math' as math;

/// Small, dependency-free signal-processing helpers used by the gait engine.
/// All functions treat `double.nan` as "missing" and never invent values
/// beyond the documented short-gap interpolation.

/// A run of consecutive valid samples `[start, end)`.
class Segment {
  final int start, end;
  const Segment(this.start, this.end);
  int get length => end - start;
  bool contains(int i) => i >= start && i < end;
  @override
  String toString() => 'Segment($start, $end)';
}

/// Fills NaN gaps of at most [maxGap] samples by linear interpolation in time
/// between the neighbouring valid samples. Longer gaps, and gaps at the start
/// or end, stay NaN. Returns a new list and the number of filled samples.
(List<double>, int) fillShortGaps(List<double> x, List<double> t, int maxGap) {
  final out = List<double>.of(x);
  var filled = 0;
  var i = 0;
  while (i < out.length) {
    if (!out[i].isNaN) {
      i++;
      continue;
    }
    final gapStart = i;
    while (i < out.length && out[i].isNaN) {
      i++;
    }
    final gapEnd = i; // exclusive
    final len = gapEnd - gapStart;
    if (gapStart == 0 || gapEnd == out.length || len > maxGap) continue;
    final a = gapStart - 1, b = gapEnd;
    for (var k = gapStart; k < gapEnd; k++) {
      final w = (t[k] - t[a]) / (t[b] - t[a]);
      out[k] = out[a] + w * (out[b] - out[a]);
    }
    filled += len;
  }
  return (out, filled);
}

/// Contiguous runs of non-NaN samples with at least [minLength] samples.
List<Segment> validSegments(List<double> x, {int minLength = 1}) {
  final segs = <Segment>[];
  var i = 0;
  while (i < x.length) {
    if (x[i].isNaN) {
      i++;
      continue;
    }
    final s = i;
    while (i < x.length && !x[i].isNaN) {
      i++;
    }
    if (i - s >= minLength) segs.add(Segment(s, i));
  }
  return segs;
}

/// Second-order Butterworth low-pass coefficients (bilinear transform).
class Biquad {
  final double b0, b1, b2, a1, a2;
  const Biquad(this.b0, this.b1, this.b2, this.a1, this.a2);

  factory Biquad.butterworthLowPass(double cutoffHz, double sampleHz) {
    if (cutoffHz <= 0 || cutoffHz >= sampleHz / 2) {
      throw ArgumentError('cutoff must be in (0, fs/2); got $cutoffHz Hz at $sampleHz Hz');
    }
    final wc = math.tan(math.pi * cutoffHz / sampleHz);
    final k1 = math.sqrt2 * wc;
    final k2 = wc * wc;
    final a0 = 1 + k1 + k2;
    final b0 = k2 / a0;
    return Biquad(b0, 2 * b0, b0, 2 * (k2 - 1) / a0, (1 - k1 + k2) / a0);
  }

  List<double> _run(List<double> x) {
    final y = List<double>.filled(x.length, 0);
    // Start in steady state for the first sample to avoid a start-up transient.
    var x1 = x.first, x2 = x.first, y1 = x.first, y2 = x.first;
    for (var n = 0; n < x.length; n++) {
      final v = b0 * x[n] + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2;
      x2 = x1;
      x1 = x[n];
      y2 = y1;
      y1 = v;
      y[n] = v;
    }
    return y;
  }
}

/// Zero-phase filtering (forward then backward pass, like scipy `filtfilt`)
/// with odd-reflection padding. Input must contain no NaN.
List<double> filtfilt(Biquad f, List<double> x) {
  if (x.length < 3) return List<double>.of(x);
  final pad = math.min(9, x.length - 1);
  final padded = <double>[
    for (var i = pad; i >= 1; i--) 2 * x.first - x[i],
    ...x,
    for (var i = x.length - 2; i >= x.length - 1 - pad; i--) 2 * x.last - x[i],
  ];
  final fwd = f._run(padded);
  final back = f._run(fwd.reversed.toList()).reversed.toList();
  return back.sublist(pad, pad + x.length);
}

/// Applies [filtfilt] separately to each valid segment; NaN samples stay NaN.
List<double> smoothSegments(List<double> x, Biquad f) {
  final out = List<double>.filled(x.length, double.nan);
  for (final s in validSegments(x)) {
    final y = filtfilt(f, x.sublist(s.start, s.end));
    for (var i = 0; i < y.length; i++) {
      out[s.start + i] = y[i];
    }
  }
  return out;
}

class Peak {
  final int index;
  final double value;
  final double prominence;
  const Peak(this.index, this.value, this.prominence);
}

/// Local maxima of [x] within `[seg.start, seg.end)` that
///  * are not on the segment's first or last sample (edge values are not
///    true turning points),
///  * have topographic prominence of at least [minProminence], and
///  * are at least [minDistance] apart in [t] (higher peaks win).
List<Peak> findPeaks(List<double> x, List<double> t, Segment seg,
    {required double minProminence, required double minDistance}) {
  final candidates = <Peak>[];
  for (var i = seg.start + 1; i < seg.end - 1; i++) {
    if (!(x[i] > x[i - 1] && x[i] >= x[i + 1])) continue;
    // Skip the rest of a plateau so it is reported once.
    var j = i;
    while (j + 1 < seg.end - 1 && x[j + 1] == x[i]) {
      j++;
    }
    if (j + 1 >= seg.end || x[j + 1] > x[i]) continue;
    // Prominence: drop to the lowest point before meeting higher ground.
    var leftMin = x[i];
    for (var k = i - 1; k >= seg.start && x[k] <= x[i]; k--) {
      leftMin = math.min(leftMin, x[k]);
    }
    var rightMin = x[i];
    for (var k = j + 1; k < seg.end && x[k] <= x[i]; k++) {
      rightMin = math.min(rightMin, x[k]);
    }
    final prom = x[i] - math.max(leftMin, rightMin);
    if (prom >= minProminence) candidates.add(Peak(i, x[i], prom));
    i = j;
  }
  // Enforce minimum separation, keeping the higher peak.
  final byHeight = [...candidates]..sort((a, b) => b.value.compareTo(a.value));
  final kept = <Peak>[];
  for (final p in byHeight) {
    if (kept.every((k) => (t[k.index] - t[p.index]).abs() >= minDistance)) {
      kept.add(p);
    }
  }
  kept.sort((a, b) => a.index.compareTo(b.index));
  return kept;
}

double mean(Iterable<double> xs) {
  var s = 0.0, n = 0;
  for (final x in xs) {
    s += x;
    n++;
  }
  return n == 0 ? double.nan : s / n;
}

/// Sample standard deviation (n - 1); NaN for fewer than two values.
double sampleSd(List<double> xs) {
  if (xs.length < 2) return double.nan;
  final m = mean(xs);
  return math.sqrt(xs.fold<double>(0, (a, x) => a + (x - m) * (x - m)) / (xs.length - 1));
}

double median(List<double> xs) {
  final v = xs.where((x) => !x.isNaN).toList()..sort();
  if (v.isEmpty) return double.nan;
  final m = v.length ~/ 2;
  return v.length.isOdd ? v[m] : (v[m - 1] + v[m]) / 2;
}
