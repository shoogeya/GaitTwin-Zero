import 'metric_value.dart';

/// Current version of the session JSON schema. Bump on any breaking change and
/// add a migration in [Session.fromJson].
const String kSchemaVersion = '1.0';

enum VideoSource { camera, import }

enum DetectedView { sagittal, frontal, unknown }

enum ProcessingStatus {
  /// Video captured and stored, pose estimation not yet run.
  notProcessed('not_processed'),
  completed('completed'),
  cancelled('cancelled'),
  failed('failed');

  final String wire;
  const ProcessingStatus(this.wire);

  static ProcessingStatus parse(String s) => values.firstWhere(
      (e) => e.wire == s,
      orElse: () => throw FormatException('Unknown processing status: $s'));
}

enum QualityStatus {
  good,
  fair,
  poor,
  insufficientData('insufficient_data');

  final String? _wire;
  const QualityStatus([this._wire]);
  String get wire => _wire ?? name;

  static QualityStatus parse(String s) => values.firstWhere((e) => e.wire == s,
      orElse: () => throw FormatException('Unknown quality status: $s'));
}

enum Side { left, right }

enum GaitEventType {
  heelStrike('heel_strike'),
  toeOff('toe_off');

  final String wire;
  const GaitEventType(this.wire);
  static GaitEventType parse(String s) => values.firstWhere((e) => e.wire == s,
      orElse: () => throw FormatException('Unknown event type: $s'));
}

T _enumByName<T extends Enum>(List<T> values, String s) =>
    values.firstWhere((e) => e.name == s,
        orElse: () => throw FormatException('Unknown value "$s"'));

double? _d(Object? v) => (v as num?)?.toDouble();

class RecordingInfo {
  final VideoSource source;
  final double? videoDurationSeconds;
  final double? sourceFps;
  final double? analysedFps;
  final int? width;
  final int? height;
  final int? rotationDegrees;
  final DetectedView detectedView;

  /// Whether the raw video is kept on the device after processing.
  final bool videoRetained;

  /// App-private path of the video while it exists; null once deleted.
  /// Never exported.
  final String? localVideoPath;

  const RecordingInfo({
    required this.source,
    required this.videoDurationSeconds,
    this.sourceFps,
    this.analysedFps,
    this.width,
    this.height,
    this.rotationDegrees,
    this.detectedView = DetectedView.unknown,
    required this.videoRetained,
    this.localVideoPath,
  });

  RecordingInfo copyWith({
    double? sourceFps,
    double? analysedFps,
    int? width,
    int? height,
    int? rotationDegrees,
    DetectedView? detectedView,
    bool? videoRetained,
    String? Function()? localVideoPath,
  }) =>
      RecordingInfo(
        source: source,
        videoDurationSeconds: videoDurationSeconds,
        sourceFps: sourceFps ?? this.sourceFps,
        analysedFps: analysedFps ?? this.analysedFps,
        width: width ?? this.width,
        height: height ?? this.height,
        rotationDegrees: rotationDegrees ?? this.rotationDegrees,
        detectedView: detectedView ?? this.detectedView,
        videoRetained: videoRetained ?? this.videoRetained,
        localVideoPath:
            localVideoPath != null ? localVideoPath() : this.localVideoPath,
      );

  /// [includePrivate] adds the on-device path; exports leave it out.
  Map<String, dynamic> toJson({bool includePrivate = false}) => {
        'source': source.name,
        'video_duration_seconds': videoDurationSeconds,
        'source_fps': sourceFps,
        'analysed_fps': analysedFps,
        'resolution': (width != null && height != null) ? [width, height] : null,
        'rotation_degrees': rotationDegrees,
        'detected_view': detectedView.name,
        'video_retained': videoRetained,
        if (includePrivate) 'local_video_path': localVideoPath,
      };

  factory RecordingInfo.fromJson(Map<String, dynamic> j) {
    final res = j['resolution'] as List?;
    return RecordingInfo(
      source: _enumByName(VideoSource.values, j['source'] as String),
      videoDurationSeconds: _d(j['video_duration_seconds']),
      sourceFps: _d(j['source_fps']),
      analysedFps: _d(j['analysed_fps']),
      width: res == null ? null : (res[0] as num).toInt(),
      height: res == null ? null : (res[1] as num).toInt(),
      rotationDegrees: j['rotation_degrees'] as int?,
      detectedView:
          _enumByName(DetectedView.values, j['detected_view'] as String),
      videoRetained: j['video_retained'] as bool,
      localVideoPath: j['local_video_path'] as String?,
    );
  }
}

class ProcessingInfo {
  final String? modelName;
  final String? modelSha256;
  final String? runtime;
  final int? processedFrames;
  final int? successfulFrames;
  final double? processingSeconds;
  final Map<String, num> parameters;
  final ProcessingStatus status;
  final String? error;

  const ProcessingInfo({
    this.modelName,
    this.modelSha256,
    this.runtime,
    this.processedFrames,
    this.successfulFrames,
    this.processingSeconds,
    this.parameters = const {},
    required this.status,
    this.error,
  });

  const ProcessingInfo.notProcessed()
      : this(status: ProcessingStatus.notProcessed);

  Map<String, dynamic> toJson() => {
        'model_name': modelName,
        'model_sha256': modelSha256,
        'runtime': runtime,
        'processed_frames': processedFrames,
        'successful_frames': successfulFrames,
        'processing_seconds': processingSeconds,
        'parameters': parameters,
        'status': status.wire,
        'error': error,
      };

  factory ProcessingInfo.fromJson(Map<String, dynamic> j) => ProcessingInfo(
        modelName: j['model_name'] as String?,
        modelSha256: j['model_sha256'] as String?,
        runtime: j['runtime'] as String?,
        processedFrames: j['processed_frames'] as int?,
        successfulFrames: j['successful_frames'] as int?,
        processingSeconds: _d(j['processing_seconds']),
        parameters: Map<String, num>.from(
            (j['parameters'] as Map?)?.cast<String, num>() ?? const {}),
        status: ProcessingStatus.parse(j['status'] as String),
        error: j['error'] as String?,
      );
}

class GaitMetrics {
  final MetricValue detectedSteps;
  final MetricValue cadenceStepsPerMinute;
  final MetricValue meanStepIntervalSeconds;
  final MetricValue meanStrideIntervalSeconds;

  const GaitMetrics({
    required this.detectedSteps,
    required this.cadenceStepsPerMinute,
    required this.meanStepIntervalSeconds,
    required this.meanStrideIntervalSeconds,
  });

  /// All metrics unavailable with the same reason (e.g. not yet processed).
  factory GaitMetrics.allUnavailable(String reason) => GaitMetrics(
        detectedSteps: MetricValue.unavailable('count', reason),
        cadenceStepsPerMinute: MetricValue.unavailable('steps/min', reason),
        meanStepIntervalSeconds: MetricValue.unavailable('s', reason),
        meanStrideIntervalSeconds: MetricValue.unavailable('s', reason),
      );

  static const _keys = [
    'detected_steps',
    'cadence_steps_per_minute',
    'mean_step_interval_seconds',
    'mean_stride_interval_seconds',
  ];

  List<MetricValue> get _all => [
        detectedSteps,
        cadenceStepsPerMinute,
        meanStepIntervalSeconds,
        meanStrideIntervalSeconds,
      ];

  Map<String, dynamic> toJson() =>
      {for (var i = 0; i < _keys.length; i++) _keys[i]: _all[i].toJson()};

  factory GaitMetrics.fromJson(Map<String, dynamic> j) {
    MetricValue m(String k) {
      final v = j[k];
      if (v is! Map<String, dynamic>) {
        throw FormatException('gait_metrics.$k missing or malformed');
      }
      return MetricValue.fromJson(v);
    }

    return GaitMetrics(
      detectedSteps: m(_keys[0]),
      cadenceStepsPerMinute: m(_keys[1]),
      meanStepIntervalSeconds: m(_keys[2]),
      meanStrideIntervalSeconds: m(_keys[3]),
    );
  }
}

class GaitEvent {
  /// Seconds from the start of the video (decoder timestamp).
  final double t;
  final Side side;
  final GaitEventType type;
  final double confidence;

  /// Interval from the previous heel strike, set only when that interval was
  /// accepted as a step and contributes to the step metrics; null otherwise.
  final double? stepIntervalSeconds;

  const GaitEvent(
      {required this.t,
      required this.side,
      required this.type,
      required this.confidence,
      this.stepIntervalSeconds});

  Map<String, dynamic> toJson() => {
        't': t,
        'side': side.name,
        'type': type.wire,
        'confidence': confidence,
        'step_interval_seconds': stepIntervalSeconds,
      };

  factory GaitEvent.fromJson(Map<String, dynamic> j) => GaitEvent(
        t: _d(j['t'])!,
        side: _enumByName(Side.values, j['side'] as String),
        type: GaitEventType.parse(j['type'] as String),
        confidence: _d(j['confidence'])!,
        stepIntervalSeconds: _d(j['step_interval_seconds']),
      );
}

class QualityReport {
  final double? successfulFrameRatio;

  /// Mean visibility per tracked landmark name (e.g. "left_ankle").
  final Map<String, double> meanLandmarkVisibility;
  final double? missingLandmarkRatio;
  final bool? occlusionWarning;
  final int? leftRightSwapCount;
  final bool? cameraStabilityWarning;
  final String? cameraStabilityMethod;
  final bool? lightingWarning;
  final double? meanLuma;
  final bool? subjectTooSmallWarning;
  final bool? durationWarning;
  final bool? insufficientStepsWarning;
  final QualityStatus qualityStatus;
  final List<String> qualityReasons;

  const QualityReport({
    this.successfulFrameRatio,
    this.meanLandmarkVisibility = const {},
    this.missingLandmarkRatio,
    this.occlusionWarning,
    this.leftRightSwapCount,
    this.cameraStabilityWarning,
    this.cameraStabilityMethod,
    this.lightingWarning,
    this.meanLuma,
    this.subjectTooSmallWarning,
    this.durationWarning,
    this.insufficientStepsWarning,
    required this.qualityStatus,
    this.qualityReasons = const [],
  });

  const QualityReport.insufficient(List<String> reasons)
      : this(
            qualityStatus: QualityStatus.insufficientData,
            qualityReasons: reasons);

  Map<String, dynamic> toJson() => {
        'successful_frame_ratio': successfulFrameRatio,
        'mean_landmark_visibility': meanLandmarkVisibility,
        'missing_landmark_ratio': missingLandmarkRatio,
        'occlusion_warning': occlusionWarning,
        'lr_swap_count': leftRightSwapCount,
        'camera_stability_warning': cameraStabilityWarning,
        'camera_stability_method': cameraStabilityMethod,
        'lighting_warning': lightingWarning,
        'mean_luma': meanLuma,
        'subject_too_small_warning': subjectTooSmallWarning,
        'duration_warning': durationWarning,
        'insufficient_steps_warning': insufficientStepsWarning,
        'quality_status': qualityStatus.wire,
        'quality_reasons': qualityReasons,
      };

  factory QualityReport.fromJson(Map<String, dynamic> j) => QualityReport(
        successfulFrameRatio: _d(j['successful_frame_ratio']),
        meanLandmarkVisibility: ((j['mean_landmark_visibility'] as Map?) ?? {})
            .map((k, v) => MapEntry(k as String, (v as num).toDouble())),
        missingLandmarkRatio: _d(j['missing_landmark_ratio']),
        occlusionWarning: j['occlusion_warning'] as bool?,
        leftRightSwapCount: j['lr_swap_count'] as int?,
        cameraStabilityWarning: j['camera_stability_warning'] as bool?,
        cameraStabilityMethod: j['camera_stability_method'] as String?,
        lightingWarning: j['lighting_warning'] as bool?,
        meanLuma: _d(j['mean_luma']),
        subjectTooSmallWarning: j['subject_too_small_warning'] as bool?,
        durationWarning: j['duration_warning'] as bool?,
        insufficientStepsWarning: j['insufficient_steps_warning'] as bool?,
        qualityStatus: QualityStatus.parse(j['quality_status'] as String),
        qualityReasons:
            List<String>.from((j['quality_reasons'] as List?) ?? const []),
      );
}

/// Limitations that apply to every session regardless of its results.
const List<String> kStandardLimitations = [
  'Experimental research prototype; not a medical device and not clinically validated.',
  'Monocular 2D video: depth is not recovered and 3D joint angles are not measured.',
  'Perspective distortion and camera position change apparent landmark trajectories.',
  'Self-occlusion of the far-side leg can reduce landmark reliability and swap left/right labels.',
  'The pose model was not trained or validated specifically on prosthesis users.',
  'Results from different recordings are comparable only under consistent recording conditions.',
];

class Session {
  final String schemaVersion;
  final String sessionId;
  final DateTime createdAt;
  final String appVersion;
  final RecordingInfo recording;
  final ProcessingInfo processing;
  final GaitMetrics gaitMetrics;
  final List<GaitEvent> events;
  final QualityReport quality;
  final List<String> limitations;
  final List<String> notes;

  const Session({
    this.schemaVersion = kSchemaVersion,
    required this.sessionId,
    required this.createdAt,
    required this.appVersion,
    required this.recording,
    required this.processing,
    required this.gaitMetrics,
    this.events = const [],
    required this.quality,
    this.limitations = kStandardLimitations,
    this.notes = const [],
  });

  /// A newly captured video that has not been analysed yet.
  factory Session.captured({
    required String sessionId,
    required DateTime createdAt,
    required String appVersion,
    required RecordingInfo recording,
  }) =>
      Session(
        sessionId: sessionId,
        createdAt: createdAt,
        appVersion: appVersion,
        recording: recording,
        processing: const ProcessingInfo.notProcessed(),
        gaitMetrics: GaitMetrics.allUnavailable('not processed'),
        quality: const QualityReport.insufficient(['not processed']),
      );

  Session copyWith({
    RecordingInfo? recording,
    ProcessingInfo? processing,
    GaitMetrics? gaitMetrics,
    List<GaitEvent>? events,
    QualityReport? quality,
    List<String>? notes,
  }) =>
      Session(
        schemaVersion: schemaVersion,
        sessionId: sessionId,
        createdAt: createdAt,
        appVersion: appVersion,
        recording: recording ?? this.recording,
        processing: processing ?? this.processing,
        gaitMetrics: gaitMetrics ?? this.gaitMetrics,
        events: events ?? this.events,
        quality: quality ?? this.quality,
        limitations: limitations,
        notes: notes ?? this.notes,
      );

  /// [includePrivate] is used for on-device storage only; exported JSON never
  /// contains local file paths.
  Map<String, dynamic> toJson({bool includePrivate = false}) => {
        'schema_version': schemaVersion,
        'session_id': sessionId,
        'created_at': createdAt.toIso8601String(),
        'app_version': appVersion,
        'recording': recording.toJson(includePrivate: includePrivate),
        'processing': processing.toJson(),
        'gait_metrics': gaitMetrics.toJson(),
        'events': events.map((e) => e.toJson()).toList(),
        'quality': quality.toJson(),
        'limitations': limitations,
        'notes': notes,
      };

  factory Session.fromJson(Map<String, dynamic> j) {
    final version = j['schema_version'];
    if (version is! String) {
      throw const FormatException('schema_version missing');
    }
    if (version.split('.').first != kSchemaVersion.split('.').first) {
      throw FormatException('Unsupported schema_version $version');
    }
    final id = j['session_id'];
    if (id is! String || id.isEmpty) {
      throw const FormatException('session_id missing');
    }
    Map<String, dynamic> obj(String k) {
      final v = j[k];
      if (v is! Map<String, dynamic>) {
        throw FormatException('$k missing or malformed');
      }
      return v;
    }

    return Session(
      schemaVersion: version,
      sessionId: id,
      createdAt: DateTime.parse(j['created_at'] as String),
      appVersion: (j['app_version'] as String?) ?? 'unknown',
      recording: RecordingInfo.fromJson(obj('recording')),
      processing: ProcessingInfo.fromJson(obj('processing')),
      gaitMetrics: GaitMetrics.fromJson(obj('gait_metrics')),
      events: ((j['events'] as List?) ?? const [])
          .map((e) => GaitEvent.fromJson(e as Map<String, dynamic>))
          .toList(),
      quality: QualityReport.fromJson(obj('quality')),
      limitations: List<String>.from((j['limitations'] as List?) ?? const []),
      notes: List<String>.from((j['notes'] as List?) ?? const []),
    );
  }
}
