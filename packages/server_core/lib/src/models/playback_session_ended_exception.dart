/// The server ended this play session on purpose and gave the viewer a
/// message. After `POST /status/sessions/terminate`, Plex answers the next
/// `/:/timeline` report with `terminationCode` and `terminationText`.
class PlaybackSessionEndedException implements Exception {
  const PlaybackSessionEndedException(this.message);

  /// The server's words, for the viewer.
  final String message;

  @override
  String toString() => message;
}
