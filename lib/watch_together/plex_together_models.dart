class PlexTogetherUser {
  const PlexTogetherUser({
    required this.id,
    required this.title,
    this.username = '',
    this.thumb = '',
    this.deviceName = '',
    this.deviceIdentifier = '',
    this.isReady = false,
    this.position = 0,
  });

  final int id;
  final String title;
  final String username;
  final String thumb;
  final String deviceName;
  final String deviceIdentifier;
  final bool isReady;
  final double position;

  PlexTogetherUser copyWith({
    bool? isReady,
    double? position,
    String? deviceName,
    String? deviceIdentifier,
  }) {
    return PlexTogetherUser(
      id: id,
      title: title,
      username: username,
      thumb: thumb,
      deviceName: deviceName ?? this.deviceName,
      deviceIdentifier: deviceIdentifier ?? this.deviceIdentifier,
      isReady: isReady ?? this.isReady,
      position: position ?? this.position,
    );
  }
}

class PlexTogetherRoom {
  const PlexTogetherRoom({
    required this.id,
    required this.title,
    required this.sourceUri,
    this.syncplayHost = '',
    this.syncplayPort = 0,
    this.users = const [],
  });

  final String id;
  final String title;
  final String sourceUri;
  final String syncplayHost;
  final int syncplayPort;
  final List<PlexTogetherUser> users;

  PlexTogetherUser? get host => users.isEmpty ? null : users.first;
}

class PlexTogetherSource {
  const PlexTogetherSource({
    required this.machineId,
    required this.key,
    required this.ratingKey,
  });

  final String machineId;
  final String key;
  final String ratingKey;
}

class PlexTogetherPlaystate {
  const PlexTogetherPlaystate({
    required this.paused,
    required this.position,
    required this.doSeek,
  });

  final bool paused;
  final double position;
  final bool doSeek;
}

PlexTogetherSource? parsePlexTogetherSource(String? uri) {
  final match = RegExp(
    r'^server://([^/]+)/[^/]+(/library/metadata/([^/?#]+))',
  ).firstMatch(uri ?? '');
  if (match == null) return null;
  return PlexTogetherSource(
    machineId: match.group(1)!,
    key: match.group(2)!,
    ratingKey: match.group(3)!,
  );
}

String plexTogetherSourceUri(String machineId, String ratingKey) {
  return 'server://$machineId/com.plexapp.plugins.library/library/metadata/$ratingKey';
}
