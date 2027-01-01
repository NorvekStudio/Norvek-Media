import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/watch_together/plex_together_models.dart';
import 'package:moonfin/watch_together/plex_together_sync.dart';

void main() {
  test('reads paused and seek flags from Plex Watch Together playstate', () {
    final playstate = plexTogetherPlaystateFrom({
      'paused': true,
      'position': 42.5,
      'doSeek': true,
      'setBy': 'friend',
    });

    expect(playstate.paused, isTrue);
    expect(playstate.position, 42.5);
    expect(playstate.doSeek, isTrue);
  });

  test('treats a skip as a seek even when the player is already nearby', () {
    const incoming = PlexTogetherPlaystate(
      paused: false,
      position: 90,
      doSeek: true,
    );

    expect(
      plexTogetherShouldSeek(incoming: incoming, localPosition: 12),
      isTrue,
    );
    expect(
      plexTogetherShouldApply(
        incoming: incoming,
        previous: const PlexTogetherPlaystate(
          paused: false,
          position: 12,
          doSeek: false,
        ),
        localPosition: 12,
        localPaused: false,
      ),
      isTrue,
    );
  });

  test('applies a remote pause and ignores a repeated heartbeat', () {
    const paused = PlexTogetherPlaystate(
      paused: true,
      position: 30,
      doSeek: false,
    );

    expect(
      plexTogetherShouldApply(
        incoming: paused,
        previous: const PlexTogetherPlaystate(
          paused: false,
          position: 29.4,
          doSeek: false,
        ),
        localPosition: 30.1,
        localPaused: false,
      ),
      isTrue,
    );
    expect(
      plexTogetherShouldApply(
        incoming: paused,
        previous: paused,
        localPosition: 30.1,
        localPaused: true,
      ),
      isFalse,
    );
  });

  test('detects a local skip without treating normal playback as a seek', () {
    expect(
      plexTogetherLocalSeek(
        position: 11.0,
        lastPosition: 10.0,
        lastPaused: false,
        elapsedSeconds: 1.0,
      ),
      isFalse,
    );
    expect(
      plexTogetherLocalSeek(
        position: 40.0,
        lastPosition: 10.0,
        lastPaused: false,
        elapsedSeconds: 0.5,
      ),
      isTrue,
    );
  });

  test('does not treat another viewer as this client', () {
    expect(plexTogetherIsSelf('friend', 'me'), isFalse);
    expect(plexTogetherIsSelf('me', 'me'), isTrue);
    expect(plexTogetherIsSelf('', 'me'), isFalse);
  });
}
