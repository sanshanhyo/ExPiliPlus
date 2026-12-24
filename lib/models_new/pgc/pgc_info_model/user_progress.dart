class UserProgress {
  UserProgress({this.lastEpId, this.lastTime});

  int? lastEpId;

  /// Playback offset reported by the season endpoint, in seconds.
  int? lastTime;

  UserProgress.fromJson(Map<String, dynamic> json) {
    lastEpId = json['last_ep_id'];
    lastTime = (json['last_time'] as num?)?.toInt();
  }
}
