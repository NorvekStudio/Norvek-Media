import 'package:flutter/material.dart';
import 'package:playback_core/playback_core.dart';
import 'package:playback_silo/playback_silo.dart';

import '../../../l10n/app_localizations.dart';
import '../../navigation/app_router.dart';

/// The viewer's text for a message from
/// `PlaybackManager.endedByServerStream`: Silo's fixed English one is
/// translated (an administrator's reason follows it on its own line),
/// anything else is shown as the server put it.
String playbackEndedByServerText(BuildContext context, String message) =>
    message.startsWith(siloEndedOnServerMessage)
    ? AppLocalizations.of(context).siloPlaybackEndedOnServer +
          message.substring(siloEndedOnServerMessage.length)
    : message;

/// Shows why the server ended playback. The snack bar stays up on the
/// screen the player closes to.
void showPlaybackEndedByServer(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(playbackEndedByServerText(context, message))),
  );
}

String? _openPlaybackError;

/// Playback Error dialog for a server stop or any other playback failure.
/// Waits a frame so a closing player cannot pop the dialog with it, and uses
/// the root navigator so the message stays up on the screen underneath.
void showPlaybackErrorDialog(String message) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    _showPlaybackErrorDialogNow(message);
  });
}

void _showPlaybackErrorDialogNow(String message) {
  final context = appRouter.routerDelegate.navigatorKey.currentContext;
  if (context == null || !context.mounted) return;
  var text = playbackEndedByServerText(context, message).trim();
  text =
      playbackFailureText(
        context,
        PlaybackBringupState(phase: PlaybackBringupPhase.failed, error: text),
      ) ??
      text;
  if (text.isEmpty || _openPlaybackError == text) return;
  _openPlaybackError = text;
  showDialog<void>(
    context: context,
    useRootNavigator: true,
    builder: (dialogContext) => AlertDialog(
      title: Row(
        children: [
          const Expanded(child: Text('Playback Error')),
          IconButton(
            tooltip: MaterialLocalizations.of(dialogContext).closeButtonTooltip,
            onPressed: () => Navigator.of(dialogContext).pop(),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
      content: Text(text),
    ),
  ).whenComplete(() {
    if (_openPlaybackError == text) _openPlaybackError = null;
  });
}

/// Plex's stop dialog: the player has already closed, and the server's
/// sentence stays up until the viewer dismisses it.
void showPlaybackStoppedByServer(String message) =>
    showPlaybackErrorDialog(message);

/// What to tell the viewer when playback couldn't start or was lost, or null
/// when [state] isn't a failure or carries no reason.
String? playbackFailureText(BuildContext context, PlaybackBringupState state) {
  if (state.phase != PlaybackBringupPhase.failed) return null;
  final error = state.error?.trim();
  if (error == null || error.isEmpty) return null;
  final l10n = AppLocalizations.of(context);
  return switch (error) {
    // Internal sentinels the manager uses to tag why it gave up.
    liveStreamLostError || streamStarvedError => l10n.playbackStreamLost,
    unsupportedVideoError => l10n.playbackVideoUnsupported,
    'mediaNotReady' || 'startupRecoveryAborted' => 'Playback failed.',
    // Silo's fixed refusals come from playback_silo in English.
    siloPlaybackUnavailableMessage => l10n.siloPlaybackUnavailable,
    siloUpgradeRequiredMessage => l10n.siloPlaybackUpdateRequired,
    siloEndedOnServerMessage => l10n.siloPlaybackEndedOnServer,
    _ => error,
  };
}
