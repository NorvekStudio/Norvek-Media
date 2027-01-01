import 'plex_together_models.dart';

/// Syncplay drops a client that stops answering State pings. Plex Watch
/// Together uses that protocol, so replies have to keep going while paused.
const plexTogetherSeekThresholdSeconds = 1.5;
const plexTogetherCatchUpSeconds = 3.0;

bool plexTogetherFlag(Object? value) {
  if (value == true || value == 1) return true;
  if (value is String) {
    final normalized = value.trim().toLowerCase();
    return normalized == 'true' || normalized == '1';
  }
  return false;
}

double plexTogetherPosition(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse('$value') ?? 0;
}

PlexTogetherPlaystate plexTogetherPlaystateFrom(Map<String, dynamic> playstate) {
  return PlexTogetherPlaystate(
    paused: plexTogetherFlag(playstate['paused']),
    position: plexTogetherPosition(playstate['position']),
    doSeek: plexTogetherFlag(playstate['doSeek']),
  );
}

bool plexTogetherIsSelf(String setBy, String self) {
  final remote = setBy.trim();
  final local = self.trim();
  if (remote.isEmpty || local.isEmpty) return false;
  return remote == local;
}

/// Whether a remote playstate should move this player.
bool plexTogetherShouldApply({
  required PlexTogetherPlaystate incoming,
  required PlexTogetherPlaystate? previous,
  required double localPosition,
  required bool localPaused,
}) {
  if (incoming.doSeek) return true;
  if (previous == null) return true;
  if (incoming.paused != localPaused || incoming.paused != previous.paused) {
    return true;
  }
  return (incoming.position - localPosition).abs() > plexTogetherCatchUpSeconds;
}

bool plexTogetherShouldSeek({
  required PlexTogetherPlaystate incoming,
  required double localPosition,
}) {
  if (incoming.doSeek) return true;
  return (incoming.position - localPosition).abs() > plexTogetherSeekThresholdSeconds;
}

bool plexTogetherLocalSeek({
  required double position,
  required double? lastPosition,
  required bool? lastPaused,
  required double elapsedSeconds,
}) {
  if (lastPosition == null || lastPaused == null) return false;
  final expected = lastPaused ? lastPosition : lastPosition + elapsedSeconds;
  return (position - expected).abs() > plexTogetherSeekThresholdSeconds;
}
