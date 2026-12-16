/// User preferences stored locally as JSON.
class AppSettings {
  /// Keep the raw video after analysis. Off by default: only the compact
  /// session summary and pose landmarks are kept unless the user opts in.
  final bool retainVideo;

  const AppSettings({this.retainVideo = false});

  AppSettings copyWith({bool? retainVideo}) =>
      AppSettings(retainVideo: retainVideo ?? this.retainVideo);

  Map<String, dynamic> toJson() => {'retain_video': retainVideo};

  factory AppSettings.fromJson(Map<String, dynamic> j) =>
      AppSettings(retainVideo: (j['retain_video'] as bool?) ?? false);
}
