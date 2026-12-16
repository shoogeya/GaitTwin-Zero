import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:gaittwin_zero/core/utilities/signal.dart';

void main() {
  final t = [for (var i = 0; i < 300; i++) i / 30.0];

  test('short gaps are interpolated, long and edge gaps are not', () {
    final x = [double.nan, 1.0, double.nan, double.nan, 4.0, ...List.filled(5, double.nan), 10.0];
    final tt = [for (var i = 0; i < x.length; i++) i.toDouble()];
    final (y, filled) = fillShortGaps(x, tt, 3);
    expect(y[0].isNaN, isTrue); // leading edge
    expect(y[2], 2.0);
    expect(y[3], 3.0);
    expect(y.sublist(5, 10).every((v) => v.isNaN), isTrue); // 5-frame gap > 3
    expect(filled, 2);
    expect(validSegments(y).map((s) => (s.start, s.end)), [(1, 5), (10, 11)]);
  });

  test('zero-phase low-pass keeps a 1 Hz peak in place and attenuates 10 Hz', () {
    final f = Biquad.butterworthLowPass(6, 30);
    final slow = [for (final tt in t) math.sin(2 * math.pi * tt)];
    final y = filtfilt(f, slow);
    // peak of sin(2πt) at t = 0.25 + k: frame 7.5 → check frames 37/38
    final mid = y.sublist(30, 60);
    final peak = mid.indexOf(mid.reduce(math.max)) + 30;
    expect(peak, inInclusiveRange(37, 38));
    expect(mid.reduce(math.max), closeTo(1, 0.02));

    final fast = [for (final tt in t) math.sin(2 * math.pi * 10 * tt)];
    final yf = filtfilt(f, fast).sublist(30, 270);
    expect(yf.map((v) => v.abs()).reduce(math.max), lessThan(0.25));
  });

  test('rejects a cutoff at or above Nyquist', () {
    expect(() => Biquad.butterworthLowPass(15, 30), throwsArgumentError);
  });

  test('peak finder applies prominence and minimum distance', () {
    // Big peaks every 1 s plus small ripples.
    final x = [
      for (final tt in t) math.cos(2 * math.pi * tt) + 0.05 * math.cos(2 * math.pi * 7 * tt)
    ];
    final peaks = findPeaks(x, t, Segment(0, x.length), minProminence: 0.5, minDistance: 0.5);
    expect(peaks.map((p) => t[p.index]).toList(),
        [for (var k = 1; k < 10; k++) closeTo(k.toDouble(), 0.04)]);
  });

  test('edge samples are never peaks', () {
    final x = <double>[5, 1, 2, 1, 6];
    final p = findPeaks(x, <double>[0, 1, 2, 3, 4], const Segment(0, 5), minProminence: 0.5, minDistance: 0);
    expect(p.map((e) => e.index), [2]);
  });

  test('statistics ignore NaN where documented', () {
    expect(median([3, double.nan, 1, 2]), 2);
    expect(sampleSd([1]).isNaN, isTrue);
    expect(sampleSd([1, 3]), closeTo(math.sqrt2, 1e-12));
  });
}
