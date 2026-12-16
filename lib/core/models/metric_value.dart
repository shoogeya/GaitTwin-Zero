/// How a reported value was obtained. Every number shown to the user carries
/// one of these classes so that measured facts, algorithmic estimates and
/// exploratory indicators are never confused.
enum MetricClass {
  /// Read directly from the recording or the processing run
  /// (e.g. video duration, number of processed frames).
  measured,

  /// Produced by a documented algorithm from pose landmarks
  /// (e.g. step events, cadence).
  estimated,

  /// Experimental indicator whose validity is not established
  /// (e.g. left-right timing difference from monocular 2D video).
  exploratory,

  /// Not computed: insufficient or unreliable data. [MetricValue.value] is null
  /// and [MetricValue.reason] says why.
  unavailable;

  static MetricClass parse(String s) =>
      MetricClass.values.firstWhere((e) => e.name == s,
          orElse: () => throw FormatException('Unknown metric class: $s'));
}

/// A single reported metric. Missing values are `null`, never zero.
class MetricValue {
  final double? value;
  final String unit;
  final MetricClass metricClass;

  /// Number of underlying observations (e.g. intervals averaged).
  final int? n;

  /// Sample standard deviation of the underlying observations, if any.
  final double? sd;

  /// Why the value is unavailable or downgraded.
  final String? reason;

  const MetricValue({
    required this.value,
    required this.unit,
    required this.metricClass,
    this.n,
    this.sd,
    this.reason,
  }) : assert(
          metricClass != MetricClass.unavailable || value == null,
          'An unavailable metric must not carry a value',
        );

  const MetricValue.unavailable(this.unit, String this.reason)
      : value = null,
        metricClass = MetricClass.unavailable,
        n = null,
        sd = null;

  bool get isAvailable => value != null;

  Map<String, dynamic> toJson() => {
        'value': value,
        'unit': unit,
        'class': metricClass.name,
        'n': n,
        'sd': sd,
        'reason': reason,
      };

  factory MetricValue.fromJson(Map<String, dynamic> j) {
    final cls = MetricClass.parse(j['class'] as String);
    final v = (j['value'] as num?)?.toDouble();
    if (cls == MetricClass.unavailable && v != null) {
      throw const FormatException('Unavailable metric carries a value');
    }
    return MetricValue(
      value: v,
      unit: j['unit'] as String,
      metricClass: cls,
      n: j['n'] as int?,
      sd: (j['sd'] as num?)?.toDouble(),
      reason: j['reason'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is MetricValue &&
      other.value == value &&
      other.unit == unit &&
      other.metricClass == metricClass &&
      other.n == n &&
      other.sd == sd &&
      other.reason == reason;

  @override
  int get hashCode => Object.hash(value, unit, metricClass, n, sd, reason);
}
