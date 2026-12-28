import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:playback_core/playback_core.dart';

import '../../../data/models/aggregated_item.dart';
import '../../../ui/navigation/destinations.dart';
import '../../../ui/navigation/playback_launcher.dart';
import '../../../watch_together/plex_together_models.dart';
import '../../../watch_together/plex_together_service.dart';

class PlexWatchTogetherScreen extends StatefulWidget {
  const PlexWatchTogetherScreen({super.key, this.item, this.autoPlay = false});

  final AggregatedItem? item;
  final bool autoPlay;

  @override
  State<PlexWatchTogetherScreen> createState() => _PlexWatchTogetherScreenState();
}

class _PlexWatchTogetherScreenState extends State<PlexWatchTogetherScreen> {
  final _service = GetIt.instance<PlexTogetherService>();
  final _selected = <int>{};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _service.addListener(_onChanged);
    _service.startPolling();
    if (widget.item != null) _service.pendingItem = widget.item;
    if (widget.autoPlay && _service.inRoom) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_run(_startPlayback));
      });
    }
  }

  @override
  void dispose() {
    _service.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$error')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startPlayback() async {
    final item = await _service.loadRoomItem();
    if (!mounted) return;
    final manager = GetIt.instance<PlaybackManager>();
    await launchPlayerWhilePreparing(
      context,
      manager: manager,
      destination: Destinations.videoPlayer,
      startPlayback: (_) async {
        await manager.playItems([item], autoPlay: false);
        await _service.applyPendingRemote();
        _service.setReady(true);
        return true;
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item ?? _service.pendingItem;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Watch Together'),
        actions: [
          if (_service.inRoom)
            TextButton(
              onPressed: _busy
                  ? null
                  : () => _run(() => _service.leaveSession(deleteIfHost: true)),
              child: const Text('Leave'),
            ),
        ],
      ),
      body: _busy
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (_service.pendingInvite != null) _inviteCard(),
                if (_service.inRoom) _sessionCard() else ...[
                  if (item != null) _createCard(item),
                  const SizedBox(height: 16),
                  Text('Sessions', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  if (_service.rooms.isEmpty)
                    const Text('No Watch Together sessions right now.')
                  else
                    ..._service.rooms.map(_roomTile),
                ],
                if (_service.error != null) ...[
                  const SizedBox(height: 16),
                  Text(_service.error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ],
              ],
            ),
    );
  }

  Widget _inviteCard() {
    final invite = _service.pendingInvite!;
    return Card(
      child: ListTile(
        title: Text('${invite.host?.title ?? 'A friend'} invited you'),
        subtitle: Text(invite.title),
        trailing: Wrap(
          spacing: 8,
          children: [
            TextButton(
              onPressed: () => _service.dismissInvite(),
              child: const Text('Dismiss'),
            ),
            FilledButton(
              onPressed: () => _run(() async {
                await _service.joinRoom(invite.id);
                await _startPlayback();
              }),
              child: const Text('Join'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _createCard(AggregatedItem item) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(item.name, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            const Text('Invite Plex friends. They can join from the official Plex app.'),
            const SizedBox(height: 12),
            ..._service.friends.map(
              (friend) => CheckboxListTile(
                value: _selected.contains(friend.id),
                title: Text(friend.title),
                onChanged: (checked) {
                  setState(() {
                    if (checked == true) {
                      _selected.add(friend.id);
                    } else {
                      _selected.remove(friend.id);
                    }
                  });
                },
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _selected.isEmpty
                  ? null
                  : () => _run(() async {
                      await _service.createRoom(item, _selected.toList());
                      await _startPlayback();
                    }),
              child: const Text('Start Watch Together'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sessionCard() {
    final room = _service.room!;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(room.title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(_service.connected ? 'Connected' : 'Connecting…'),
            const SizedBox(height: 8),
            ..._service.sessionUsers.values.map(
              (user) => Text('${user.deviceName}${user.isReady ? ' · Ready' : ''}'),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => _run(_startPlayback),
              child: const Text('Open player'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _roomTile(PlexTogetherRoom room) {
    return Card(
      child: ListTile(
        title: Text(room.title),
        subtitle: Text(
          [
            if (room.host != null) room.host!.title,
            '${room.users.length} people',
          ].join(' · '),
        ),
        trailing: FilledButton(
          onPressed: () => _run(() async {
            await _service.joinRoom(room.id);
            await _startPlayback();
          }),
          child: const Text('Join'),
        ),
      ),
    );
  }
}

Future<void> openPlexWatchTogether(
  BuildContext context, {
  AggregatedItem? item,
  bool autoPlay = false,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PlexWatchTogetherScreen(item: item, autoPlay: autoPlay),
    ),
  );
}
