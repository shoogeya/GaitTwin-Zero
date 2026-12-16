/// Every threshold used by the gait engine. All values are stored in the
/// session's processing parameters so results can be reproduced.
///
/// These are engineering defaults chosen for typical walking speeds, not
/// clinically validated cut-offs. They should be revisited with real data,
/// particularly for prosthetic gait.
class GaitConfig {
  /// Landmark is used only if visibility (and presence, when reported) are at
  /// least these values.
  final double minVisibility;
  final double minPresence;

  /// Gaps up to this many frames are linearly interpolated; longer gaps split
  /// the signal into separate segments and no event may span them.
  final int maxInterpolatedGapFrames;

  /// Segments shorter than this are ignored.
  final double minSegmentSeconds;

  /// Low-pass cutoff for zero-phase Butterworth smoothing.
  final double lowPassHz;

  /// Minimum prominence of a heel-strike peak, in leg lengths.
  final double minPeakProminence;

  /// Minimum time between two events of the same foot.
  final double minSameFootSeparationSeconds;

  /// Plausible range for one step (opposite-foot heel strikes).
  final double minStepSeconds;
  final double maxStepSeconds;

  /// Plausible range for one stride (same-foot heel strikes).
  final double minStrideSeconds;
  final double maxStrideSeconds;

  /// Minimum number of valid step intervals before cadence is reported.
  final int minStepIntervals;

  /// Minimum number of strides per side before stride interval is reported.
  final int minStridesPerSide;

  /// Hip separation (in leg lengths) below which the view is treated as
  /// side-on, and above which it is treated as frontal.
  final double sagittalMaxHipWidth;
  final double frontalMinHipWidth;

  /// Minimum net horizontal pelvis travel (leg lengths) for a side-on walk.
  final double sagittalMinTravel;

  const GaitConfig({
    this.minVisibility = 0.5,
    this.minPresence = 0.5,
    this.maxInterpolatedGapFrames = 3,
    this.minSegmentSeconds = 0.8,
    this.lowPassHz = 6.0,
    this.minPeakProminence = 0.15,
    this.minSameFootSeparationSeconds = 0.5,
    this.minStepSeconds = 0.25,
    this.maxStepSeconds = 2.0,
    this.minStrideSeconds = 0.6,
    this.maxStrideSeconds = 3.0,
    this.minStepIntervals = 4,
    this.minStridesPerSide = 2,
    this.sagittalMaxHipWidth = 0.2,
    this.frontalMinHipWidth = 0.25,
    this.sagittalMinTravel = 0.5,
  });

  Map<String, num> toParameters() => {
        'min_landmark_visibility': minVisibility,
        'min_landmark_presence': minPresence,
        'max_interpolated_gap_frames': maxInterpolatedGapFrames,
        'min_segment_s': minSegmentSeconds,
        'lowpass_hz': lowPassHz,
        'min_peak_prominence_leg_lengths': minPeakProminence,
        'min_same_foot_separation_s': minSameFootSeparationSeconds,
        'min_step_s': minStepSeconds,
        'max_step_s': maxStepSeconds,
        'min_stride_s': minStrideSeconds,
        'max_stride_s': maxStrideSeconds,
        'min_step_intervals': minStepIntervals,
        'min_strides_per_side': minStridesPerSide,
        'sagittal_max_hip_width_leg_lengths': sagittalMaxHipWidth,
        'frontal_min_hip_width_leg_lengths': frontalMinHipWidth,
        'sagittal_min_travel_leg_lengths': sagittalMinTravel,
      };
}
